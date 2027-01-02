# FoldNavy : le message Reddit pour recruter des bêta-testeurs

À publier avec le film (`film/out/foldnavy-en-x-reddit.mp4`, 27 s) en pièce jointe. Le lien TestFlight n'est pas dans
le message : les volontaires écrivent en message privé, et on leur envoie le lien public. Les passages entre crochets
sont à adapter ou à retirer.

## Version anglaise (la principale)

**Titre** (au choix)

- I made a Battleship game that plays on a half-folded iPhone Duo, with the ships floating above the hinge. Looking for beta testers
- Battleship on a half-folded iPhone Duo: the enemy board stands up, yours lies flat. TestFlight beta is open
- FoldNavy beta (TestFlight): sea battle for foldable iPhone, also runs on any iPhone or iPad

**Texte**

Hi everyone,

I built a game around one idea: fold the iPhone Duo halfway, like a tiny laptop, and play Battleship on it.

The enemy's red board stands up on the top half. Your blue sea lies flat on the bottom half. Everything above the
boards (ships, jets circling the carrier, missile trails, explosions) is drawn for where your eyes are, so it looks
like it floats over the hinge. The front camera follows your head to do that. Nothing is recorded or sent, and the
game works if you say no.

The 27-second video shows a real game, not a mock-up.

What's in the beta:

- Solo against the computer.
- Face to face: two players on one phone. You close the phone to hide your fleet and hand it over. The other player
  opens it and first watches your shots land on their sea.
- Online and ranked through Game Center, 30 seconds per shot, with friend invites.
- No foldable? It runs on any iPhone or iPad with iOS 17 or later: the game shows the folded phone on a table and
  plays the same way.

What I'd like to know:

1. On an iPhone Duo: does the fold check accept your angle (it wants 85° to 125°)? Does the depth hold when you move
   your head, or does the picture swim?
2. Can you place your ships without reading anything? (You drag on the blue sea in the direction the ship should
   point.)
3. Online: did you find an opponent? Any game that got stuck, any timeout that felt unfair?
4. Sound and music: too loud, too quiet, tiring after ten minutes? Both can be switched off at the bottom of the
   mode screen.
5. Anything that looks broken. Please tell me which device you have.

I'm taking 25 testers. Want in? Send me a DM with the device you have, and I'll reply with the TestFlight link to
the ones I pick.

The game is free with three battles, then a one-time unlock ($1.99, no subscription). On TestFlight the purchase
costs nothing, so please try "Unlock" and "Restore purchases" too: that's the part I can't test alone.

The easiest way to report something is a screenshot in TestFlight ("Send Beta Feedback"), or a DM. I read and
answer everything.

[The music and sound effects were generated with ElevenLabs. Everything you see is drawn by the game itself.]

Thanks for trying it.

## Version française (courte)

**Titre** : J'ai fait une bataille navale qui se joue sur un iPhone Duo à moitié plié : je cherche des bêta-testeurs

**Texte**

Bonjour,

J'ai fabriqué un jeu autour d'une seule idée : plier l'iPhone Duo à moitié, comme un petit ordinateur portable, et y
jouer à la bataille navale.

Le plateau rouge de l'ennemi est debout sur la moitié du haut, votre mer bleue à plat sur celle du bas. Ce qui
s'élève au-dessus des plateaux (navires, avions autour du porte-avions, missiles, explosions) est dessiné pour
l'endroit où sont vos yeux : on dirait que ça flotte au-dessus de la charnière. La caméra avant suit votre tête pour
ça ; rien n'est enregistré ni envoyé, et le jeu marche si vous refusez.

Dans la bêta : solo contre l'ordinateur ; face à face à deux sur le même téléphone (on le referme pour cacher sa
flotte avant de le passer) ; en ligne et en classé par Game Center, 30 secondes par tir. Sans iPhone pliable, le jeu
tourne sur n'importe quel iPhone ou iPad sous iOS 17 ou plus.

Ce que j'aimerais savoir : la vérification de la pliure accepte-t-elle votre angle ? Le relief tient-il quand vous
bougez la tête ? Arrivez-vous à placer vos navires sans explication ? Trouvez-vous un adversaire en ligne ? Le son
et la musique sont-ils au bon niveau ?

Je prends 25 testeurs. Envie d'essayer ? Envoyez-moi un message privé en me disant quel appareil vous avez : je
réponds avec le lien TestFlight à ceux que je retiens.

Le jeu est gratuit avec trois batailles, puis un achat unique (1,99 €, sans abonnement). Sur TestFlight l'achat ne
coûte rien : essayez aussi « Débloquer » et « Restaurer mes achats ».

Pour me dire ce qui ne va pas : une capture envoyée depuis TestFlight ou un message privé. Je réponds à tout. Merci !

## Version très courte : demander qui veut tester avant la sortie

Sans lien dans le message : les volontaires écrivent en message privé, on leur répond avec le lien TestFlight. Avec le
film en pièce jointe.

**Titre** : Would anyone like to test my Battleship game for the half-folded iPhone Duo before it launches?

**Texte**

I made FoldNavy: fold the iPhone Duo halfway, the enemy's board stands up, your sea lies flat, and the ships,
missiles and explosions look like they float above the hinge. The video is a real game.

It comes out soon. Before that, I'd like 25 people to try it: solo, two players on one phone, or online. No
foldable needed, it also runs on any iPhone or iPad with iOS 17 or later.

Interested? Send me a DM with the device you have. I'll pick 25 testers and reply with the TestFlight link. All I ask
in return: tell me what felt wrong.

**En français**

Titre : Qui veut tester ma bataille navale pour iPhone Duo à moitié plié avant sa sortie ?

J'ai fait FoldNavy : on plie l'iPhone Duo à moitié, le plateau de l'ennemi se dresse, votre mer reste à plat, et les
navires, les missiles et les explosions semblent flotter au-dessus de la charnière. La vidéo montre une vraie partie.

Le jeu sort bientôt. Avant, j'aimerais que 25 personnes l'essaient : en solo, à deux sur le même téléphone, ou en
ligne. Pas besoin d'iPhone pliable, il tourne aussi sur n'importe quel iPhone ou iPad sous iOS 17 ou plus.

Ça vous tente ? Envoyez-moi un message privé en me disant quel appareil vous avez. Je choisis 25 testeurs et je leur
réponds avec le lien TestFlight. En échange, une seule chose : dites-moi ce qui vous a gêné.

## Avant de publier

- Le lien à envoyer en message privé est le lien public du groupe de testeurs externes « FoldNavy bêta » (créé par
  `tools/beta.py`, lancé par le workflow de la fiche avec `beta` à 1 ; le lien est dans `beta.txt`, branche
  `ci-foldnavy-fiche`). Il ne s'ouvre aux testeurs qu'une fois le build accepté par la vérification bêta d'Apple, et
  il est limité à 25 places : au-delà, TestFlight refuse les nouveaux venus.
- Chaque communauté a ses règles sur l'autopromotion et sur les contenus faits avec une IA : les lire avant de
  publier, et garder la phrase sur ElevenLabs là où c'est demandé.
- Répondre aux premiers commentaires dans l'heure : c'est ce qui fait vivre ce genre de message.
