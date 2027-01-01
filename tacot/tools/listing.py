"""La fiche App Store de Tacot, lue dans store/fiche.md (le seul endroit où les textes s'écrivent)."""
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
_t = open(os.path.join(HERE, "..", "store", "fiche.md"), encoding="utf-8").read()
SITE = "https://tacot-app.netlify.app"
CATEGORIES = ["UTILITIES", "SHOPPING"]
# Les pays où l'appli s'installe : ceux dont elle connaît les règles, plus la Suisse et le Luxembourg déjà choisis.
COUNTRIES = ["FRA", "BEL", "CHE", "LUX", "GBR", "DEU"]
_SECTIONS = {"Français": ("fr-FR", ""), "English (UK)": ("en-GB", "/en"), "Deutsch": ("de-DE", "/de"), "Nederlands": ("nl-NL", "/nl")}


def _field(part, name):
    return re.search(r"\| " + re.escape(name) + r" \| `?(.*?)`? \|", part).group(1)


LOCALES = {}
for _part in re.split(r"\n## ", _t):
    _title = re.sub(r"^\d+\. ", "", _part.split("\n")[0])
    if _title in _SECTIONS:
        _loc, _path = _SECTIONS[_title]
        LOCALES[_loc] = {"name": _field(_part, "Nom"), "subtitle": _field(_part, "Sous-titre"), "promo": _field(_part, "Texte promotionnel"),
                         "keywords": _field(_part, "Mots-clés"), "description": re.search(r"Description :\n\n```\n(.*?)\n```", _part, re.S).group(1),
                         "support": SITE + _path + "/", "privacy": SITE + _path + "/confidentialite"}
REVIEW = re.search(r"## 7\..*?```\n(.*?)\n```", _t, re.S).group(1)
BETA = {
    "fr-FR": "Ajoutez une capture d'une vraie annonce, ou essayez les 3 annonces d'exemple. L'achat du Pass se teste sans rien payer.",
    "en-GB": "Add a screenshot of a real ad, or try the 3 sample ads. Buying the Pass is free in this test version.",
    "de-DE": "Fügen Sie einen Screenshot einer echten Anzeige hinzu oder testen Sie die 3 Beispiele. Der Kauf des Pass kostet in dieser Testversion nichts.",
    "nl-NL": "Voeg een schermafbeelding van een echte advertentie toe of probeer de 3 voorbeelden. De Pass kopen kost niets in deze testversie.",
}
assert len(LOCALES) == 4 and len(REVIEW) < 4000

if __name__ == "__main__":
    for _k, _v in LOCALES.items():
        print(_k, _v["name"], "|", _v["subtitle"], "|", len(_v["description"]), _v["support"], _v["privacy"])
