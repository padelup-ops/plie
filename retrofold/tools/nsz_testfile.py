#!/usr/bin/env python3
"""Faux jeux Switch compressés (.nsz) pour les essais de RetroFold : aucun contenu de Nintendo, que du bruit.

Écrit dans le dossier donné, pour chaque variante (flux, blocs, section avant 0x4000, trou avant la première section) :
  <nom>.nsp       le .nsp d'origine (un gros .nca « chiffré », un petit .cnmt.nca, un ticket)
  <nom>.nsz       le même, le gros .nca rangé en .ncz comme le fait l'outil nsz
et attendu.txt : l'empreinte SHA-256 de chaque .nsp. Le convertisseur de l'app (GBCore/nsz.c) doit rendre le .nsp
à l'octet près.

Usage : nsz_testfile.py dossier
"""
import hashlib, os, struct, sys
import zstandard
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

HEAD = 0x4000


def ctr(key, counter, offset, data):
    """AES-128-CTR comme sur la console : 8 octets du compteur de la section, puis la position / 16."""
    iv = counter[:8] + struct.pack(">Q", offset >> 4)
    enc = Cipher(algorithms.AES(key), modes.CTR(iv)).encryptor()
    return enc.update(b"\0" * (offset & 15) + data)[offset & 15:]


def noise(seed, size):
    """Des données qui se compressent en partie : du bruit, puis des répétitions."""
    out = bytearray()
    i = 0
    while len(out) < size:
        block = hashlib.sha256(b"%s-%d" % (seed, i)).digest()
        out += block * (1 if i % 3 == 0 else 40)
        i += 1
    return bytes(out[:size])


def make_nca(seed, layout):
    """layout : [(position, taille, chiffrement)] à la suite. Rend (nca chiffré, clair, sections)."""
    end = layout[-1][0] + layout[-1][1]
    plain = bytearray(noise(seed, end))
    nca = bytearray(plain)
    sections = []
    for n, (offset, size, crypto) in enumerate(layout):
        key = hashlib.md5(b"key%d" % n + seed).digest()
        counter = hashlib.md5(b"ctr%d" % n + seed).digest()
        if crypto in (3, 4):
            nca[offset:offset + size] = ctr(key, counter, offset, bytes(plain[offset:offset + size]))
        sections.append((offset, size, crypto, key, counter))
    return bytes(nca), bytes(plain), sections


def make_ncz(nca, plain, sections, blocks):
    out = bytearray(nca[:HEAD])
    out += b"NCZSECTN" + struct.pack("<Q", len(sections))
    for offset, size, crypto, key, counter in sections:
        out += struct.pack("<QQQQ", offset, size, crypto, 0) + key + counter
    body = plain[HEAD:]
    if blocks:
        exponent = 16
        size = 1 << exponent
        parts = [body[i:i + size] for i in range(0, len(body), size)]
        packed = []
        for n, part in enumerate(parts):
            z = zstandard.ZstdCompressor(level=3).compress(part)
            # Un bloc qui ne gagne rien est rangé tel quel (le bruit pur, ici un bloc sur quatre).
            packed.append(z if len(z) < len(part) and n % 4 != 1 else part)
        out += b"NCZBLOCK" + struct.pack("<BBBBIQ", 2, 1, 0, exponent, len(parts), len(body))
        out += b"".join(struct.pack("<I", len(p)) for p in packed) + b"".join(packed)
    else:
        out += zstandard.ZstdCompressor(level=3).compress(body)
    return bytes(out)


def pfs0(files):
    names = b""
    table = b""
    at = 0
    for name, data in files:
        table += struct.pack("<QQII", at, len(data), len(names), 0)
        names += name.encode() + b"\0"
        at += len(data)
    names += b"\0" * (-len(names) % 16 or 16)
    return b"PFS0" + struct.pack("<III", len(files), len(names), 0) + table + names + b"".join(d for _, d in files)


VARIANTS = {
    # Une section qui commence dans l'en-tête (0xC00), une en clair, une « BKTR ».
    "flux": (False, [(0xC00, 0x90400, 3), (0x91000, 0x30000, 1), (0xC1000, 0x7F200, 4)]),
    "blocs": (True, [(0xC00, 0x90400, 3), (0x91000, 0x30000, 1), (0xC1000, 0x7F200, 4)]),
    # La première section après 0x4000 : le trou passe tel quel.
    "trou": (False, [(0x8000, 0x60000, 3), (0x68000, 0x21000, 3)]),
    "blocs-trou": (True, [(0x8000, 0x60000, 3), (0x68000, 0x21000, 3)]),
}


def main(folder):
    os.makedirs(folder, exist_ok=True)
    lines = []
    for name, (blocks, layout) in VARIANTS.items():
        seed = name.encode()
        nca, plain, sections = make_nca(seed, layout)
        nca_name = hashlib.sha256(nca).hexdigest()[:32]
        small = [("%s.cnmt.nca" % ("c" * 32), noise(seed + b"cnmt", 0x1200)), ("%s.tik" % ("0" * 32), noise(seed + b"tik", 0x2C0))]
        nsp = pfs0([(nca_name + ".nca", nca)] + small)
        nsz = pfs0([(nca_name + ".ncz", make_ncz(nca, plain, sections, blocks))] + small)
        title = "Essai %s [0100000000001000][v0]" % name
        open(os.path.join(folder, title + ".nsp"), "wb").write(nsp)
        open(os.path.join(folder, title + ".nsz"), "wb").write(nsz)
        open(os.path.join(folder, name + ".ncz"), "wb").write(make_ncz(nca, plain, sections, blocks))
        open(os.path.join(folder, name + ".nca"), "wb").write(nca)
        lines.append("%s  %s  %d -> %d" % (hashlib.sha256(nsp).hexdigest(), title, len(nsz), len(nsp)))
    open(os.path.join(folder, "attendu.txt"), "w").write("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    main(sys.argv[1])
