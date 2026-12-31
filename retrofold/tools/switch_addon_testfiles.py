#!/usr/bin/env python3
"""Fichiers d'essai pour l'import des mises à jour et DLC Switch (CI seulement) : une fausse header_key, et trois
faux .nsp dont les en-têtes NCA sont chiffrés comme les vrais (AES-128-XTS, numéro de secteur en grand-boutiste).
La mise à jour est complète (sa fiche cnmt et ses données de contrôle), pour que le moteur y lise « 1.2.0 » ; les
deux DLC ont leur fiche cnmt, pour qu'il y lise leurs versions (v65536 et v131072, que le nom du fichier ne dit pas).
Aucun contenu Nintendo : des identifiants inventés (0100ABCD0001xxxx) et des octets vides."""
import hashlib, os, struct, sys
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

KEY = bytes(range(0x20, 0x40))  # fausse header_key, 32 octets

def nca(title_id, content_type):
    h = bytearray(0x400)
    h[0x200:0x204] = b"NCA3"
    h[0x205] = content_type
    struct.pack_into("<Q", h, 0x208, 0xC00)
    struct.pack_into("<Q", h, 0x210, title_id)
    out = b""
    for sector in range(2):
        tweak = sector.to_bytes(16, "big")
        enc = Cipher(algorithms.AES(KEY), modes.XTS(tweak)).encryptor()
        out += enc.update(bytes(h[sector * 0x200:(sector + 1) * 0x200])) + enc.finalize()
    return out + bytes(0x800)

def sha(b):
    return hashlib.sha256(b).digest()

def pad(b, size):
    return b + bytes(-len(b) % size)

def full_nca(title_id, content_type, fs_type, hash_type, hash_info, section):
    """Un NCA lisible en entier : une section, en clair (chiffrement « aucun »), l'en-tête chiffré comme les vrais."""
    section = pad(section, 0x200)
    fs = bytearray(0x200)
    struct.pack_into("<HBBB", fs, 0, 2, fs_type, hash_type, 1)
    fs[8:8 + len(hash_info)] = hash_info
    h = bytearray(0xC00)
    h[0x200:0x204] = b"NCA3"
    h[0x205] = content_type
    struct.pack_into("<QQ", h, 0x208, 0xC00 + len(section), title_id)
    struct.pack_into("<II", h, 0x240, 0xC00 // 0x200, (0xC00 + len(section)) // 0x200)
    h[0x280:0x2A0] = sha(bytes(fs))
    h[0x400:0x600] = fs
    out = b""
    for sector in range(6):
        enc = Cipher(algorithms.AES(KEY), modes.XTS(sector.to_bytes(16, "big"))).encryptor()
        out += enc.update(bytes(h[sector * 0x200:(sector + 1) * 0x200])) + enc.finalize()
    return out + section

def control_nca(title_id, version):
    """Les données de contrôle : un RomFS avec un seul fichier, control.nacp, qui porte la version affichée."""
    nacp = bytearray(0x4000)
    nacp[0x3060:0x3070] = version.encode().ljust(0x10, b"\0")
    none = 0xFFFFFFFF
    name = b"control.nacp"
    dir_hash, dirs = struct.pack("<I", 0), struct.pack("<IIIIII", 0, none, none, 0, none, 0)
    file_hash, files = struct.pack("<I", 0), struct.pack("<IIQQII", 0, none, 0, len(nacp), none, len(name)) + name
    data_at = 0x200
    tables, at, where = b"", data_at + len(nacp), []
    for t in (dir_hash, dirs, file_hash, files):
        where += [at + len(tables), len(t)]
        tables += t
    romfs = pad(struct.pack("<10Q", 0x50, *where, data_at), data_at) + bytes(nacp) + tables
    # Six niveaux : les données, et au-dessus les empreintes de chaque bloc du niveau du dessous.
    block = 0x4000
    levels = [romfs]
    for _ in range(5):
        below = pad(levels[0], block)
        levels.insert(0, b"".join(sha(below[i:i + block]) for i in range(0, len(below), block)))
    info, body = b"", b""
    for level in levels:
        info += struct.pack("<QQII", len(body), len(level), 14, 0)
        body += pad(level, block)
    info = b"IVFC" + struct.pack("<III", 0x20000, 0x20, 7) + info + bytes(0x20) + sha(pad(levels[0], block))
    return full_nca(title_id, 2, 0, 3, info, body)

def meta_nca(title_id, base, version, contents, meta_type=0x81):
    """La fiche (cnmt) d'une mise à jour (0x81) ou d'un DLC (0x82) : la liste de ses NCA. contents : (identifiant,
    NCA, type)."""
    # Après l'en-tête commun : le jeu, puis ce que chaque sorte de fiche ajoute (0x18 octets, ou 0x10 pour un DLC).
    more = struct.pack("<QIIQ", base, 0, 0, 0) if meta_type == 0x81 else struct.pack("<QI4x", base, 0)
    cnmt = struct.pack("<QIBBHHHB3xI4x", title_id, version, meta_type, 0, len(more), len(contents), 0, 0, 0) + more
    for ident, blob, kind in contents:
        cnmt += sha(blob) + ident + len(blob).to_bytes(6, "little") + bytes([kind, 0])
    name = "Patch" if meta_type == 0x81 else "AddOnContent"
    data = pfs0([("%s_%016x.cnmt" % (name, title_id), cnmt + bytes(0x20))])
    table = sha(data)
    info = sha(table) + struct.pack("<IIQQQQ", 0x1000, 2, 0, len(table), 0x200, len(data))
    return full_nca(title_id, 1, 1, 2, info, pad(table, 0x200) + data)

def full_update(title_id, base, version, shown):
    control = control_nca(title_id, shown)
    ident = sha(control)[:16]
    meta = meta_nca(title_id, base, version, [(ident, control, 3)])
    return [(sha(meta)[:16].hex() + ".cnmt.nca", meta), (ident.hex() + ".nca", control), tik(title_id)]

def full_dlc(title_id, base, version):
    """Un DLC : sa fiche complète (le moteur y lit sa version) et ses données, vides."""
    data = nca(title_id, 5)
    ident = sha(data)[:16]
    meta = meta_nca(title_id, base, version, [(ident, data, 2)], meta_type=0x82)
    return [(sha(meta)[:16].hex() + ".cnmt.nca", meta), (ident.hex() + ".nca", data), tik(title_id)]

def pfs0(files):
    names = b"".join(n.encode() + b"\0" for n, _ in files)
    names += bytes((-len(names)) % 0x20)
    entries, data, name_at = b"", b"", 0
    for n, blob in files:
        entries += struct.pack("<QQII", len(data), len(blob), name_at, 0)
        name_at += len(n) + 1
        data += blob
    return b"PFS0" + struct.pack("<III", len(files), len(names), 0) + entries + names + data

def tik(title_id):
    rights = title_id.to_bytes(8, "big") + bytes(8)
    t = bytearray(0x2C0)
    struct.pack_into("<I", t, 0, 0x10004)  # signature RSA-2048 (vide)
    t[0x2A0:0x2B0] = rights
    struct.pack_into("<I", t, 0x2B8, 0x2C0)
    return rights.hex() + ".tik", bytes(t)

def main(out):
    os.makedirs(os.path.join(out, "nsp"), exist_ok=True)
    with open(os.path.join(out, "prod.keys"), "w") as f:
        f.write("header_key = %s\n" % KEY.hex())
    base, update, dlc1, dlc2 = 0x0100ABCD00010000, 0x0100ABCD00010800, 0x0100ABCD00011001, 0x0100ABCD00011002
    games = {
        "Test Game.nsp": [("a0.cnmt.nca", nca(base, 1)), ("a1.nca", nca(base, 0)), tik(base)],
        "Test Game Update [v65536].nsp": full_update(update, base, 65536, "1.2.0"),
        "Test Game DLC.nsp": full_dlc(dlc1, base, 65536) + full_dlc(dlc2, base, 131072),
    }
    for name, files in games.items():
        with open(os.path.join(out, "nsp", name), "wb") as f:
            f.write(pfs0(files))
    # Saves : l'index du moteur (KeyValueArchive de LibHac) qui range le jeu sous l'id 2 et un autre jeu sous
    # l'id 3, leurs dossiers, et les fichiers d'une sauvegarde venue d'ailleurs (comme ceux de Texel).
    def entry(program_id, save_type, save_id):
        key = struct.pack("<Q16sQBBH", program_id, bytes(16), 0, save_type, 0, 0).ljust(0x40, b"\0")
        value = struct.pack("<Qq", save_id, 0x100000).ljust(0x40, b"\0")
        return b"IMEN" + struct.pack("<II", len(key), len(value)) + key + value
    kv = b"IMKV" + struct.pack("<II", 0, 2) + entry(0x0100FFFF00000000, 1, 3) + entry(base, 1, 2)
    idx = os.path.join(out, "bis/system/save/8000000000000000/0")
    os.makedirs(idx, exist_ok=True)
    open(os.path.join(idx, "imkvdb.arc"), "wb").write(kv)
    for sid, name in ((2, "ancienne.bin"), (3, "autre-jeu.bin")):
        d = os.path.join(out, "bis/user/save/%016x/0" % sid)
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, name), "wb").write(b"old")
    os.makedirs(os.path.join(out, "save"), exist_ok=True)
    for name in ("Data0", "Data1", "SlotSystem0", "SlotSystem1", "System"):
        open(os.path.join(out, "save", name), "wb").write(name.encode() * 64)
    print("expected: save 0000000000000002/0 and /1 = Data0 Data1 SlotSystem0 SlotSystem1 System; 0000000000000003 untouched")
    print("expected: the update's version read by the engine -> 1.2.0 (v65536 : read from the name only)")
    print("expected: the DLC's versions read by the engine -> v65536, v131072 (the file's name gives none)")
    print("expected: games/%016x/updates.json -> Test Game Update [v65536].nsp ; dlc.json -> %d, %d" % (base, dlc1, dlc2))

if __name__ == "__main__":
    main(sys.argv[1])
