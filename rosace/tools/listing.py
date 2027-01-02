"""La fiche App Store de Rosace, en français, en anglais, en allemand et en japonais.

Ces textes sont ceux de `store/fiche.md`. Les outils de mise en vente complètent les champs restés vides, et
remplacent une ancienne version de ces mêmes textes (voir OURS). Ce qui a été saisi à la main n'est jamais remplacé.

Lancé seul, vérifie les longueurs imposées par l'App Store et écrit les textes dans store/fiche.md :

    python3 rosace/tools/listing.py            (vérifie)
    python3 rosace/tools/listing.py --fiche    (vérifie, puis réécrit les tableaux de store/fiche.md)
"""
import hashlib
import pathlib
import re
import sys

BUNDLE = "com.padelup.rosace"
SKU = "rosace-001"

# Productivité, puis Style de vie.
CATEGORIES = ["PRODUCTIVITY", "LIFESTYLE"]

LOCALES = {
    "fr-FR": {
        "name": "Rosace – Agenda et tâches",
        "subtitle": "Rendez-vous, notes, billets",
        "promo": "L'agenda pensé pour l'iPhone Duo : plein écran même fermé, tout sous le pouce avec la rosace et le "
                 "pavé virtuel, la liste et le détail côte à côte une fois ouvert.",
        "keywords": "calendrier,planning,todo,mémo,famille,itinéraire,trajet,rappel,pliable,duo,scan,échéance,contrat",
        "description": """Rosace réunit au même endroit vos rendez-vous, vos tâches, vos notes, vos temps de trajet et vos billets. Elle est pensée pour l'iPhone Duo, et marche aussi sur les autres iPhone et sur iPad.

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
Pas de compte, pas de serveur, pas de publicité. Rien ne nous est envoyé ; une sauvegarde s'exporte et s'importe en un fichier.""",
    },
    "en-US": {
        "name": "Rosace – Planner & To-Dos",
        "subtitle": "Events, notes, tickets, routes",
        "promo": "The planner made for iPhone Duo: full screen even when closed, all under your thumb with the wheel "
                 "and the virtual trackpad, list and details side by side when open.",
        "keywords": "calendar,schedule,todo,tasks,memo,family,itinerary,travel,reminder,foldable,duo,scan,deadline,agenda",
        "description": """Rosace keeps your events, to-dos, notes, travel times and tickets in one place. It is designed for iPhone Duo, and works on other iPhones and on iPad too.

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
No account, no server, no ads. Nothing is sent to us; a backup exports and imports as a single file.""",
    },
    "de-DE": {
        "name": "Rosace – Kalender & Aufgaben",
        "subtitle": "Termine, Notizen, Tickets",
        "promo": "Der Kalender für das iPhone Duo: Vollbild auch zugeklappt, alles unter dem Daumen mit Rad und "
                 "virtuellem Trackpad, aufgeklappt Liste und Details nebeneinander.",
        "keywords": "planer,todo,familie,memo,route,erinnerung,faltbar,duo,scan,frist,vertrag,agenda,feiertage,woche",
        "description": """Rosace vereint deine Termine, Aufgaben, Notizen, Wegzeiten und Tickets an einem Ort. Die App wurde für das iPhone Duo entworfen und läuft auch auf anderen iPhones und auf dem iPad.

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
Kein Account, kein Server, keine Werbung. Es wird nichts an uns gesendet; ein Backup lässt sich als einzelne Datei exportieren und importieren.""",
    },
    "ja": {
        "name": "Rosace – 予定・ToDo・メモ",
        "subtitle": "閉じたまま片手で使えるカレンダー",
        "promo": "iPhone Duoのためのカレンダー。閉じたままでも全画面、ホイールと仮想パッドで片手操作、開けば一覧と詳細を並べて表示。",
        "keywords": "スケジュール,タスク,手帳,家族,チケット,経路,リマインダー,折りたたみ,期限,契約,スキャン,日程,行事,通知,買い物,学校",
        "description": """Rosaceは、予定・ToDo・メモ・移動時間・チケットをひとつにまとめるアプリです。iPhone Duoのために設計し、ほかのiPhoneやiPadでも使えます。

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
アカウントもサーバーも広告もありません。当方に送信されるものは何もなく、バックアップはファイルひとつで書き出し・読み込みができます。""",
    },
}

# « Nouveautés de cette version », affiché sur l'App Store. À réécrire à chaque version.
NEWS = {
    "fr-FR": "• Une couleur au choix pour chaque rendez-vous, tâche ou note, sans passer par un tag.\n"
             "• Réglages › Calendrier › « Ouvrir Rosace sur » : l'accueil, le mois, la semaine ou la liste.\n"
             "• Vos rendez-vous peuvent se copier dans l'app Calendrier, dans un calendrier à part nommé « Rosace » (avec le Pass).\n"
             "• Rosace parle allemand : toute l'appli, la saisie rapide (« Zahnarzt morgen 15 Uhr ») et les jours fériés d'Allemagne.\n"
             "• Plusieurs rendez-vous « toute la journée » le même jour tiennent sur une seule ligne : on la touche pour les voir. "
             "Réglages › Calendrier permet aussi de les montrer tous ou de les masquer.\n"
             "• Cocher une tâche pendant que son détail est ouvert n'est plus annulé par « Enregistrer ».",
    "en-US": "• Pick a colour for any event, to-do or note, without using a tag.\n"
             "• Settings > Calendar > \"Open Rosace on\": home, month, week or list.\n"
             "• Your events can now be copied to the Calendar app, in a separate calendar named \"Rosace\" (with the Pass).\n"
             "• Rosace now speaks German: the whole app, quick input (\"Zahnarzt morgen 15 Uhr\") and German public holidays.\n"
             "• Several all-day events on the same day now share a single line: tap it to see them. "
             "Settings > Calendar also lets you show them all or hide them.\n"
             "• Checking off a to-do while its details are open is no longer undone by Save.",
    "de-DE": "• Eine Wunschfarbe für jeden Termin, jede Aufgabe und jede Notiz, ganz ohne Label.\n"
             "• Einstellungen › Kalender › „Rosace öffnen mit“: Start, Monat, Woche oder Liste.\n"
             "• Deine Termine lassen sich in die Kalender-App kopieren, in einen eigenen Kalender namens „Rosace“ (mit dem Pass).\n"
             "• Rosace gibt es jetzt auf Deutsch: die ganze App, die Schnelleingabe („Zahnarzt morgen 15 Uhr“) und die deutschen Feiertage.\n"
             "• Mehrere ganztägige Termine am selben Tag stehen jetzt in einer einzigen Zeile: antippen, um sie zu sehen. "
             "Unter Einstellungen › Kalender kannst du auch alle anzeigen oder sie verstecken.\n"
             "• Eine Aufgabe, die du bei geöffneten Details abhakst, bleibt nach „Sichern“ erledigt.",
    "ja": "• 予定・ToDo・メモごとに、タグを使わず好きな色を選べるようになりました。\n"
          "• 設定 › カレンダー の「起動時に開く画面」で、ホーム・月・週・リストから選べます。\n"
          "• 予定を「カレンダー」アプリの専用カレンダー「Rosace」にコピーできるようになりました（パスが必要です）。\n"
          "• ドイツ語に対応しました。アプリ全体、クイック入力、ドイツの祝日が使えます。\n"
          "• 同じ日に終日の予定が複数あるときは、1行にまとめて表示します。タップすると中身が見えます。"
          "設定 › カレンダー で、すべて表示・非表示も選べます。\n"
          "• 詳細を開いたままToDoを完了にしても、「保存」で元に戻らなくなりました。",
}

# Les nouveautés de la 1.2. Si Apple ne l'a jamais mise en vente, elles suivent celles d'au-dessus (voir `news`).
NEWS_BEFORE = {
    "fr-FR": "• Appui long sur un rendez-vous, une tâche ou une note : modifier, cocher, reporter, dupliquer, masquer ou supprimer.\n"
             "• iPhone Duo ouvert et iPad : glissez la poignée entre la liste et le détail pour choisir leur largeur.\n"
             "• iPhone Duo ouvert et tenu à la verticale : la barre de navigation reste affichée, à côté de la page. Une idée venue de vous, merci !\n"
             "• iPad : glisser depuis le bouton + ne rétrécit plus la fenêtre.\n"
             "• Réglages › Revoir la présentation fonctionne aussi sur iPhone et iPad.",
    "en-US": "• Long-press an event, a to-do or a note to edit, check off, postpone, duplicate, hide or delete it.\n"
             "• Open iPhone Duo and iPad: drag the handle between the list and the details to choose their width.\n"
             "• iPhone Duo, open and held upright: the toolbar now stays visible, next to the page. Your idea, thank you!\n"
             "• iPad: sliding from the + button no longer resizes the window.\n"
             "• Settings > Watch the introduction again now works on iPhone and iPad too.",
    "de-DE": "• Termin, Aufgabe oder Notiz lange drücken: bearbeiten, abhaken, verschieben, duplizieren, ausblenden oder löschen.\n"
             "• iPhone Duo aufgeklappt und iPad: Zieh am Griff zwischen Liste und Details, um ihre Breite zu wählen.\n"
             "• iPhone Duo aufgeklappt und hochkant: Die Navigationsleiste bleibt jetzt neben der Seite sichtbar.\n"
             "• iPad: Streichen vom Plus-Button aus verkleinert das Fenster nicht mehr.\n"
             "• Einstellungen › Einführung noch einmal ansehen funktioniert jetzt auch auf iPhone und iPad.",
    "ja": "• 予定・ToDo・メモを長押しすると、編集・完了・延期・複製・非表示・削除ができます。\n"
          "• 開いたiPhone DuoとiPad：一覧と詳細の間のつまみをドラッグして、幅を自由に変えられます。\n"
          "• iPhone Duoを開いて縦に持ったときも、ナビゲーションバーがページの横に表示されるようになりました。ご意見ありがとうございました。\n"
          "• iPad：＋ボタンからのスライドで、ウインドウが小さくなることがなくなりました。\n"
          "• 設定 › はじめの紹介をもう一度見る が、iPhoneとiPadでも動くようになりました。",
}
# La dernière ligne, et les remerciements de la 1.2 qu'elle remplace.
THANKS = {"fr-FR": "Plusieurs de ces idées viennent de vous : merci !", "en-US": "Several of these ideas came from you: thank you!",
          "de-DE": "Mehrere dieser Ideen kamen von euch: danke!", "ja": "ご意見をくださった皆さん、ありがとうございました。"}
OLD_THANKS = (" Une idée venue de vous, merci !", " Your idea, thank you!", "ご意見ありがとうございました。")
BEFORE = "1.2"                                         # la version dont parle NEWS_BEFORE


def news(code, sold):
    """Le texte des nouveautés d'une langue. `sold` : le numéro de la version en vente."""
    older = "" if sold == BEFORE else NEWS_BEFORE[code] + "\n"
    for thanks in OLD_THANKS:
        older = older.replace(thanks, "")
    return NEWS[code] + "\n" + older + THANKS[code]


def our_news(text, code):
    """L'un de nos textes de nouveautés, même d'une version précédente : on peut le remplacer."""
    return mark(text) in OURS or text.strip().replace("\r\n", "\n") in (NEWS_BEFORE[code], news(code, None), news(code, BEFORE))


# Ce que les testeurs TestFlight lisent sous « À tester ».
BETA_NOTES = {
    "fr-FR": "Nouveau : une couleur par rendez-vous, la page d'ouverture au choix (Réglages › Calendrier), la copie de vos rendez-vous "
             "dans l'app Calendrier (Réglages › Calendrier de l'iPhone), Rosace en allemand, et les rendez-vous « toute la journée » réunis sur une ligne (Réglages › Calendrier). "
             "Le Pass Rosace (Réglages, tout en haut) débloque le scan, le calendrier de l'iPhone, les images et les échéances ; "
             "sur TestFlight, l'achat n'est pas débité.\n\n"
             "À essayer : le bouton rond (un appui : la rosace ; deux appuis : le pavé virtuel) ; sur iPhone Duo, "
             "le calendrier fermé puis ouvert (liste et détail) ; depuis la liste, « Itinéraire », « Lien » et "
             "l'image du billet ; la saisie rapide (« dentiste demain 15h ») ; le scan d'un document ; "
             "Réglages › Calendrier de l'iPhone ; Réglages › Mode gaucher. "
             "Réglages › Charger les exemples remplit l'appli d'une semaine de famille.",
    "en-US": "New: a colour for each event, choose the screen Rosace opens on (Settings > Calendar), copy your events to the Calendar app "
             "(Settings > iPhone calendar), Rosace in German, and all-day events grouped on one line (Settings > Calendar). The Rosace Pass (top of Settings) "
             "unlocks scanning, the iPhone calendar, images and deadlines; on TestFlight the purchase is not charged.\n\n"
             "Please try: the round button (one press: the wheel; two presses: the virtual trackpad); on iPhone Duo, "
             "the calendar closed then open (list and details); from the list, Route, Link and the ticket image; "
             "quick input (\"dentist tomorrow 3pm\"); scanning a document; Settings > iPhone calendar; Settings > Left-handed mode. Settings > Load samples fills the app "
             "with a family week.",
    "de-DE": "Neu: eine Farbe pro Termin, Startseite wählbar (Einstellungen › Kalender), Termine in die Kalender-App kopieren "
             "(Einstellungen › iPhone-Kalender), Rosace auf Deutsch, und ganztägige Termine in einer Zeile gruppiert (Einstellungen › Kalender). "
             "Der Rosace Pass (ganz oben in den Einstellungen) schaltet Scan, iPhone-Kalender, Bilder und Fristen frei; "
             "in TestFlight wird der Kauf nicht berechnet.\n\n"
             "Bitte ausprobieren: den runden Button (ein Tipp: das Rad; zwei Tipps: das virtuelle Trackpad); auf dem iPhone Duo "
             "den Kalender zugeklappt und aufgeklappt (Liste und Details); aus der Liste Route, Link und Ticketbild; "
             "die Schnelleingabe („Zahnarzt morgen 15 Uhr“); einen Scan; Einstellungen › iPhone-Kalender; Einstellungen › "
             "Linkshändermodus. Einstellungen › Beispiele laden füllt die App mit einer Familienwoche.",
    "ja": "新機能：予定ごとの色、起動時に開く画面の選択（設定 › カレンダー）、「カレンダー」アプリへの予定のコピー（設定 › iPhoneのカレンダー）。ドイツ語に対応し、終日の予定を1行にまとめて表示します（設定 › カレンダー）。"
          "Rosace パス（設定のいちばん上）でスキャン・iPhoneのカレンダー・画像・期限が使えます。"
          "TestFlightでは購入しても請求されません。\n\n"
          "お試しください：丸いボタン（1回押すとホイール、2回押すと仮想パッド）、iPhone Duoを閉じた状態と開いた状態の"
          "カレンダー（一覧と詳細）、一覧からの「経路確認」「リンク」とチケット画像、クイック入力（「明日15時 歯医者」）、"
          "書類のスキャン、設定 › iPhoneのカレンダー、設定 › 左手モード。設定 › サンプルを読み込む で、家族の一週間が入ります。",
}

# Notes pour l'équipe de vérification d'Apple (celles de store/fiche.md).
REVIEW = """Rosace needs no account and has no server: everything is stored on the device.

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

No ads, no analytics, no data collected."""

# Les versions précédentes de nos descriptions et de nos notes (empreintes). Un champ de la fiche qui contient encore
# l'une d'elles est mis à jour ; un texte inconnu a été écrit à la main, il est gardé.
# Avant de changer un de ces textes, ajouter ici l'empreinte de l'ancien : `python3 rosace/tools/listing.py --empreintes`.
OURS = {
    "7380cb4147ad2b94", "a6ef60b8b49c9d71", "3c9d519fdd288da0", "e84d36e77eb97630",  # sans le calendrier de l'iPhone
    "092ecfd98c27e43b", "d3a00c681e50f9b4", "033f789c96322205", "23f241428ac6973a",  # 1.0, payante, sans le Pass
    "3e1820d7fef632c7", "2771ba635cd57c58", "c51d79304ce4d54c",  # 1.2, sans l'allemand
    "671867b1604bba9a",  # notes de la 1.1, sans le mode gaucher
    "0cb59cc094398078", "ae2d2ae198321a28", "45780f196fa2e5c3", "2fa0ca1c680db76e", "eb5322f1ec4f3550",  # avant la copie vers Calendrier
    # Nouveautés de la 1.3 avant la couleur, la page d'ouverture et la copie
    "b5d402fabdcfbb91", "50217f32c0b5c95b", "df16f33c63cb75f1", "775f19e763f530fa",
    "889544fcd3dcdb3d", "b588268c63fe12b4", "2e697555bbc93cdd", "b0137a99d3b882d2",
}


def mark(text):
    return hashlib.sha256(text.strip().replace("\r\n", "\n").encode()).hexdigest()[:16]


def outdated(current, wanted):
    """Ce champ contient une ancienne version de notre propre texte."""
    return mark(current or "") in OURS and mark(current) != mark(wanted)


# Le début du paragraphe qui dit ce que le Pass ajoute. Une description écrite à la main le reçoit à la fin, et reste intacte :
# Apple demande que la fiche annonce ce qui s'achète dans l'app.
PASS_TITLE = {"fr-FR": "GRATUITE, AVEC UN PASS", "en-US": "FREE, WITH A PASS", "de-DE": "GRATIS, MIT EINEM PASS", "ja": "無料で使えて、必要ならパスを"}


def with_pass(current, code):
    """La description `current`, suivie du paragraphe du Pass s'il n'y est pas ; None s'il n'y a rien à ajouter."""
    title = PASS_TITLE[code]
    if title in current:
        return None
    paragraph = next(part for part in LOCALES[code]["description"].split("\n\n") if part.startswith(title))
    return current.strip() + "\n\n" + paragraph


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
    for code in LOCALES:
        assert len(news(code, None)) <= 4000, (code, "nouveautés")
    assert len(REVIEW) <= 4000, len(REVIEW)


def tables():
    """Les tableaux et descriptions de la fiche, pour store/fiche.md."""
    names = {"fr-FR": "français", "en-US": "anglais (États-Unis)", "de-DE": "allemand", "ja": "japonais"}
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
