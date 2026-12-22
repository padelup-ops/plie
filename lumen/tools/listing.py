"""La fiche App Store de Lumen Clash, en français et en anglais, lue par `release.py`.

Lancé seul, vérifie les longueurs imposées par l'App Store :

    python3 lumen/tools/listing.py
"""

import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

BASE = "https://web-production-39cec913.up.railway.app"
PRIVACY = BASE + "/privacy.html"
SUPPORT = BASE + "/site/#questions"
MARKETING = BASE + "/site/"

# Jeux, puis action (on vise, on tire, on esquive) et famille (un jeu de salon à plusieurs).
CATEGORIES = ["GAMES", "GAMES_ACTION", "GAMES_FAMILY"]

# Classification par âge : tout est à « non » ou « aucun », sauf ce qui suit.
# Des tirs de lumière sur des drones et sur ses amis, sans sang ni blessure ; un blaster de science-fiction à l'écran.
AGE = {"violenceCartoonOrFantasy": "INFREQUENT_OR_MILD", "gunsOrOtherWeapons": "INFREQUENT_OR_MILD"}

# Les textes : un fichier par langue dans tools/fiche/.
# code App Store Connect : (fichier, langue des captures d'écran)
# Le jeu lui-même parle français, anglais, espagnol, allemand, russe et arabe. Tant que le build publié n'a pas
# le japonais, le chinois et le coréen, ces fiches montrent les captures en anglais (SHOTS_PENDING).
SHOTS_PENDING = {"ja": "en", "zh": "en", "ko": "en"}
_FILES = {
    "fr-FR": ("fr", "fr"), "fr-CA": ("fr", "fr"),
    "en-US": ("en", "en"), "en-GB": ("en", "en"), "en-AU": ("en", "en"), "en-CA": ("en", "en"),
    "es-ES": ("es", "es"), "es-MX": ("es", "es"),
    "de-DE": ("de", "de"),
    "ru": ("ru", "ru"),
    "ar-SA": ("ar", "ar"),
    "ja": ("ja", "ja"),
    "zh-Hans": ("zh_hans", "zh"), "zh-Hant": ("zh_hant", "zh"),
    "ko": ("ko", "ko"),
}
LOCALES = {}
for _code, (_file, _shots) in _FILES.items():
    LOCALES[_code] = (importlib.import_module("fiche." + _file).TEXT, SHOTS_PENDING.get(_shots, _shots))

# Ce que les testeurs TestFlight lisent sous « À tester ».
BETA_NOTES = {
    "fr-FR": "À essayer : une partie en Solo (caméra, visée, esquive d'un pas de côté), le Contre la montre, "
             "un duel à deux téléphones avec le scan des tenues, et l'achat du Pass Arène (gratuit en test). "
             "Nouveau : sons et musique refaits, et le radar sur Apple Watch (ouvre l'app sur la montre, puis lance "
             "un Solo sur l'iPhone).",
    "en-US": "Please try: a Solo game (camera, aiming, sidestep dodge), Time Attack, a duel on two phones with the "
             "outfit scan, and buying the Arena Pass (free while testing). New: reworked sounds and music, and the "
             "radar on Apple Watch (open the app on the watch, then start a Solo game on the iPhone).",
}

REVIEW = (
    "Lumen Clash is an augmented-reality laser tag game. No account is needed and there are no ads.\n\n"
    "SOLO (one device is enough): on the home screen tap SOLO, allow the camera and motion access, then move the "
    "device to aim and hold FIRE. Drones appear around you over the camera view; a radar shows where they are. "
    "Solo works offline.\n\n"
    "MULTIPLAYER (two devices): tap CREATE on one device, then enter the 4-letter code (or scan the QR code) on the "
    "other. Before the match each player is scanned once by another player's camera so the game can tell players "
    "apart by the colours of their outfit. The camera feed is processed on the device with an on-device pose model; "
    "it is never recorded or uploaded. The game server only relays game events (name typed by the player, shots, "
    "scores) and keeps nothing after the match.\n\n"
    "IN-APP PURCHASE: one non-consumable, \"Arena Pass\" (com.padelup.lumenclash.pass). The free tier is Solo, "
    "2-player duels and three blasters (Pulse, Scatter, and Needle earned at career rank 3). To see the purchase "
    "sheet: on the home screen tap a blaster tagged PASS, or the \"Arena Pass\" bar. The Pass unlocks all eight "
    "blasters, 3 to 12 player matches and the Teams, Co-op and Sentinel modes. \"Restore purchases\" is on the same "
    "sheet. Only the host of a match needs the Pass.\n\n"
    "DEVICE SUPPORT: iPhone and iPad. On devices with ARKit world tracking the game also follows the player's steps "
    "(sidestep to dodge a shot). The app asks for the camera (to show the arena and detect players) and motion "
    "(to aim by moving the device). It shows a safety reminder before the first game: play in a clear space.\n\n"
    "APPLE WATCH (optional companion): the watch app is a second screen for the game on the iPhone, it does nothing "
    "on its own. Open Lumen Clash on the paired watch (it says \"Start a game on your iPhone\"), then start a SOLO "
    "game on the iPhone: the watch shows the radar (enemies around the player), health, wave or time left and "
    "score, and taps the wrist when the player is hit or when an enemy closes in outside the phone's view. "
    "Settings on the iPhone show an \"Apple Watch\" line when a watch is paired. No data is collected on the watch."
)


def check():
    for code, (m, _) in LOCALES.items():
        assert len(m["name"]) <= 30, (code, "nom", len(m["name"]))
        assert len(m["subtitle"]) <= 30, (code, "sous-titre", len(m["subtitle"]))
        assert len(m["keywords"]) <= 100, (code, "mots-clés", len(m["keywords"]))
        assert len(m["promo"]) <= 170, (code, "promo", len(m["promo"]))
        assert len(m["description"]) <= 4000, (code, "description", len(m["description"]))
    for code, text in BETA_NOTES.items():
        assert len(text) <= 4000, (code, "à tester")
    assert len(REVIEW) <= 4000, len(REVIEW)


check()

if __name__ == "__main__":
    for code in sorted(LOCALES):
        m = LOCALES[code][0]
        print(code.ljust(8), "| nom", len(m["name"]), "| sous-titre", len(m["subtitle"]), "| mots-clés", len(m["keywords"]),
              "| promo", len(m["promo"]), "| description", len(m["description"]))
    print(len(LOCALES), "langues | notes pour Apple :", len(REVIEW), "caractères")
