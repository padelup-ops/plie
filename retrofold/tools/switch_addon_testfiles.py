#!/usr/bin/env python3
"""Fichiers d'essai pour l'import des mises à jour et DLC Switch (CI seulement) : une fausse header_key, et trois
faux .nsp dont les en-têtes NCA sont chiffrés comme les vrais (AES-128-XTS, numéro de secteur en grand-boutiste).
Aucun contenu Nintendo : des identifiants inventés (0100ABCD0001xxxx) et des octets vides."""
import os, struct, sys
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
    return ("%016x" % title_id) + "0" * 16 + ".tik", bytes(0x2C0)

def main(out):
    os.makedirs(os.path.join(out, "nsp"), exist_ok=True)
    with open(os.path.join(out, "prod.keys"), "w") as f:
        f.write("header_key = %s\n" % KEY.hex())
    base, update, dlc1, dlc2 = 0x0100ABCD00010000, 0x0100ABCD00010800, 0x0100ABCD00011001, 0x0100ABCD00011002
    games = {
        "Test Game.nsp": [("a0.cnmt.nca", nca(base, 1)), ("a1.nca", nca(base, 0)), tik(base)],
        "Test Game Update [v65536].nsp": [("b0.cnmt.nca", nca(update, 1)), ("b1.nca", nca(update, 0)), tik(update)],
        "Test Game DLC.nsp": [("c0.cnmt.nca", nca(dlc1, 1)), ("c1.nca", nca(dlc1, 5)),
                              ("d0.cnmt.nca", nca(dlc2, 1)), ("d1.nca", nca(dlc2, 5)), tik(dlc1), tik(dlc2)],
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
    print("expected: games/%016x/updates.json -> Test Game Update [v65536].nsp ; dlc.json -> %d, %d" % (base, dlc1, dlc2))

if __name__ == "__main__":
    main(sys.argv[1])
