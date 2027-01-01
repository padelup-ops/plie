# Tacot : la fiche App Store

Tout ce qui est saisi, ou reste à saisir, sur App Store Connect. `python3 tacot/store/verifier.py` contrôle les longueurs.

La fiche existe (numéro Apple **6854938804**, version 1.0 « À finaliser avant soumission »). Rien n'a été envoyé en vérification.
Elle a été créée avant la version internationale : les textes ci-dessous remplacent ceux qui y sont.

## 1. Les réglages

| Champ | Valeur |
| --- | --- |
| Plateformes | iOS |
| Langue principale | Français |
| Identifiant de lot | `com.padelup.tacot` |
| SKU | `tacot-001` |
| Catégorie principale | Utilitaires |
| Catégorie secondaire | Shopping |
| Disponibilité | France, Belgique, Suisse, Luxembourg, Royaume-Uni, Allemagne (posés par `tools/release.py`). Autriche et Irlande attendent que leurs règles soient dans l'appli. Les règles affichées sont celles de la France, du Royaume-Uni, de l'Allemagne et de la Belgique. Monaco n'est pas proposé par Apple. |
| Classification par âge | 4+, tout à « Non » |
| Droits sur le contenu | L'app affiche des données publiques, citées dans Réglages > Sources et licences |
| Chiffrement | Rien à déclarer, c'est déjà dans l'app |
| Confidentialité | « Données non collectées ». L'app n'a pas de serveur. Pour un garage français, le nom ou le numéro tapé part vers l'annuaire de l'État pour répondre à la demande, sans être conservé par l'éditeur. La réponse ne se publie qu'avec l'adresse de la page de confidentialité. |
| Statut DSA | Professionnel |
| Publication | À la main, après l'accord d'Apple |

Adresses en ligne, à saisir sur la fiche :

| Langue | Assistance | Confidentialité |
| --- | --- | --- |
| Français | `https://tacot-app.netlify.app/` | `https://tacot-app.netlify.app/confidentialite` |
| English | `https://tacot-app.netlify.app/en/` | `https://tacot-app.netlify.app/en/confidentialite` |
| Deutsch | `https://tacot-app.netlify.app/de/` | `https://tacot-app.netlify.app/de/confidentialite` |
| Nederlands | `https://tacot-app.netlify.app/nl/` | `https://tacot-app.netlify.app/nl/confidentialite` |

Reste à faire : captures, droits d'auteur, contact de vérification, build, achat intégré, contrats, impôts, banque, statut DSA.

## 2. Français

| Champ | Texte |
| --- | --- |
| Nom | `Tacot : annonce auto fiable ?` |
| Sous-titre | `Vérifiez avant de payer` |
| Texte promotionnel | Une annonce de voiture vous tente ? Faites une capture d'écran : Tacot vous dit ce qui cloche et quoi demander au vendeur, avant de verser un euro. |
| Mots-clés | `voiture,occasion,arnaque,vendeur,fiabilité,panne,comparer,kilométrage,acompte,garage,RIB,véhicule` |

Description :

```
Une annonce de voiture vous tente ? Faites une capture d'écran, où que soit l'annonce. Tacot la lit sous vos yeux et vous dit ce qui cloche.

CE QUI SE CONTREDIT
Deux carburants, deux kilométrages, deux garanties : Tacot montre les phrases qui ne vont pas ensemble.

AVANT DE VERSER UN EURO
Acompte demandé avant la visite, prix trop bas, garage sans numéro d'entreprise : chaque alerte dit pourquoi, et quoi faire.

LE MESSAGE AU VENDEUR
Il est prêt : contrôle technique, factures, carte grise, démarrage à froid en vidéo. Il ne reste qu'à l'envoyer.

FRANCE, BELGIQUE, ALLEMAGNE, ROYAUME-UNI
Tacot lit les annonces de ces pays et rappelle leurs règles. Vous lisez en français, et le message part dans la langue du vendeur.

AVANT LE VIREMENT, GRATUIT
Ajoutez le RIB ou les messages du vendeur. Tacot contrôle l'IBAN, compare le nom, et voit si le compte a changé en cours de route.

LE PRIX DANS LE TEMPS
Reprenez une capture plus tard : Tacot note la baisse, la hausse, ou un kilométrage qui a changé.

LA FIABILITÉ, AVEC SES SOURCES
Les points faibles de plus de 140 modèles, tirés de plus de 22 millions de contrôles techniques britanniques, et les pannes connues de moteurs et de boîtes. Quand Tacot ne sait pas, il le dit.

LES DOCUMENTS
Photo ou PDF du contrôle technique, du rapport HistoVec, du Car-Pass ou d'une facture : Tacot compare les kilométrages, les dates et la plaque à l'annonce.

UN DOSSIER À PARTAGER
Un PDF clair pour un proche ou un garagiste, sans le nom du vendeur ni la plaque.

LA VISITE
Une liste de contrôle adaptée au modèle, à cocher devant la voiture.

LAQUELLE CHOISIR ?
Vos voitures côte à côte. Tacot a le droit de répondre « aucune ».

PENSÉ POUR L'IPHONE DUO
Fermé, une page à la fois. Ouvert, la liste d'un côté et la voiture de l'autre, ou vos voitures côte à côte.

GRATUIT, ET UN SEUL ACHAT SI VOUS VOULEZ TOUT
Vérifier vos annonces est gratuit et sans limite, avec le contrôle du RIB, le suivi du prix, le message au vendeur, la vérification du garage, le dossier PDF et une voiture analysée en entier. Le Pass, un achat unique sans abonnement, ouvre l'analyse complète de toutes vos voitures et la comparaison.

Pas de compte, pas de publicité. Vos captures sont lues sur votre iPhone. Elles ne nous sont jamais envoyées.

Tacot est une aide à la décision. Il ne remplace ni la visite, ni un contrôle par un professionnel, et ne juge pas l'honnêteté d'un vendeur. Tacot n'est lié à aucun constructeur, à aucun site d'annonces ni à aucune administration.
```

## 3. English (UK)

| Champ | Texte |
| --- | --- |
| Nom | `Tacot: used car ad checker` |
| Sous-titre | `Check before you pay` |
| Texte promotionnel | Tempted by a used car ad? Take a screenshot: Tacot shows what does not add up and what to ask the seller, before you pay a penny. |
| Mots-clés | `vehicle,scam,seller,dealer,reliability,fault,compare,mileage,deposit,MOT,buy,inspection,history` |

Description :

```
Tempted by a used car ad? Take a screenshot, wherever the ad is. Tacot reads it in front of you and shows what does not add up.

WHAT CONTRADICTS ITSELF
Two fuels, two mileages, two warranties: Tacot shows the lines that do not fit together.

BEFORE YOU PAY A PENNY
A deposit asked before the viewing, a price that is too low, a dealer with no company details: every alert says why, and what to do.

THE MESSAGE TO THE SELLER
It is ready: number plate for the MOT history, invoices, V5C date, cold start on video. All you have to do is send it.

UK, FRANCE, GERMANY, BELGIUM
Tacot reads ads from these countries and reminds you of their rules. You read in English, and the message goes out in the seller's language.

BEFORE THE BANK TRANSFER, FREE
Add the seller's bank details or messages. Tacot compares the name and sees if the account changed along the way.

THE PRICE OVER TIME
Take another screenshot later: Tacot notes a lower price, a higher price, or a mileage that changed.

RELIABILITY, WITH ITS SOURCES
The weak points of more than 140 models, from more than 22 million MOT tests, and known engine and gearbox faults. When Tacot does not know, it says so.

DOCUMENTS
Photo or PDF of an MOT certificate or an invoice: Tacot compares the mileages, the dates and the plate with the ad.

A FILE TO SHARE
A clear PDF for a friend or a mechanic, without the seller's name or the plate.

THE VIEWING
A checklist suited to the model, to tick in front of the car.

WHICH ONE TO CHOOSE?
Your cars side by side. Tacot is allowed to answer "none".

MADE FOR IPHONE DUO
Closed, one page at a time. Open, the list on one side and the car on the other, or your cars side by side.

FREE, WITH ONE SINGLE PURCHASE IF YOU WANT EVERYTHING
Checking ads is free and unlimited, with the bank details check, price tracking, the message to the seller, the dealer check, the PDF file and one car analysed in full. The Pass, a one-time purchase with no subscription, opens the full analysis of all your cars and the comparison.

No account, no advertising. Your screenshots are read on your iPhone. They are never sent to us.

Tacot helps you decide. It does not replace a viewing or a check by a professional, and does not judge a seller's honesty. Tacot does not check for outstanding finance or theft. It is not linked to any car maker, any ad website or any government body.
```

## 4. Deutsch

| Champ | Texte |
| --- | --- |
| Nom | `Tacot: Autoangebot prüfen` |
| Sous-titre | `Prüfen, bevor Sie zahlen` |
| Texte promotionnel | Eine Autoanzeige reizt Sie? Machen Sie einen Screenshot: Tacot zeigt, was nicht stimmig ist und was Sie den Verkäufer fragen sollten, bevor Sie etwas zahlen. |
| Mots-clés | `gebrauchtwagen,auto,anzeige,betrug,verkäufer,händler,kilometerstand,anzahlung,mängel,vergleich,kauf` |

Description :

```
Eine Autoanzeige reizt Sie? Machen Sie einen Screenshot, egal wo die Anzeige steht. Tacot liest sie vor Ihren Augen und zeigt, was nicht stimmig ist.

WAS SICH WIDERSPRICHT
Zwei Kraftstoffe, zwei Kilometerstände, zwei Garantien: Tacot zeigt die Zeilen, die nicht zusammenpassen.

BEVOR SIE ETWAS ZAHLEN
Anzahlung vor der Besichtigung, auffällig niedriger Preis, Händler ohne Firmenangaben: Jeder Hinweis sagt, warum, und was Sie tun können.

DIE NACHRICHT AN DEN VERKÄUFER
Sie ist fertig: Prüfbericht, Rechnungen, Fahrzeugpapiere, Kaltstart als Video. Sie müssen sie nur noch senden.

DEUTSCHLAND, FRANKREICH, BELGIEN, GROSSBRITANNIEN
Tacot liest Anzeigen aus diesen Ländern und erinnert an die dortigen Regeln. Sie lesen auf Deutsch, die Nachricht geht in der Sprache des Verkäufers raus.

VOR DER ÜBERWEISUNG, KOSTENLOS
Fügen Sie die Bankdaten oder Nachrichten des Verkäufers hinzu. Tacot prüft die IBAN, vergleicht den Namen und merkt, wenn sich das Konto geändert hat.

DER PREIS IM LAUF DER ZEIT
Machen Sie später einen neuen Screenshot: Tacot notiert, ob Preis oder Kilometerstand anders sind.

ZUVERLÄSSIGKEIT MIT QUELLEN
Die Schwachstellen von mehr als 140 Modellen aus über 22 Millionen britischen MOT-Prüfungen, dazu bekannte Motor- und Getriebeschäden. Wenn Tacot etwas nicht weiß, sagt es das.

DOKUMENTE
Foto oder PDF vom Prüfbericht oder einer Rechnung: Tacot vergleicht Kilometerstände, Daten und Kennzeichen mit der Anzeige.

EINE MAPPE ZUM TEILEN
Ein klares PDF für Freunde oder die Werkstatt, ohne Namen des Verkäufers und ohne Kennzeichen.

DIE BESICHTIGUNG
Eine Checkliste passend zum Modell, zum Abhaken am Auto.

WELCHES SOLL ES SEIN?
Ihre Autos nebeneinander. Tacot darf auch "keines" antworten.

FÜR DAS IPHONE DUO GEMACHT
Zugeklappt eine Seite nach der anderen. Aufgeklappt die Liste links und das Auto rechts, oder Ihre Autos nebeneinander.

KOSTENLOS, UND EIN EINZIGER KAUF, WENN SIE ALLES WOLLEN
Anzeigen prüfen ist kostenlos und unbegrenzt, mit Prüfung der Bankdaten, Preisverlauf, Nachricht an den Verkäufer, Händlerprüfung, PDF-Mappe und einem vollständig analysierten Auto. Der Pass, ein einmaliger Kauf ohne Abo, öffnet die volle Analyse aller Autos und den Vergleich.

Kein Konto, keine Werbung. Ihre Screenshots werden auf Ihrem iPhone gelesen. Sie werden nie an uns gesendet.

Tacot hilft bei der Entscheidung. Es ersetzt weder die Besichtigung noch die Prüfung durch Fachleute und urteilt nicht über die Ehrlichkeit eines Verkäufers. Tacot steht in keiner Verbindung zu Herstellern, Anzeigenportalen oder Behörden.
```

## 5. Nederlands

| Champ | Texte |
| --- | --- |
| Nom | `Tacot: autoadvertentie check` |
| Sous-titre | `Controleer voor je betaalt` |
| Texte promotionnel | Verleid door een autoadvertentie? Maak een schermafbeelding: Tacot toont wat niet klopt en wat je de verkoper moet vragen, voor je een euro betaalt. |
| Mots-clés | `tweedehands,wagen,auto,oplichting,verkoper,garage,kilometerstand,voorschot,pech,vergelijken,keuring` |

Description :

```
Verleid door een autoadvertentie? Maak een schermafbeelding, waar de advertentie ook staat. Tacot leest ze voor je ogen en toont wat niet klopt.

WAT ZICHZELF TEGENSPREEKT
Twee brandstoffen, twee kilometerstanden, twee garanties: Tacot toont de regels die niet bij elkaar passen.

VOOR JE EEN EURO BETAALT
Een voorschot vóór het bezoek, een te lage prijs, een garage zonder ondernemingsnummer: elke melding zegt waarom, en wat je kunt doen.

HET BERICHT AAN DE VERKOPER
Het staat klaar: Car-Pass, keuring, facturen, koude start op video. Je hoeft het alleen nog te versturen.

BELGIË, FRANKRIJK, DUITSLAND, VERENIGD KONINKRIJK
Tacot leest advertenties uit deze landen en herinnert je aan hun regels. Jij leest in het Nederlands, het bericht vertrekt in de taal van de verkoper.

VOOR DE OVERSCHRIJVING, GRATIS
Voeg de bankgegevens of de berichten van de verkoper toe. Tacot controleert de IBAN, vergelijkt de naam en ziet of de rekening onderweg veranderd is.

DE PRIJS IN DE TIJD
Maak later een nieuwe schermafbeelding: Tacot noteert een lagere prijs, een hogere prijs of een andere kilometerstand.

BETROUWBAARHEID, MET BRONNEN
De zwakke punten van meer dan 140 modellen, uit meer dan 22 miljoen Britse MOT-keuringen, en bekende defecten van motoren en versnellingsbakken. Als Tacot iets niet weet, zegt het dat.

DOCUMENTEN
Foto of pdf van de Car-Pass, de keuring of een factuur: Tacot vergelijkt de kilometerstanden, de data en de nummerplaat met de advertentie.

EEN DOSSIER OM TE DELEN
Een duidelijke pdf voor een vriend of een garagist, zonder de naam van de verkoper of de nummerplaat.

HET BEZOEK
Een checklist op maat van het model, om af te vinken bij de auto.

WELKE KIES JE?
Je auto's naast elkaar. Tacot mag ook "geen enkele" antwoorden.

GEMAAKT VOOR DE IPHONE DUO
Dicht: één pagina tegelijk. Open: de lijst aan de ene kant en de auto aan de andere, of je auto's naast elkaar.

GRATIS, EN ÉÉN AANKOOP ALS JE ALLES WILT
Advertenties nakijken is gratis en onbeperkt, met de controle van de bankgegevens, de prijs in de tijd, het bericht aan de verkoper, de controle van de garage, het pdf-dossier en één volledig geanalyseerde auto. De Pass, een eenmalige aankoop zonder abonnement, opent de volledige analyse van al je auto's en de vergelijking.

Geen account, geen reclame. Je schermafbeeldingen worden op je iPhone gelezen. Ze worden nooit naar ons gestuurd.

Tacot helpt je beslissen. Het vervangt geen bezoek en geen controle door een vakman, en oordeelt niet over de eerlijkheid van een verkoper. Tacot is niet verbonden aan een automerk, een advertentiesite of een overheidsdienst.
```

## 6. L'achat

« Tacot - achat » (GitHub Actions, à lancer à la main) crée le Pass : `com.padelup.tacot.pass`, non consommable, 2,99 €.
Capture pour la vérification : `store/iap-review.png`. L'ajouter à la première version avant de l'envoyer.

## 7. Note pour la vérification d'Apple

```
Tacot helps a private buyer read a used-car ad. No account is needed. The app is available in French, English, German and Dutch. The introduction can be skipped ("Skip"). Tap "Try it with 3 sample ads" on the first screen to try every feature with fictional ads, including the analysis animation and the comparison. The only purchase, the Tacot Pass (one-time, no subscription), opens from Settings or from Compare; Restore is on the same screen. Images are read on device with Vision. The only network call is the "Search" button for a French garage, which queries the French government company register (recherche-entreprises.api.gouv.fr). For other countries the app opens the official register in the browser. The app does not report anyone and does not publish anything about sellers.
```
