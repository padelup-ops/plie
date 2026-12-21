// RetroFold : un jeu Switch compressé (.nsz) redevient le .nsp d'origine, que le moteur sait lire.
//
// Un .nsz est un .nsp (une partition « PFS0 ») dont les gros fichiers .nca sont rangés en .ncz : les 0x4000
// premiers octets du .nca tels quels, puis la table « NCZSECTN » (pour chaque section : où elle est, sa taille, son
// chiffrement, sa clé et son compteur), puis le reste du .nca en clair, compressé par Zstandard (d'un seul flux, ou
// par blocs « NCZBLOCK »). Pour retrouver le .nca : décompresser, puis rechiffrer chaque section en AES-128-CTR avec
// la clé et le compteur de la table. Le format est celui de l'outil nsz (nicoboss/nsz, licence MIT) ; rien n'est
// repris de son code. Aucune clé de la console n'est nécessaire : celles des sections sont dans le fichier.
//
// Zstandard : le décodeur officiel (zstd/zstddeclib.c, licence BSD), ajouté par tools/fetch_zstd.sh.

#include "include/gbcore.h"
#include "zstd/zstd.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

#ifdef __APPLE__
#include <CommonCrypto/CommonCryptor.h>
#else
// Essais hors d'un appareil Apple : le même chiffrement par OpenSSL.
#include <openssl/evp.h>
#endif

#define NCZ_HEAD 0x4000ULL
#define CHUNK (1 << 20)

enum { RF_NSZ_OK = 0, RF_NSZ_OPEN = -1, RF_NSZ_FORMAT = -2, RF_NSZ_NCZ = -3, RF_NSZ_WRITE = -4, RF_NSZ_ZSTD = -5, RF_NSZ_MEMORY = -6 };

static uint32_t le32(const uint8_t *p) { return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24; }
static uint64_t le64(const uint8_t *p) { return (uint64_t)le32(p) | (uint64_t)le32(p + 4) << 32; }
static void put32(uint8_t *p, uint32_t v) { p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); p[2] = (uint8_t)(v >> 16); p[3] = (uint8_t)(v >> 24); }
static void put64(uint8_t *p, uint64_t v) { put32(p, (uint32_t)v); put32(p + 4, (uint32_t)(v >> 32)); }

// MARK: - AES-128-CTR

/// Le chiffrement d'une section, à partir d'une position dans le .nca : le compteur est fait des 8 premiers octets
/// de celui de la section, puis de la position divisée par 16 (grand-boutiste), comme sur la console.
typedef struct {
#ifdef __APPLE__
    CCCryptorRef ref;
#else
    EVP_CIPHER_CTX *ref;
#endif
} ctr_t;

static int ctr_crypt(ctr_t *c, uint8_t *data, size_t size) {
#ifdef __APPLE__
    size_t moved = 0;
    return CCCryptorUpdate(c->ref, data, size, data, size, &moved) == kCCSuccess && moved == size ? 0 : -1;
#else
    int moved = 0;
    return EVP_EncryptUpdate(c->ref, data, &moved, data, (int)size) == 1 && (size_t)moved == size ? 0 : -1;
#endif
}

static int ctr_open(ctr_t *c, const uint8_t key[16], const uint8_t counter[16], uint64_t offset) {
    uint8_t iv[16];
    memcpy(iv, counter, 8);
    uint64_t block = offset >> 4;
    for (int i = 0; i < 8; i++) iv[15 - i] = (uint8_t)(block >> (8 * i));
#ifdef __APPLE__
    if (CCCryptorCreateWithMode(kCCEncrypt, kCCModeCTR, kCCAlgorithmAES, ccNoPadding, iv, key, 16, NULL, 0, 0,
                                kCCModeOptionCTR_BE, &c->ref) != kCCSuccess) return -1;
#else
    c->ref = EVP_CIPHER_CTX_new();
    if (!c->ref || EVP_EncryptInit_ex(c->ref, EVP_aes_128_ctr(), NULL, key, iv) != 1) return -1;
#endif
    // Une position au milieu d'un bloc de 16 octets : le début du bloc est passé.
    uint8_t skip[16] = {0};
    size_t lead = (size_t)(offset & 15);
    return lead ? ctr_crypt(c, skip, lead) : 0;
}

static void ctr_close(ctr_t *c) {
#ifdef __APPLE__
    if (c->ref) CCCryptorRelease(c->ref);
#else
    if (c->ref) EVP_CIPHER_CTX_free(c->ref);
#endif
    c->ref = NULL;
}

// MARK: - Le contenu décompressé d'un .ncz

typedef struct {
    FILE *in;
    /// Ce qu'il reste du .ncz à lire dans le fichier.
    uint64_t left;
    // D'un seul flux.
    ZSTD_DStream *stream;
    uint8_t *packed;
    ZSTD_inBuffer input;
    // Par blocs.
    int blocks;
    uint32_t *sizes;
    uint32_t count, next;
    uint64_t block_size, total, given;
    uint8_t *block;
    size_t block_fill, block_at;
    int error;
} unpack_t;

static size_t in_read(unpack_t *u, uint8_t *to, size_t size) {
    if (size > u->left) size = (size_t)u->left;
    size_t got = size ? fread(to, 1, size, u->in) : 0;
    u->left -= got;
    return got;
}

/// Le bloc suivant, décompressé (ou tel quel quand il n'a pas été compressé).
static int next_block(unpack_t *u) {
    if (u->next >= u->count) return 0;
    uint64_t want = u->block_size;
    if (u->total - u->given < want) want = u->total - u->given;
    uint32_t stored = u->sizes[u->next++];
    if (want == 0 || stored > u->block_size) { u->error = RF_NSZ_NCZ; return 0; }
    if (stored < want) {
        if (in_read(u, u->packed, stored) != stored) { u->error = RF_NSZ_NCZ; return 0; }
        size_t out = ZSTD_decompress(u->block, (size_t)u->block_size, u->packed, stored);
        if (ZSTD_isError(out) || out == 0) { u->error = RF_NSZ_ZSTD; return 0; }
        u->block_fill = out;
    } else {
        if (in_read(u, u->block, (size_t)want) != want) { u->error = RF_NSZ_NCZ; return 0; }
        u->block_fill = (size_t)want;
    }
    u->block_at = 0;
    u->given += u->block_fill;
    return 1;
}

/// Jusqu'à `size` octets décompressés ; moins à la fin des données.
static size_t unpack_read(unpack_t *u, uint8_t *to, size_t size) {
    size_t done = 0;
    if (u->blocks) {
        while (done < size && !u->error) {
            if (u->block_at == u->block_fill && !next_block(u)) break;
            size_t n = u->block_fill - u->block_at;
            if (n > size - done) n = size - done;
            memcpy(to + done, u->block + u->block_at, n);
            u->block_at += n;
            done += n;
        }
        return done;
    }
    ZSTD_outBuffer output = { to, size, 0 };
    while (output.pos < output.size && !u->error) {
        if (u->input.pos == u->input.size) {
            u->input.size = in_read(u, u->packed, CHUNK);
            u->input.pos = 0;
            if (u->input.size == 0) break;
        }
        size_t state = ZSTD_decompressStream(u->stream, &output, &u->input);
        if (ZSTD_isError(state)) u->error = RF_NSZ_ZSTD;
    }
    return output.pos;
}

static void unpack_close(unpack_t *u) {
    if (u->stream) ZSTD_freeDStream(u->stream);
    free(u->packed);
    free(u->sizes);
    free(u->block);
}

typedef struct { uint64_t offset, size, crypto; uint8_t key[16], counter[16]; } section_t;

static int by_offset(const void *a, const void *b) {
    uint64_t x = ((const section_t *)a)->offset, y = ((const section_t *)b)->offset;
    return x < y ? -1 : x > y;
}

/// Un .ncz (de `size` octets à la position courante de `in`) écrit en .nca dans `out`. `written` : la taille du .nca.
static int ncz_to_nca(FILE *in, uint64_t size, FILE *out, uint8_t *buffer, uint64_t *written) {
    uint8_t head[16];
    section_t *sections = NULL;
    unpack_t u;
    memset(&u, 0, sizeof u);
    u.in = in;
    u.left = size;
    int result = RF_NSZ_NCZ;
    *written = 0;

    // L'en-tête du .nca, tel quel.
    for (uint64_t left = NCZ_HEAD; left > 0;) {
        size_t n = left > CHUNK ? CHUNK : (size_t)left;
        if (in_read(&u, buffer, n) != n) goto done;
        if (fwrite(buffer, 1, n, out) != n) { result = RF_NSZ_WRITE; goto done; }
        left -= n;
    }
    if (in_read(&u, head, 16) != 16 || memcmp(head, "NCZSECTN", 8) != 0) goto done;
    uint64_t count = le64(head + 8);
    if (count == 0 || count > 0x10000) goto done;
    sections = calloc((size_t)count, sizeof *sections);
    if (!sections) { result = RF_NSZ_MEMORY; goto done; }
    for (uint64_t i = 0; i < count; i++) {
        uint8_t raw[64];
        if (in_read(&u, raw, 64) != 64) goto done;
        sections[i].offset = le64(raw);
        sections[i].size = le64(raw + 8);
        sections[i].crypto = le64(raw + 16);
        memcpy(sections[i].key, raw + 32, 16);
        memcpy(sections[i].counter, raw + 48, 16);
    }
    qsort(sections, (size_t)count, sizeof *sections, by_offset);

    // Compressé par blocs (« NCZBLOCK »), ou d'un seul flux.
    u.packed = malloc(CHUNK);
    if (!u.packed) { result = RF_NSZ_MEMORY; goto done; }
    uint8_t peek[8];
    long long mark = ftello(in);
    size_t peeked = fread(peek, 1, 8, in);
    if (peeked == 8 && memcmp(peek, "NCZBLOCK", 8) == 0) {
        uint8_t raw[16];
        u.left -= 8;
        if (in_read(&u, raw, 16) != 16) goto done;
        unsigned exponent = raw[3];
        u.count = le32(raw + 4);
        u.total = le64(raw + 8);
        if (exponent < 14 || exponent > 30 || u.count == 0 || u.count > (1u << 26)) goto done;
        u.blocks = 1;
        u.block_size = 1ULL << exponent;
        free(u.packed);
        u.packed = malloc((size_t)u.block_size);
        u.block = malloc((size_t)u.block_size);
        u.sizes = malloc((size_t)u.count * 4);
        if (!u.packed || !u.block || !u.sizes) { result = RF_NSZ_MEMORY; goto done; }
        for (uint32_t i = 0; i < u.count; i++) {
            uint8_t v[4];
            if (in_read(&u, v, 4) != 4) goto done;
            u.sizes[i] = le32(v);
        }
    } else {
        if (fseeko(in, mark, SEEK_SET) != 0) goto done;
        u.stream = ZSTD_createDStream();
        if (!u.stream) { result = RF_NSZ_MEMORY; goto done; }
        ZSTD_initDStream(u.stream);
        u.input.src = u.packed;
    }

    // Les sections à la suite, à partir de la fin de l'en-tête : rechiffrées quand elles l'étaient (3 : CTR,
    // 4 : BKTR), telles quelles sinon. Un trou entre deux sections passe tel quel.
    uint64_t at = NCZ_HEAD;
    for (uint64_t i = 0; i < count; i++) {
        section_t *s = &sections[i];
        uint64_t end = s->offset + s->size;
        if (end < s->offset || end <= at) continue;
        for (int pass = 0; pass < 2; pass++) {
            // Passe 0 : le trou avant la section ; passe 1 : la section.
            uint64_t from = at, to = pass == 0 ? (s->offset > at ? s->offset : at) : end;
            if (to <= from) continue;
            int crypted = pass == 1 && (s->crypto == 3 || s->crypto == 4);
            ctr_t ctr = { NULL };
            if (crypted && ctr_open(&ctr, s->key, s->counter, from) != 0) { ctr_close(&ctr); goto done; }
            while (from < to) {
                size_t n = to - from > CHUNK ? CHUNK : (size_t)(to - from);
                size_t got = unpack_read(&u, buffer, n);
                if (u.error) { ctr_close(&ctr); result = u.error; goto done; }
                if (got == 0) break;
                if (crypted && ctr_crypt(&ctr, buffer, got) != 0) { ctr_close(&ctr); goto done; }
                if (fwrite(buffer, 1, got, out) != got) { ctr_close(&ctr); result = RF_NSZ_WRITE; goto done; }
                from += got;
            }
            ctr_close(&ctr);
            // Données finies avant la fin annoncée : le fichier est tronqué.
            if (from < to) goto done;
            at = to;
        }
    }
    *written = at;
    result = RF_NSZ_OK;

done:
    unpack_close(&u);
    free(sections);
    return result;
}

// MARK: - Le .nsz

typedef struct { uint64_t offset, size; uint32_t name; } entry_t;

static int ends_with(const char *name, const char *suffix) {
    size_t a = strlen(name), b = strlen(suffix);
    return a >= b && strcasecmp(name + a - b, suffix) == 0;
}

/// L'en-tête d'une partition PFS0 : ses fichiers et leurs noms. Rend la taille de l'en-tête, 0 si ce n'en est pas un.
static uint64_t read_pfs0(FILE *in, entry_t **entries, uint32_t *count, char **names, uint32_t *names_size) {
    uint8_t head[16];
    *entries = NULL;
    *names = NULL;
    if (fread(head, 1, 16, in) != 16 || memcmp(head, "PFS0", 4) != 0) return 0;
    *count = le32(head + 4);
    *names_size = le32(head + 8);
    if (*count == 0 || *count > 0x4000 || *names_size == 0 || *names_size > (1u << 22)) return 0;
    *entries = calloc(*count, sizeof **entries);
    *names = calloc((size_t)*names_size + 1, 1);
    if (!*entries || !*names) return 0;
    for (uint32_t i = 0; i < *count; i++) {
        uint8_t raw[24];
        if (fread(raw, 1, 24, in) != 24) return 0;
        (*entries)[i].offset = le64(raw);
        (*entries)[i].size = le64(raw + 8);
        (*entries)[i].name = le32(raw + 16);
        if ((*entries)[i].name >= *names_size) return 0;
    }
    if (fread(*names, 1, *names_size, in) != *names_size) return 0;
    return 16 + (uint64_t)*count * 24 + *names_size;
}

int rf_nsz_check(const char *path) {
    FILE *in = fopen(path, "rb");
    if (!in) return 0;
    entry_t *entries;
    char *names;
    uint32_t count = 0, names_size = 0;
    int found = 0;
    if (read_pfs0(in, &entries, &count, &names, &names_size)) {
        for (uint32_t i = 0; i < count; i++) if (ends_with(names + entries[i].name, ".ncz")) found = 1;
    }
    free(entries);
    free(names);
    fclose(in);
    return found;
}

int rf_nsz_to_nsp(const char *in_path, const char *out_path) {
    FILE *in = fopen(in_path, "rb");
    if (!in) return RF_NSZ_OPEN;
    entry_t *entries = NULL, *made = NULL;
    char *names = NULL;
    uint8_t *buffer = NULL, *head = NULL;
    uint32_t count = 0, names_size = 0;
    FILE *out = NULL;
    int result = RF_NSZ_FORMAT;

    uint64_t base = read_pfs0(in, &entries, &count, &names, &names_size);
    if (!base) goto done;
    out = fopen(out_path, "wb");
    if (!out) { result = RF_NSZ_WRITE; goto done; }
    buffer = malloc(CHUNK);
    made = calloc(count, sizeof *made);
    head = calloc(1, (size_t)base);
    if (!buffer || !made || !head) { result = RF_NSZ_MEMORY; goto done; }
    setvbuf(out, NULL, _IOFBF, CHUNK);
    // La place de l'en-tête (écrit à la fin, une fois les tailles connues) : la même, les noms gardant leur longueur.
    if (fwrite(head, 1, (size_t)base, out) != base) { result = RF_NSZ_WRITE; goto done; }

    uint64_t at = 0;
    for (uint32_t i = 0; i < count; i++) {
        char *name = names + entries[i].name;
        made[i].offset = at;
        made[i].name = entries[i].name;
        if (fseeko(in, (off_t)(base + entries[i].offset), SEEK_SET) != 0) { result = RF_NSZ_FORMAT; goto done; }
        if (ends_with(name, ".ncz")) {
            uint64_t size = 0;
            result = ncz_to_nca(in, entries[i].size, out, buffer, &size);
            if (result != RF_NSZ_OK) goto done;
            made[i].size = size;
            // « .ncz » devient « .nca ».
            size_t length = strlen(name);
            name[length - 1] = name[length - 1] == 'Z' ? 'A' : 'a';
        } else {
            for (uint64_t left = entries[i].size; left > 0;) {
                size_t n = left > CHUNK ? CHUNK : (size_t)left;
                if (fread(buffer, 1, n, in) != n) { result = RF_NSZ_FORMAT; goto done; }
                if (fwrite(buffer, 1, n, out) != n) { result = RF_NSZ_WRITE; goto done; }
                left -= n;
            }
            made[i].size = entries[i].size;
        }
        at += made[i].size;
        result = RF_NSZ_FORMAT;
    }

    memcpy(head, "PFS0", 4);
    put32(head + 4, count);
    put32(head + 8, names_size);
    for (uint32_t i = 0; i < count; i++) {
        uint8_t *raw = head + 16 + (size_t)i * 24;
        put64(raw, made[i].offset);
        put64(raw + 8, made[i].size);
        put32(raw + 16, made[i].name);
    }
    memcpy(head + 16 + (size_t)count * 24, names, names_size);
    if (fseeko(out, 0, SEEK_SET) != 0 || fwrite(head, 1, (size_t)base, out) != base) { result = RF_NSZ_WRITE; goto done; }
    result = RF_NSZ_OK;

done:
    if (out && fclose(out) != 0 && result == RF_NSZ_OK) result = RF_NSZ_WRITE;
    if (out && result != RF_NSZ_OK) remove(out_path);
    fclose(in);
    free(entries);
    free(made);
    free(names);
    free(buffer);
    free(head);
    return result;
}
