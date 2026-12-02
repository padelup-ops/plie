"""ROM d'essai de la Game Pak pour les consoles sans jeu libre facile à télécharger : chacune ne fait que colorer
l'écran, assez pour voir le cœur charger le jeu, tourner et afficher. Écrites ici, octet par octet ; aucune n'est un jeu.

    python3 gamepak_testroms.py DOSSIER [PROGRAMME_PS1.exe]

Sortie : essai-sms.sms (bleu), essai-gg.gg (vert), essai-md.md (bleu), essai-pce.pce (bleu) et, avec un programme
PlayStation (PS-X EXE, par exemple le « Hello World » libre de PeterLemon/PSX), essai-ps1.iso : un disque ISO 9660
qui le lance.
"""
import os
import struct
import sys


def sega_8bit(game_gear):
    """Master System / Game Gear (Z80) : allume l'écran et remplit la palette d'une couleur, puis boucle."""
    code = bytes([
        0xF3,              # di
        0xED, 0x56,        # im 1
        0x31, 0xF0, 0xDF,  # ld sp, $DFF0
        0x3E, 0x40, 0xD3, 0xBF, 0x3E, 0x81, 0xD3, 0xBF,  # registre 1 du VDP = $40 : écran allumé
        0xAF, 0xD3, 0xBF, 0x3E, 0xC0, 0xD3, 0xBF,        # écriture en mémoire de palette, adresse 0
        0x06, 64 if game_gear else 32,                   # ld b, nombre d'octets de palette
        0x3E, 0xF0 if game_gear else 0x30,               # ld a, vert (Game Gear) ou bleu (Master System)
        0xD3, 0xBE,        # out ($BE), a
        0x10, 0xFC,        # djnz : encore
        0x18, 0xFE,        # jr $ : boucle
    ])
    rom = bytearray(32 * 1024)
    rom[:len(code)] = code
    rom[0x7FF0:0x7FF8] = b"TMR SEGA"
    rom[0x7FFF] = 0x6C if game_gear else 0x4C  # région (6 : Game Gear, 4 : Master System export), 32 Ko
    return bytes(rom)


def mega_drive():
    """Mega Drive (68000) : allume l'écran, fond de couleur 0, couleur 0 = bleu, puis boucle."""
    rom = bytearray(128 * 1024)
    rom[0:8] = struct.pack(">II", 0x00FFFE00, 0x200)          # pile, point d'entrée
    for v in range(2, 64):
        rom[v * 4:v * 4 + 4] = struct.pack(">I", 0x200)       # toutes les autres interruptions : au début
    rom[0x100:0x110] = b"SEGA MEGA DRIVE "
    rom[0x120:0x150] = b"RETROFOLD ESSAI".ljust(48)
    rom[0x150:0x180] = b"RETROFOLD TEST".ljust(48)
    rom[0x1A0:0x1A8] = struct.pack(">II", 0, len(rom) - 1)
    rom[0x1F0:0x1F3] = b"JUE"
    code = bytes.fromhex(
        "33FC800400C00004"      # move.w #$8004, $C00004 : registre 0
        "33FC814400C00004"      # registre 1 : écran allumé, mode 5
        "33FC870000C00004"      # registre 7 : fond = couleur 0
        "23FCC000000000C00004"  # move.l #$C0000000, $C00004 : écriture en mémoire de palette, adresse 0
        "33FC0E0000C00000"      # move.w #$0E00, $C00000 : couleur 0 = bleu
        "60FE"                  # bra.s : boucle
    )
    rom[0x200:0x200 + len(code)] = code
    return bytes(rom)


def pc_engine():
    """PC Engine (HuC6280) : couleur 0 de la palette = bleu, fond allumé, puis boucle. 8 Ko, démarre en $E000."""
    code = bytes([
        0x78, 0xD4, 0xD8,              # sei, csh (vitesse haute), cld
        0xA2, 0xFF, 0x9A,              # ldx #$FF, txs
        0xA9, 0xFF, 0x53, 0x01,        # lda #$FF, tam #$01 : entrées-sorties en $0000
        0xA9, 0xF8, 0x53, 0x02,        # lda #$F8, tam #$02 : mémoire vive en $2000
        0x9C, 0x02, 0x04, 0x9C, 0x03, 0x04,  # adresse de palette du VCE = 0
        0xA9, 0x07, 0x8D, 0x04, 0x04,  # couleur : bleu ($007)
        0x9C, 0x05, 0x04,
        0x03, 0x05, 0x13, 0x80, 0x23, 0x00,  # registre 5 du VDC : fond allumé
        0x80, 0xFE,                    # bra : boucle
    ])
    rom = bytearray(8 * 1024)
    rom[:len(code)] = code
    for v in range(0x1FF6, 0x2000, 2):
        rom[v:v + 2] = struct.pack("<H", 0xE000)  # tous les vecteurs vers le début
    return bytes(rom)


def both16(v):
    return struct.pack("<H", v) + struct.pack(">H", v)


def both32(v):
    return struct.pack("<I", v) + struct.pack(">I", v)


def dir_record(name, lba, size, is_dir):
    n = len(name)
    body = (both32(lba) + both32(size) + bytes([126, 1, 1, 0, 0, 0, 0]) + bytes([2 if is_dir else 0, 0, 0])
            + both16(1) + bytes([n]) + name)
    rec = bytes([0, 0]) + body
    if len(rec) % 2:
        rec += b"\0"
    return bytes([len(rec)]) + rec[1:]


def playstation_iso(exe):
    """Un disque ISO 9660 (secteurs de 2048 octets) nommé PLAYSTATION, avec SYSTEM.CNF qui lance le programme."""
    cnf = b"BOOT = cdrom:\\PSX.EXE;1\r\nTCB = 4\r\nEVENT = 10\r\nSTACK = 801FFFF0\r\n"
    sec = 2048
    root_lba, cnf_lba, exe_lba = 20, 21, 22
    exe_secs = (len(exe) + sec - 1) // sec
    total = max(exe_lba + exe_secs, 600)  # plus d'un mégaoctet, comme un vrai disque
    img = bytearray(total * sec)

    root = dir_record(b"\0", root_lba, sec, True) + dir_record(b"\1", root_lba, sec, True)
    root += dir_record(b"PSX.EXE;1", exe_lba, len(exe), False) + dir_record(b"SYSTEM.CNF;1", cnf_lba, len(cnf), False)
    img[root_lba * sec:root_lba * sec + len(root)] = root
    img[cnf_lba * sec:cnf_lba * sec + len(cnf)] = cnf
    img[exe_lba * sec:exe_lba * sec + len(exe)] = exe

    path = bytes([1, 0]) + struct.pack("<I", root_lba) + struct.pack("<H", 1) + b"\0\0"
    path_be = bytes([1, 0]) + struct.pack(">I", root_lba) + struct.pack(">H", 1) + b"\0\0"
    img[18 * sec:18 * sec + len(path)] = path
    img[19 * sec:19 * sec + len(path_be)] = path_be

    pvd = bytearray(sec)
    pvd[0:7] = b"\x01CD001\x01"
    pvd[8:40] = b"PLAYSTATION".ljust(32)
    pvd[40:72] = b"RETROFOLD_TEST".ljust(32)
    pvd[80:88] = both32(total)
    pvd[120:124] = both16(1)
    pvd[124:128] = both16(1)
    pvd[128:132] = both16(sec)
    pvd[132:140] = both32(len(path))
    pvd[140:144] = struct.pack("<I", 18)
    pvd[148:152] = struct.pack(">I", 19)
    pvd[156:190] = dir_record(b"\0", root_lba, sec, True)
    for o, n in ((190, 128), (318, 128), (446, 128), (574, 128), (702, 37), (739, 37), (776, 37)):
        pvd[o:o + n] = b" " * n
    pvd[813:881] = (b"0" * 16 + b"\0") * 4
    pvd[881] = 1
    img[16 * sec:17 * sec] = pvd
    img[17 * sec:17 * sec + 7] = b"\xffCD001\x01"
    return bytes(img)


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    files = {
        "essai-sms.sms": sega_8bit(False),
        "essai-gg.gg": sega_8bit(True),
        "essai-md.md": mega_drive(),
        "essai-pce.pce": pc_engine(),
    }
    if len(sys.argv) > 2:
        exe = open(sys.argv[2], "rb").read()
        if exe[:8] != b"PS-X EXE":
            sys.exit(f"{sys.argv[2]} n'est pas un programme PlayStation (PS-X EXE)")
        files["essai-ps1.iso"] = playstation_iso(exe)
    for name, data in files.items():
        with open(os.path.join(out, name), "wb") as f:
            f.write(data)
        print(name, len(data))


if __name__ == "__main__":
    main()
