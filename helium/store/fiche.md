# Hélium : la fiche App Store

Les longueurs sont vérifiées contre les limites d'Apple par `python3 helium/tools/listing.py` (les textes viennent
de ce fichier ; `--fiche` réécrit les tableaux ci-dessous).

## 1. L'identifiant de l'app

`com.padelup.helium` est créé par `helium/tools/setup.py` (flux « Helium - fiche »). Rien à cocher.

## 2. Créer la fiche (à la main : l'API d'Apple ne le permet pas)

appstoreconnect.apple.com → **Apps** → **+** → **Nouvelle app**

| Champ | Valeur |
| --- | --- |
| Plateformes | iOS |
| Nom | `Hélium – Suivi de traitement` |
| Langue principale | Français |
| Identifiant de lot | `com.padelup.helium` |
| SKU | `helium-001` |
| Accès utilisateur | Accès complet |

## 3. À répondre sur le site d'Apple (l'API ne le permet pas)

| Page | Réponse |
| --- | --- |
| Confidentialité de l'app | « Non, nous ne collectons pas de données », puis **Publier** |
| Classification par âge | « Thèmes de santé ou de bien-être » : Oui. Tout le reste : Non / Aucun |
| Dispositif médical réglementé (si demandé) | Non, l'app n'est pas un dispositif médical |
| Conformité de l'app, « Security Assessment » (Chine continentale) | Non : ni contenu généré par IA, ni messagerie |
| Conformité de l'app, « AI-Generated Content » (Chine continentale) | Non : aucune IA générative dans l'app |

## 4. Ce que les outils remplissent

Catégories (Forme et santé, Style de vie), droits sur le contenu, textes, adresses des pages, captures, copyright,
coordonnées et notes de vérification, build, prix (`store/release.json`, `"price"` en euros ; `"0"` : gratuite).
Rien ne part chez Apple tant que `"submit"` est à `false`.

| Champ | Valeur |
| --- | --- |
| Politique de confidentialité | `https://helium-traitement.netlify.app/fr/privacy.html` (anglais : `/en/privacy.html`) |
| Assistance | `https://helium-traitement.netlify.app/fr/` (anglais : `/en/`) |

## 5. Textes

<!-- textes -->
### Textes : français

| Champ | Texte |
| --- | --- |
| Nom (28/30) | `Hélium – Suivi de traitement` |
| Sous-titre (30/30) | `Rappel de pilules et vitamines` |
| Texte promotionnel (161/170) | `Votre journée tient dans un sachet : la prochaine prise attend dans la poche, vous la tirez, elle sort. Rappels, reports et historique, sans compte ni publicité.` |
| Mots-clés (100/100) | `médicament,pilulier,santé,comprimé,gélule,complément,ordonnance,dose,prise,stock,magnésium,fer,oméga` |

Description (1746/4000) :

```
Hélium range les prises de votre journée dans un sachet transparent. La prochaine descend dans la poche du bas. Vous la tirez vers vous : le film cède, elle sort du sachet et la journée avance.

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

Hélium est un aide-mémoire. L'app ne donne pas de conseil médical et ne remplace ni votre médecin ni votre pharmacien. Suivez toujours votre ordonnance et la notice.
```

### Textes : anglais (États-Unis)

| Champ | Texte |
| --- | --- |
| Nom (21/30) | `Hélium – Pill Tracker` |
| Sous-titre (29/30) | `Medication & vitamin reminder` |
| Texte promotionnel (142/170) | `Your day fits in a pouch: the next pill waits in the pocket, you pull, it pops out. Reminders, snooze and history, with no account and no ads.` |
| Mots-clés (99/100) | `medicine,meds,supplement,pillbox,organizer,dose,schedule,tablet,capsule,refill,magnesium,iron,omega` |

Description (1549/4000) :

```
Hélium puts the pills of your day in a clear pouch. The next one drops into the pocket at the bottom. Pull it toward you: the film gives way, it pops out and your day moves on.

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

Hélium is a memory aid. It gives no medical advice and does not replace your doctor or pharmacist. Always follow your prescription and the leaflet.
```

<!-- fin des textes -->

## 6. Notes pour la vérification d'Apple

Dans `REVIEW` de `helium/tools/listing.py`, déposées par `tools/release.py`.
