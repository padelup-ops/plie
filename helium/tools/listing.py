"""La fiche App Store d'Hélium, en français et en anglais.

Ces textes sont ceux de `store/fiche.md`. Les outils de mise en vente complètent les champs restés vides, et
remplacent une ancienne version de ces mêmes textes (voir OURS). Ce qui a été saisi à la main n'est jamais remplacé.

Lancé seul, vérifie les longueurs imposées par l'App Store et écrit les textes dans store/fiche.md :

    python3 helium/tools/listing.py            (vérifie)
    python3 helium/tools/listing.py --fiche    (vérifie, puis réécrit les tableaux de store/fiche.md)
"""
import hashlib
import pathlib
import re
import sys

BUNDLE = "com.padelup.helium"
SKU = "helium-001"

# Forme et santé, puis Style de vie. Pas « Médecine » : l'app ne donne aucun conseil médical.
CATEGORIES = ["HEALTH_AND_FITNESS", "LIFESTYLE"]

LOCALES = {
    "fr-FR": {
        "name": "Hélium – Suivi de traitement",
        "subtitle": "Rappel de pilules et vitamines",
        "promo": "Votre journée tient dans un sachet : la prochaine prise attend dans la poche, vous la tirez, "
                 "elle sort. Rappels, reports et historique, sans compte ni publicité.",
        "keywords": "médicament,pilulier,santé,comprimé,gélule,complément,ordonnance,dose,prise,stock,magnésium,fer,oméga",
        "description": """Hélium range les prises de votre journée dans un sachet transparent. La prochaine descend dans la poche du bas. Vous la tirez vers vous : le film cède, elle sort du sachet et la journée avance.

LE SACHET DU JOUR
Chaque comprimé, gélule ou capsule a sa forme et sa couleur, celles que vous choisissez. Un regard suffit pour savoir ce qu'il reste à prendre. Vous pouvez même les bousculer du doigt.

TIRER POUR PRENDRE
Tirez la pilule de la poche, ou maintenez-la : elle s'envole vers l'anneau du jour et la prise est notée à la bonne heure. Une erreur ? Un toucher l'annule.

PLUS TARD
30 minutes, 1 heure, 4 heures, ou pas aujourd'hui : la prise change d'heure et le rappel suit.

CE QU'IL Y A DEDANS
Touchez une pilule : elle s'ouvre et ses composants remplissent leurs sachets. Pour les vitamines et les minéraux que vous avez recopiés de l'étiquette, Hélium affiche la part des apports de référence.

LA SEMAINE
Un anneau par jour, un segment par prise. Cochez une prise oubliée, revenez sur hier, voyez les jours complets.

CE QUE FAIT HÉLIUM
• Plusieurs prises par jour, tous les jours, certains jours de la semaine ou tous les X jours.
• Moments : au réveil, avec le repas, entre les repas, au coucher.
• Rappels à l'heure, avec « Pris » et « Plus tard » directement dans la notification.
• Date de fin pour un traitement court.
• Stock : Hélium prévient quand la boîte se vide.
• Historique à partager en un fichier, par exemple pour un rendez-vous.
• Français et anglais.

TOUT RESTE SUR L'IPHONE
Pas de compte, pas de serveur, pas de publicité, aucune donnée collectée.

Hélium est un aide-mémoire. L'app ne donne pas de conseil médical et ne remplace ni votre médecin ni votre pharmacien. Suivez toujours votre ordonnance et la notice.""",
    },
    "en-US": {
        "name": "Hélium – Pill Tracker",
        "subtitle": "Medication & vitamin reminder",
        "promo": "Your day fits in a pouch: the next pill waits in the pocket, you pull, it pops out. "
                 "Reminders, snooze and history, with no account and no ads.",
        "keywords": "medicine,meds,supplement,pillbox,organizer,dose,schedule,tablet,capsule,refill,magnesium,iron,omega",
        "description": """Hélium puts the pills of your day in a clear pouch. The next one drops into the pocket at the bottom. Pull it toward you: the film gives way, it pops out and your day moves on.

TODAY'S POUCH
Every tablet, capsule or softgel has the shape and colour you choose. One look tells you what is left to take. You can even push them around with a finger.

PULL TO TAKE
Pull the pill out of the pocket, or press and hold it: it flies to the ring of the day and the dose is logged at the right time. A mistake? One tap undoes it.

LATER
30 minutes, 1 hour, 4 hours, or not today: the dose moves and the reminder follows.

WHAT IS INSIDE
Tap a pill: it opens and its components fill their own pouches. For the vitamins and minerals you copied from the label, Hélium shows the share of the daily value.

YOUR WEEK
One ring per day, one segment per dose. Tick a dose you forgot, go back to yesterday, see your complete days.

WHAT HÉLIUM DOES
• Several doses a day, every day, on chosen weekdays or every X days.
• Moments: on waking, with a meal, between meals, before bed.
• Reminders on time, with "Taken" and "Later" right in the notification.
• An end date for short treatments.
• Stock: Hélium tells you when the box is running out.
• A history you can share as a file, for an appointment for example.
• English and French.

EVERYTHING STAYS ON YOUR IPHONE
No account, no server, no ads, no data collected.

Hélium is a memory aid. It gives no medical advice and does not replace your doctor or pharmacist. Always follow your prescription and the leaflet.""",
    },
}

# Ce que les testeurs TestFlight lisent sous « À tester ».
BETA_NOTES = {
    "fr-FR": "À essayer : « Essayer avec un exemple » au premier lancement ; tirer vers soi la pilule de la poche, ou la maintenir "
             "(prise), toucher court (composition), bouton horloge (reporter), flèche (annuler) ; le bouton rond de "
             "gauche (la semaine) ; ajouter un traitement ; les rappels et leurs boutons « Pris » et « Plus tard ».",
    "en-US": "Please try: \"Try with an example\" on first launch; pull the pill in the pocket toward you, or press and hold it (take), short tap "
             "(composition), clock button (snooze), arrow (undo); the round button on the left (your week); adding a "
             "treatment; reminders and their \"Taken\" and \"Later\" buttons.",
}

# Notes pour l'équipe de vérification d'Apple (celles de store/fiche.md).
REVIEW = """Hélium is a personal pill and supplement reminder. It needs no account and has no server: everything is stored on the device.

To see the app with content: on first launch tap "Try with an example" (or Settings > Load the example). This loads six fictional doses for the day; nothing is downloaded.

- Pull the pill in the bottom pocket toward you, or press and hold it: the dose is logged. The arrow button undoes it.
- Tap the pill: its composition, as typed by the user.
- Clock button: move the dose 30 minutes, 1 hour or 4 hours later, or skip it today.
- Round check button on the left: the day's list and the last seven days.

The app gives no medical advice, no dosage recommendation, no diagnosis and no interaction check. It is not a medical device. Names, amounts and times are typed by the user. The percentages shown for vitamins and minerals are the amounts typed by the user divided by the public reference intakes printed on food labels (EU Regulation 1169/2011, or FDA Daily Values in the US); the source is shown in the app, in Settings > About the reference intakes.

Notifications are optional and local. No ads, no analytics, no data collected."""

# Les versions précédentes de nos descriptions et de nos notes (empreintes). Un champ de la fiche qui contient encore
# l'une d'elles est mis à jour ; un texte inconnu a été écrit à la main, il est gardé.
# Avant de changer un de ces textes, ajouter ici l'empreinte de l'ancien : `python3 helium/tools/listing.py --empreintes`.
OURS = {
    "3c899c40a167ef3a", "cca580afaf584b2e", "f53db7dcefbfaa64", "ea4b5d2b5a80c028", "ecaa25f463d3e1ac",  # « appuyer »
}


def mark(text):
    return hashlib.sha256(text.strip().replace("\r\n", "\n").encode()).hexdigest()[:16]


def outdated(current, wanted):
    """Ce champ contient une ancienne version de notre propre texte."""
    return mark(current or "") in OURS and mark(current) != mark(wanted)


LIMITS = {"name": 30, "subtitle": 30, "keywords": 100, "promo": 170, "description": 4000}
LABELS = {"name": "Nom", "subtitle": "Sous-titre", "promo": "Texte promotionnel", "keywords": "Mots-clés"}


def check():
    for code, m in LOCALES.items():
        for field, limit in LIMITS.items():
            assert len(m[field]) <= limit, (code, field, len(m[field]), limit)
        assert not m["keywords"].endswith(","), code
        # Un mot-clé déjà dans le nom ou le sous-titre est une place perdue.
        for word in m["keywords"].split(","):
            assert word.lower() not in (m["name"] + " " + m["subtitle"]).lower(), (code, "déjà dans le nom", word)
    for code, text in BETA_NOTES.items():
        assert code in LOCALES and len(text) <= 4000, (code, "à tester")
    assert len(REVIEW) <= 4000, len(REVIEW)


def tables():
    """Les tableaux et descriptions de la fiche, pour store/fiche.md."""
    names = {"fr-FR": "français", "en-US": "anglais (États-Unis)"}
    out = []
    for code, m in LOCALES.items():
        out.append(f"### Textes : {names[code]}\n")
        out.append("| Champ | Texte |\n| --- | --- |")
        for field in ("name", "subtitle", "promo", "keywords"):
            out.append(f"| {LABELS[field]} ({len(m[field])}/{LIMITS[field]}) | `{m[field]}` |")
        out.append(f"\nDescription ({len(m['description'])}/4000) :\n\n```\n{m['description']}\n```\n")
    return "\n".join(out)


if __name__ == "__main__":
    check()
    for code, m in LOCALES.items():
        print(code, "| nom", len(m["name"]), "| sous-titre", len(m["subtitle"]), "| mots-clés", len(m["keywords"]),
              "| promo", len(m["promo"]), "| description", len(m["description"]))
    print("à tester", {c: len(t) for c, t in BETA_NOTES.items()}, "| vérification", len(REVIEW))
    if "--empreintes" in sys.argv:
        print("empreintes :", {c: mark(m["description"]) for c, m in LOCALES.items()}, "| vérification", mark(REVIEW))
    if "--fiche" in sys.argv:
        path = pathlib.Path(__file__).resolve().parent.parent / "store" / "fiche.md"
        text = path.read_text(encoding="utf-8")
        text = re.sub(r"<!-- textes -->.*<!-- fin des textes -->",
                      lambda _: "<!-- textes -->\n" + tables() + "\n<!-- fin des textes -->", text, flags=re.S)
        path.write_text(text, encoding="utf-8")
        print("store/fiche.md réécrit")
