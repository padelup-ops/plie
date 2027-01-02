# Rosace : la fiche App Store

Tout ce qu'il faut saisir sur App Store Connect. Les longueurs sont vérifiées contre les limites d'Apple par
`python3 rosace/tools/listing.py` (les textes viennent de ce fichier ; `--fiche` réécrit les tableaux ci-dessous).

## 1. L'identifiant de l'app

`com.padelup.rosace` est créé par `rosace/tools/setup.py` (flux « Rosace - fiche », ou au premier passage du flux
« Rosace - TestFlight »). Rien à cocher : l'app ne demande ni iCloud, ni groupe d'app (l'achat intégré est permis d'office).

## 2. Créer la fiche (à la main : l'API d'Apple ne le permet pas)

appstoreconnect.apple.com → **Apps** → **+** → **Nouvelle app**

| Champ | Valeur |
| --- | --- |
| Plateformes | iOS |
| Nom | `Rosace – Agenda et tâches` (ou `Rosace` tout court s'il est libre) |
| Langue principale | Français |
| Identifiant de lot | `com.padelup.rosace` |
| SKU | `rosace-001` |
| Accès utilisateur | Accès complet |

Dès que la fiche existe, le flux « Rosace - TestFlight » envoie le build (il se lance à chaque modification de
`rosace/` sur `main`, ou à la main), et le flux « Rosace - fiche » complète les textes et dépose les captures.

## 3. Informations sur l'app

| Champ | Valeur |
| --- | --- |
| Catégorie principale | Productivité |
| Catégorie secondaire | Style de vie |
| Droits sur le contenu | L'app ne contient ni n'affiche de contenu de tiers. |
| Classification par âge | Tout à « Non » : 4+. |
| Chiffrement | Rien à déclarer : `ITSAppUsesNonExemptEncryption` est déjà à « non » dans l'app. |
| Copyright | Le même que tes autres apps. |

## 4. Prix

**Gratuite** au téléchargement (depuis le 1er janvier 2027 ; la 1.0 est sortie à 4,99 €). Le prix est dans `store/release.json`, à `"price"` ;
pour le changer sur la fiche, lancer « Rosace - fiche » avec `price` à 1.

**Pass Rosace, 1,99 €**, achat unique (`com.padelup.rosace.pass`, non consommable), à partir de la 1.1. Il débloque le scan, le calendrier de
l'iPhone, les images jointes et les échéances ; l'agenda, les tâches et les notes sont gratuits, sans limite. `tools/iap.py` le crée (« Rosace -
fiche » avec `achat` à 1) ; il part à la vérification avec la version. Ceux qui ont pris l'app avant le 3 janvier 2027 ont tout (`Pass.swift`).

## 5. Confidentialité

**Confidentialité de l'app → Commencer** : « Non, nous ne collectons pas de données ». L'app n'a ni compte, ni
serveur, ni mesure d'audience ; tout est écrit dans un fichier du téléphone (`PrivacyInfo.xcprivacy` le déclare).

| Champ | Valeur |
| --- | --- |
| Adresse de la politique de confidentialité | `https://rosace-app.netlify.app/fr/privacy.html` (anglais : `/en/privacy.html`, allemand : `/de/privacy.html`, japonais : `/ja/privacy.html`) |
| Adresse d'assistance | `https://rosace-app.netlify.app/fr/` (anglais : `/en/`, allemand : `/de/`, japonais : `/ja/`) |

Les pages sont celles de `rosace/site`, déposées sur Netlify (projet `rosace-app`) et ouvertes à tous. Le compte
Netlify protège par une connexion chaque nouveau projet : cette protection a été levée pour `rosace-app`
seulement. `tools/links.py` vérifie que chaque page répond avant d'écrire son adresse dans la fiche.

Autorisations demandées par l'app, toutes facultatives :

- **Appareil photo** : seulement en touchant « Scanner un document ». Le texte est lu sur l'appareil.
- **Calendrier** : seulement en touchant « Afficher le calendrier de l'iPhone » (accueil) ou dans les réglages. iOS ne
  propose que l'accès complet pour lire les rendez-vous ; l'app ne les modifie pas et n'envoie rien. Si l'on allume « Copier
  mes rendez-vous dans Calendrier », elle écrit dans un calendrier à part, « Rosace », et n'y touche qu'à ses propres copies.
- **Notifications** : les rappels des rendez-vous et des échéances.
- **Position, pendant l'utilisation** : seulement si l'on active « Prévenir à l'arrivée » sur un rendez-vous.
  C'est le système qui déclenche la notification ; l'app ne lit, n'enregistre et n'envoie aucune position.

## 6. Textes

<!-- textes -->
### Textes : français

| Champ | Texte |
| --- | --- |
| Nom (25/30) | `Rosace – Agenda et tâches` |
| Sous-titre (27/30) | `Rendez-vous, notes, billets` |
| Texte promotionnel (163/170) | `L'agenda pensé pour l'iPhone Duo : plein écran même fermé, tout sous le pouce avec la rosace et le pavé virtuel, la liste et le détail côte à côte une fois ouvert.` |
| Mots-clés (96/100) | `calendrier,planning,todo,mémo,famille,itinéraire,trajet,rappel,pliable,duo,scan,échéance,contrat` |

Description (2430/4000) :

```
Rosace réunit au même endroit vos rendez-vous, vos tâches, vos notes, vos temps de trajet et vos billets. Elle est pensée pour l'iPhone Duo, et marche aussi sur les autres iPhone et sur iPad.

FERMÉ : TOUT L'ÉCRAN
Le calendrier occupe l'écran extérieur jusqu'au bord de l'appareil photo. Mois, semaine, liste ou classement par tag : un mois entier tient sous les yeux.

À UNE MAIN
Le bouton rond reste sous le pouce. Un appui ouvre la rosace : deux anneaux pour créer un rendez-vous, une tâche ou une note, et pour changer d'écran. Deux appuis ouvrent le pavé virtuel : un petit pavé tactile en bas de l'écran déplace un pointeur jusqu'en haut, sans changer de prise.

OUVERT : LA LISTE ET LE DÉTAIL
Une fois l'iPhone Duo ouvert, la liste reste à gauche et le détail s'affiche à droite. On choisit un rendez-vous, on le lit, on le corrige, sans aller-retour.

EN UN TOUCHER DEPUIS LA LISTE
L'itinéraire vers le lieu, le site de réservation, le billet ou le plan en image : chaque rendez-vous garde ce qu'il faut à portée de doigt, sans avoir à l'ouvrir.

CE QUE ROSACE SAIT FAIRE
• Rendez-vous avec lieu, heure de départ et d'arrivée du trajet, liste « À emporter », lien et images.
• Rendez-vous provisoires : ils attendent sur l'accueil, un toucher les confirme.
• Tâches à cocher, avec ou sans date, et notes libres.
• Échéances et contrats : abonnement à résilier, papier à renouveler, avec un rappel la veille.
• Saisie rapide : « dentiste demain 15h » devient un rendez-vous.
• Scan : photographiez un billet ou un mot de l'école, Rosace garde l'image et repère la date et l'heure.
• Tags de couleur pour chaque membre de la famille, filtre par tag, et une couleur au choix pour chaque rendez-vous.
• Calendrier de l'iPhone : vos rendez-vous existants s'affichent dans Rosace et suivent leurs changements. Et si vous le voulez, ceux de Rosace se copient dans Calendrier, à part des autres.
• Répétitions, rappels, anniversaires, jours fériés (France, Allemagne, États-Unis, Japon).
• Français, anglais, allemand et japonais.

GRATUITE, AVEC UN PASS SI VOUS VOULEZ PLUS
L'agenda, les tâches et les notes sont gratuits, sans limite. Le Pass Rosace ajoute le scan, le calendrier de l'iPhone, les images jointes et les échéances. Un seul achat, pour toujours : pas d'abonnement.

TOUT RESTE CHEZ VOUS
Pas de compte, pas de serveur, pas de publicité. Rien ne nous est envoyé ; une sauvegarde s'exporte et s'importe en un fichier.
```

### Textes : anglais (États-Unis)

| Champ | Texte |
| --- | --- |
| Nom (25/30) | `Rosace – Planner & To-Dos` |
| Sous-titre (30/30) | `Events, notes, tickets, routes` |
| Texte promotionnel (165/170) | `The planner made for iPhone Duo: full screen even when closed, all under your thumb with the wheel and the virtual trackpad, list and details side by side when open.` |
| Mots-clés (100/100) | `calendar,schedule,todo,tasks,memo,family,itinerary,travel,reminder,foldable,duo,scan,deadline,agenda` |

Description (2184/4000) :

```
Rosace keeps your events, to-dos, notes, travel times and tickets in one place. It is designed for iPhone Duo, and works on other iPhones and on iPad too.

CLOSED: THE WHOLE SCREEN
The calendar fills the cover display right up to the edge of the camera. Month, week, list or by tag: a full month in view.

ONE-HANDED
The round button stays under your thumb. One press opens the wheel: two rings to create an event, a to-do or a note, and to switch screens. Two presses open the virtual trackpad: a small pad at the bottom moves a pointer all the way to the top, without changing your grip.

OPEN: LIST AND DETAILS
Open your iPhone Duo and the list stays on the left while the details appear on the right. Pick an event, read it, fix it, with no back and forth.

ONE TAP FROM THE LIST
The route to the place, the booking site, the ticket or the map as an image: every event keeps what you need one tap away, without opening it.

WHAT ROSACE DOES
• Events with a place, travel departure and arrival times, a "things to bring" list, a link and images.
• Tentative events: they wait on the home screen, one tap confirms them.
• To-dos to tick off, with or without a date, and free notes.
• Deadlines and contracts: a subscription to cancel, a paper to renew, with a reminder the day before.
• Quick input: "dentist tomorrow 3pm" becomes an event.
• Scan: take a picture of a ticket or a note from school, Rosace keeps the image and spots the date and time.
• Colour tags for each family member, a tag filter, and a colour of your choice for each event.
• iPhone calendar: your existing events show up in Rosace and stay up to date. And if you like, Rosace's events are copied to Calendar, apart from the others.
• Repeats, reminders, birthdays, public holidays (Germany, France, United States, Japan).
• English, German, French and Japanese.

FREE, WITH A PASS IF YOU WANT MORE
The calendar, to-dos and notes are free, with no limit. The Rosace Pass adds scanning, the iPhone calendar, attached images and deadlines. One purchase, yours for good: no subscription.

EVERYTHING STAYS YOURS
No account, no server, no ads. Nothing is sent to us; a backup exports and imports as a single file.
```

### Textes : allemand

| Champ | Texte |
| --- | --- |
| Nom (28/30) | `Rosace – Kalender & Aufgaben` |
| Sous-titre (25/30) | `Termine, Notizen, Tickets` |
| Texte promotionnel (159/170) | `Der Kalender für das iPhone Duo: Vollbild auch zugeklappt, alles unter dem Daumen mit Rad und virtuellem Trackpad, aufgeklappt Liste und Details nebeneinander.` |
| Mots-clés (95/100) | `planer,todo,familie,memo,route,erinnerung,faltbar,duo,scan,frist,vertrag,agenda,feiertage,woche` |

Description (2459/4000) :

```
Rosace vereint deine Termine, Aufgaben, Notizen, Wegzeiten und Tickets an einem Ort. Die App wurde für das iPhone Duo entworfen und läuft auch auf anderen iPhones und auf dem iPad.

ZUGEKLAPPT: DER GANZE BILDSCHIRM
Der Kalender füllt das Außendisplay bis an den Rand der Kamera. Monat, Woche, Liste oder nach Label: ein ganzer Monat auf einen Blick.

MIT EINER HAND
Der runde Button bleibt unter dem Daumen. Ein Tipp öffnet das Rad: zwei Ringe, um einen Termin, eine Aufgabe oder eine Notiz anzulegen und den Bildschirm zu wechseln. Ein zweiter Tipp öffnet das virtuelle Trackpad: Ein kleines Feld unten bewegt einen Zeiger bis ganz nach oben, ohne umzugreifen.

AUFGEKLAPPT: LISTE UND DETAILS
Klappst du das iPhone Duo auf, bleibt die Liste links und die Details erscheinen rechts. Termin auswählen, lesen, ändern, ohne Hin und Her.

EIN TIPP AUS DER LISTE
Die Route zum Ort, die Buchungsseite, das Ticket oder der Plan als Bild: Jeder Termin hält bereit, was du brauchst, ohne dass du ihn öffnen musst.

WAS ROSACE KANN
• Termine mit Ort, Abfahrts- und Ankunftszeit, Liste zum Mitnehmen, Link und Bildern.
• Vorläufige Termine: Sie warten auf der Startseite, ein Tipp bestätigt sie.
• Aufgaben zum Abhaken, mit oder ohne Datum, und freie Notizen.
• Fristen und Verträge: ein Abo kündigen, einen Ausweis verlängern, mit Erinnerung am Vortag.
• Schnelleingabe: Aus „Zahnarzt morgen 15 Uhr“ wird ein Termin.
• Scan: Fotografiere ein Ticket oder einen Zettel aus der Schule. Rosace behält das Bild und erkennt Datum und Uhrzeit.
• Farbige Labels für jedes Familienmitglied, mit Filter, und eine Wunschfarbe für jeden Termin.
• iPhone-Kalender: Deine vorhandenen Termine erscheinen in Rosace und bleiben aktuell. Auf Wunsch kopiert Rosace die eigenen Termine in den Kalender, getrennt von den anderen.
• Mehrere ganztägige Termine an einem Tag: in einer Zeile gruppiert, alle einzeln oder versteckt.
• Wiederholungen, Erinnerungen, Geburtstage, Feiertage (bundesweite in Deutschland, dazu Frankreich, USA, Japan).
• Deutsch, Englisch, Französisch und Japanisch.

GRATIS, MIT EINEM PASS FÜR ALLE, DIE MEHR WOLLEN
Kalender, Aufgaben und Notizen sind gratis, ohne Limit. Der Rosace Pass ergänzt das Scannen, den iPhone-Kalender, angehängte Bilder und Fristen. Ein einziger Kauf, für immer: kein Abo.

ALLES BLEIBT BEI DIR
Kein Account, kein Server, keine Werbung. Es wird nichts an uns gesendet; ein Backup lässt sich als einzelne Datei exportieren und importieren.
```

### Textes : japonais

| Champ | Texte |
| --- | --- |
| Nom (19/30) | `Rosace – 予定・ToDo・メモ` |
| Sous-titre (16/30) | `閉じたまま片手で使えるカレンダー` |
| Texte promotionnel (62/170) | `iPhone Duoのためのカレンダー。閉じたままでも全画面、ホイールと仮想パッドで片手操作、開けば一覧と詳細を並べて表示。` |
| Mots-clés (64/100) | `スケジュール,タスク,手帳,家族,チケット,経路,リマインダー,折りたたみ,期限,契約,スキャン,日程,行事,通知,買い物,学校` |

Description (1007/4000) :

```
Rosaceは、予定・ToDo・メモ・移動時間・チケットをひとつにまとめるアプリです。iPhone Duoのために設計し、ほかのiPhoneやiPadでも使えます。

閉じたままでも、全画面
カレンダーが外側のディスプレイいっぱいに、カメラのふちまで広がります。月・週・リスト・タグ別。ひと月がひと目で見渡せます。

片手で使える
丸いボタンはいつも親指の下に。1回押すとホイールが開き、2つのリングから予定・ToDo・メモの作成や画面の切り替えができます。2回押すと仮想パッド。画面下の小さなパッドでポインタを動かせば、持ち替えずに画面の上まで届きます。

開いたら、一覧と詳細を並べて
iPhone Duoを開くと、左に一覧、右に詳細。予定を選んで、読んで、直す。行き来はいりません。

一覧からワンタップ
目的地までの経路、予約ページ、チケットや案内図の画像。予定を開かなくても、必要なものにすぐ届きます。

Rosaceでできること
• 予定に、場所・移動の出発と到着の時刻・持ち物リスト・リンク・画像を登録。
• 仮の予定はホームで確定待ち。ワンタップで確定。
• チェックできるToDo（日付あり・なし）と自由なメモ。
• 期限・契約：解約したいサブスクや更新が必要な書類を、前日にお知らせ。
• クイック入力：「明日15時 歯医者」がそのまま予定に。
• スキャン：チケットや学校のおたよりを撮ると、画像を保存し日時を読み取ります。
• 家族それぞれの色つきタグと絞り込み。予定ごとに好きな色も選べます。
• iPhoneのカレンダー：登録済みの予定をRosaceに表示し、変更にも追従。Rosaceの予定を「カレンダー」アプリの専用カレンダーにコピーすることもできます。
• 繰り返し、通知、誕生日、祝日（日本・ドイツ・フランス・アメリカ）。
• 日本語・英語・ドイツ語・フランス語。

無料で使えて、必要ならパスを
予定・ToDo・メモは無料で、制限なく使えます。Rosace パスを購入すると、スキャン・iPhoneのカレンダー・画像の添付・期限の管理が使えるようになります。一度の購入でずっと使え、サブスクリプションではありません。

データはあなたの手元に
アカウントもサーバーも広告もありません。当方に送信されるものは何もなく、バックアップはファイルひとつで書き出し・読み込みができます。
```

<!-- fin des textes -->

## 7. Notes pour la vérification d'Apple

Dans **Informations utiles à la vérification** (en anglais ; coordonnées : les tiennes, comme pour tes autres apps ;
« Connexion requise » : non) :

```
Rosace needs no account and has no server: everything is stored on the device.

In-app purchase: the app is free (calendar, to-dos, notes). One non-consumable, "Rosace Pass" (com.padelup.rosace.pass), unlocks scanning, showing the iPhone calendar and copying events to it, attaching images and creating deadlines. To see it: Settings (gear), first line "See what it unlocks". It is also offered when tapping "Scan a document", the + of Deadlines, or "Show my iPhone calendar". "Restore purchase" is in the same window. People who bought version 1.0, when the app was paid, get everything without buying again.

To see the app with content: on first launch tap "Try with samples" on the home screen (or Settings > Load samples). This loads a fictional family week; nothing is downloaded.

The round button at the bottom: one press opens the wheel (create an event, a to-do or a note, switch screens). A second press opens the virtual trackpad: a small pad that moves a pointer so the top of the screen can be reached with one hand. The pointer only triggers the app's own buttons. Settings > Left-handed mode moves the button, the wheel and the navigation to the left.

On iPhone Duo: closed, the calendar uses the whole cover display around the camera; open, the list is on the left and the details on the right.

Permissions, all optional:
- Camera: only when the user taps "Scan a document" (VisionKit document camera). Text is recognised on device.
- Calendar (full access): only if the user asks for it, with one of two separate switches in Settings > iPhone calendar. "Show my events" (also offered on the home screen) reads the user's events and shows them in the app, without changing them. "Copy my events to Calendar" (off by default) writes the events created in Rosace to a separate calendar named "Rosace", which the app creates; full access is needed to update and remove these copies. The app never edits or deletes events it did not create. Turning the switch off removes the copies. Nothing is sent to us.
- Notifications: reminders for events and deadlines.
- Location (when in use): only if the user turns on "Notify on arrival" for an event with a place. The app uses a location-based local notification; it does not read, store or send the user's position.
"Route" opens Apple Maps with the event's place; "Link" opens the web address the user typed.

No ads, no analytics, no data collected.
```

## 8. Captures d'écran

Les affiches sont faites par `rosace/store/make.mjs` à partir de vraies captures de l'app sur le simulateur, avec
les seules données d'exemple (une famille inventée). `rosace/tools/captures.py` les envoie dans la fiche, par
langue, une fois qu'elle existe.

**iPhone 6,7 pouces** (1290 × 2796), dans `rosace/store/fr`, `en` et `ja` :

1. `01-accueil` : la journée d'un coup d'œil.
2. `02-rosace` : tout part du bouton rond.
3. `03-mois` : le mois entier, une couleur par tag.
4. `04-liste` : itinéraire, lien, billet en un geste.
5. `05-detail` : tout le rendez-vous sur une page.

**iPhone Duo** (2007 × 2853), dans `rosace/store/fr/duo`, `en/duo` et `ja/duo` :

1. `01-ferme` : plein écran, même fermé, jusqu'au bord de l'appareil photo.
2. `02-pouce` : d'un seul pouce, avec la rosace et le pavé virtuel.
3. `03-ouvert` : ouvert, la liste et le détail côte à côte.
4. `04-liste` : depuis la liste, l'itinéraire, le lien et le billet en un geste.

Apple affiche le badge « Optimisé pour iPhone Duo » aux apps qui envoient des captures Duo.

## 9. TestFlight

Le flux « Rosace - TestFlight » crée le groupe « Rosace interne » (tous les builds y arrivent). Ce que lisent les
testeurs sous « À tester » est dans `BETA_NOTES` de `rosace/tools/listing.py`.
