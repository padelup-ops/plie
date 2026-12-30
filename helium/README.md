# Hélium

Le suivi des traitements, un sachet par jour. App iPhone, iPhone Duo et iPad (iOS 17), en français et en anglais. Sans compte ni serveur.

- La prochaine prise est dans la poche du sachet : on la tire vers soi (ou on la maintient), le film cède, elle s'envole et se brise sur l'anneau du jour, qui avance.
- Un appui court ouvre la pilule : ses composants remplissent leurs sachets (part des apports de référence des étiquettes).
- L'horloge reporte ou saute ; la flèche annule ; l'anneau ouvre la journée et la semaine ; un glissement vers le haut montre demain.

| Où | Quoi |
| --- | --- |
| `Helium/Model, Dates, Planner, Nutrients, Store, Samples` | le cœur, sans interface, essayé par `Tests/main.swift` |
| `Helium/Physics` | la chute des pilules et des billes |
| `Helium/Shaders.metal` | le plastique du sachet et les pilules en relief ; `tools/apercu.mjs` les dessine sans Mac |
| `Helium/Stage, HomeView` | la scène et l'accueil |
| `Helium/DayView, EditorView, SettingsView, Notify` | la journée, la fiche d'un traitement, les réglages, les rappels |
| `store/`, `site/` | la fiche App Store (`store/fiche.md`), les affiches, l'assistance et la confidentialité |

Flux GitHub : **Helium - captures** compile, essaie et photographie (branche `ci-helium-shots`, réglages dans `ci.txt`) ;
**Helium - fiche** remplit la fiche App Store (branche `ci-helium-fiche`) ; **Helium - TestFlight** envoie un build.

Outils : `tools/textes.py` (traductions), `tools/icon.py` (icône), `tools/sons.py` (sons), `tools/plis.py` (texture des plis),
`tools/listing.py` (textes de la fiche).

Hélium est un aide-mémoire : pas de conseil médical, pas de vérification des doses ni des interactions.
