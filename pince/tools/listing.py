"""La fiche App Store de Peekaclaw, dans toutes ses langues.

Écrit `tools/meta/peekaclaw.json` (lu par `tools/asc_meta.py`) et `pince/store/listing.json` (les notes pour Apple,
lues par `clapet/tools/asc_release.py`). Vérifie les longueurs imposées par l'App Store.

python3 pince/tools/listing.py
"""
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SITE = "https://foldly.netlify.app/peekaclaw/"

FR = {
    "name": "Peekaclaw : machine à pince 3D",
    "subtitle": "Le relief qui suit ton regard",
    "promo": "Bouge la tête : l'écran devient une vitrine. Regarde derrière la vitre, vise juste et attrape quinze doudous, du plus courant au légendaire.",
    "keywords": "peluche,grue,arcade,relief,doudou,kawaii,mignon,attrape,collection,fête foraine,jouet,parallaxe",
    "description": """Peekaclaw est une machine à pince pas comme les autres : elle est en relief, sans lunettes.

La caméra avant repère la position de ta tête, et l'image se redessine à chaque instant comme si l'écran était une vitre. Penche-toi à gauche, tu vois le côté gauche de la machine. Lève la tête, tu regardes par-dessus les doudous. Ce n'est pas un gadget : de face, impossible de savoir si la pince est assez loin. Il faut bouger pour viser juste.

COMME UNE VRAIE MACHINE
• Glisse ta pièce dans la fente : elle donne trois essais.
• Un manche, un gros bouton rouge, une pince à trois griffes qui se balance au bout de son câble.
• Bien centré, le doudou tient jusqu'à la trappe. De travers, il glisse en route.
• Le doudou gagné tombe dans le bac, sous une pluie de paillettes.

QUINZE DOUDOUS À COLLECTIONNER
Grenouille, ourson, lapin, renard, baleine, champignon, axolotl… puis les rares (panda, fantôme, dragon, abeille, fraise) et les légendaires (licorne, étoile, nuage arc-en-ciel), plus lourds et plus difficiles à attraper. Partage ta prise en une touche.

PENSÉ POUR L'IPHONE DUO
Ouvert, il offre la plus grande vitrine. À moitié plié et posé comme un ordinateur portable, la machine se dresse sur la moitié du haut et les commandes restent sous tes doigts. Le jeu fonctionne aussi sur tous les iPhone et iPad.

TA VIE PRIVÉE
La caméra sert uniquement à repérer la position de ton visage, sur l'appareil. Aucune image n'est enregistrée ni envoyée. Sans caméra, le relief suit l'inclinaison de l'appareil.

GRATUIT, SANS PUBLICITÉ
Des pièces te sont offertes chaque jour. Le Pass Peekaclaw, un achat unique et facultatif, sans abonnement, donne des pièces à volonté et la pince dorée.""",
}

EN = {
    "name": "Peekaclaw: 3D Claw Machine",
    "subtitle": "Move your head, grab plushies",
    "promo": "Move your head and the screen becomes a window. Peek behind the glass, aim true and grab fifteen plushies, from common to legendary.",
    "keywords": "crane,plush,plushie,arcade,parallax,kawaii,cute,toy,grabber,prize,collect,fair,depth,ufo catcher",
    "description": """Peekaclaw is a claw machine like no other: it has real depth, no glasses needed.

The front camera finds where your head is, and the picture is redrawn every instant as if the screen were a pane of glass. Lean left and you see the left side of the machine. Raise your head and you look over the plushies. It is not a gimmick: from straight ahead you cannot tell whether the claw is far enough back. You have to move to aim true.

LIKE A REAL MACHINE
• Slide your coin into the slot: it buys three tries.
• A joystick, a big red button, a three-prong claw that swings on its cable.
• Dead centre, the plushie holds all the way to the chute. Off centre, it slips on the way.
• Your prize drops into the bin in a shower of glitter.

FIFTEEN PLUSHIES TO COLLECT
Frog, bear, bunny, fox, whale, mushroom, axolotl… then the rare ones (panda, ghost, dragon, bee, strawberry) and the legendary ones (unicorn, star, rainbow cloud), heavier and harder to grab. Share your catch in one tap.

MADE FOR IPHONE DUO
Unfolded, it gives you the biggest window. Half folded and set down like a laptop, the machine stands on the top half and the controls stay under your fingers. The game also works on every iPhone and iPad.

YOUR PRIVACY
The camera is only used to find the position of your face, on the device. No image is recorded or sent. Without the camera, the effect follows the tilt of the device.

FREE, NO ADS
You get free coins every day. The Peekaclaw Pass, an optional one-time purchase with no subscription, gives you unlimited coins and the golden claw.""",
}

ES = {
    "name": "Peekaclaw: máquina de gancho",
    "subtitle": "Mueve la cabeza y atrápalos",
    "promo": "Mueve la cabeza y la pantalla se convierte en un escaparate. Mira detrás del cristal, apunta bien y atrapa quince peluches, del común al legendario.",
    "keywords": "peluche,grúa,garra,arcade,3D,pinza,kawaii,bonito,juguete,premio,colección,feria,paralaje",
    "description": """Peekaclaw es una máquina de gancho distinta a todas: tiene profundidad de verdad, sin gafas.

La cámara frontal localiza tu cabeza y la imagen se redibuja a cada instante, como si la pantalla fuera un cristal. Inclínate a la izquierda y verás el lado izquierdo de la máquina. Sube la cabeza y mirarás por encima de los peluches. No es un adorno: de frente no se sabe si la pinza está lo bastante al fondo. Hay que moverse para apuntar bien.

COMO UNA MÁQUINA DE VERDAD
• Desliza tu moneda en la ranura: da tres intentos.
• Una palanca, un gran botón rojo y una pinza de tres garras que se balancea en su cable.
• Bien centrado, el peluche aguanta hasta la trampilla. Torcido, se resbala por el camino.
• El premio cae en el cajón bajo una lluvia de purpurina.

QUINCE PELUCHES PARA COLECCIONAR
Rana, osito, conejo, zorro, ballena, seta, ajolote… luego los raros (panda, fantasma, dragón, abeja, fresa) y los legendarios (unicornio, estrella, nube arcoíris), más pesados y difíciles de atrapar. Comparte tu captura con un toque.

PENSADO PARA EL IPHONE DUO
Abierto, ofrece el escaparate más grande. Medio plegado, como un portátil, la máquina se alza en la mitad de arriba y los mandos quedan bajo tus dedos. También funciona en todos los iPhone y iPad.

TU PRIVACIDAD
La cámara solo sirve para localizar tu cara, en el dispositivo. No se graba ni se envía ninguna imagen. Sin cámara, el efecto sigue la inclinación del dispositivo.

GRATIS, SIN ANUNCIOS
Recibes monedas gratis cada día. El Pase Peekaclaw, una compra única y opcional, sin suscripción, da monedas ilimitadas y la pinza dorada.""",
}

DE = {
    "name": "Peekaclaw: 3D-Greifautomat",
    "subtitle": "Kopf bewegen, Plüschis greifen",
    "promo": "Beweg den Kopf und der Bildschirm wird zum Schaufenster. Schau hinter das Glas, ziel genau und schnapp dir fünfzehn Plüschis, von gewöhnlich bis legendär.",
    "keywords": "greifer,kran,plüsch,kuscheltier,arcade,3D,kawaii,süß,spielzeug,preis,sammeln,jahrmarkt,parallaxe",
    "description": """Peekaclaw ist ein Greifautomat wie kein anderer: Er hat echte Tiefe, ganz ohne Brille.

Die Frontkamera erkennt, wo dein Kopf ist, und das Bild wird in jedem Moment neu gezeichnet, als wäre der Bildschirm eine Glasscheibe. Lehn dich nach links und du siehst die linke Seite des Automaten. Heb den Kopf und du schaust über die Plüschis hinweg. Das ist keine Spielerei: Von vorn erkennt man nicht, ob der Greifer weit genug hinten ist. Du musst dich bewegen, um genau zu zielen.

WIE EIN ECHTER AUTOMAT
• Schieb deine Münze in den Schlitz: Sie bringt drei Versuche.
• Ein Joystick, ein großer roter Knopf und ein Greifer mit drei Krallen, der am Seil schwingt.
• Genau mittig hält das Plüschi bis zur Klappe. Schief gegriffen rutscht es unterwegs heraus.
• Dein Gewinn fällt im Glitzerregen ins Fach.

FÜNFZEHN PLÜSCHIS ZUM SAMMELN
Frosch, Bär, Hase, Fuchs, Wal, Pilz, Axolotl … dann die seltenen (Panda, Gespenst, Drache, Biene, Erdbeere) und die legendären (Einhorn, Stern, Regenbogenwolke), schwerer und kniffliger zu greifen. Teile deinen Fang mit einem Tipp.

GEMACHT FÜR DAS IPHONE DUO
Aufgeklappt bietet es das größte Schaufenster. Halb gefaltet wie ein Laptop steht der Automat auf der oberen Hälfte und die Steuerung bleibt unter deinen Fingern. Das Spiel läuft auch auf jedem iPhone und iPad.

DEINE PRIVATSPHÄRE
Die Kamera dient nur dazu, die Position deines Gesichts zu erkennen, direkt auf dem Gerät. Es wird kein Bild gespeichert oder gesendet. Ohne Kamera folgt der Effekt der Neigung des Geräts.

GRATIS, OHNE WERBUNG
Jeden Tag gibt es Gratis-Münzen. Der Peekaclaw-Pass, ein freiwilliger Einmalkauf ohne Abo, bringt unbegrenzt Münzen und den goldenen Greifer.""",
}

IT = {
    "name": "Peekaclaw: pesca peluche 3D",
    "subtitle": "Muovi la testa e acchiappali",
    "promo": "Muovi la testa e lo schermo diventa una vetrina. Guarda dietro il vetro, mira bene e prendi quindici peluche, dal comune al leggendario.",
    "keywords": "pinza,gru,artiglio,arcade,kawaii,carino,giocattolo,premio,collezione,luna park,parallasse,gancio",
    "description": """Peekaclaw è una macchina pesca peluche diversa da tutte: ha una profondità vera, senza occhiali.

La fotocamera frontale trova la posizione della tua testa e l'immagine viene ridisegnata a ogni istante, come se lo schermo fosse un vetro. Spostati a sinistra e vedi il lato sinistro della macchina. Alza la testa e guardi sopra i peluche. Non è un trucco: di fronte non si capisce se la pinza è abbastanza in fondo. Bisogna muoversi per mirare bene.

COME UNA MACCHINA VERA
• Fai scivolare la moneta nella fessura: vale tre tentativi.
• Un joystick, un grande pulsante rosso e una pinza a tre artigli che dondola sul cavo.
• Ben centrato, il peluche regge fino alla botola. Storto, scivola per strada.
• Il premio cade nel cassetto sotto una pioggia di brillantini.

QUINDICI PELUCHE DA COLLEZIONARE
Rana, orsetto, coniglio, volpe, balena, fungo, axolotl… poi i rari (panda, fantasma, drago, ape, fragola) e i leggendari (unicorno, stella, nuvola arcobaleno), più pesanti e difficili da prendere. Condividi la tua preda con un tocco.

PENSATO PER IPHONE DUO
Aperto, offre la vetrina più grande. Piegato a metà come un portatile, la macchina si alza sulla metà superiore e i comandi restano sotto le dita. Il gioco funziona anche su tutti gli iPhone e iPad.

LA TUA PRIVACY
La fotocamera serve solo a trovare la posizione del tuo viso, sul dispositivo. Nessuna immagine viene registrata o inviata. Senza fotocamera, l'effetto segue l'inclinazione del dispositivo.

GRATIS, SENZA PUBBLICITÀ
Ogni giorno ricevi monete gratis. Il Pass Peekaclaw, un acquisto unico e facoltativo, senza abbonamento, dà monete illimitate e la pinza dorata.""",
}

PT = {
    "name": "Peekaclaw: máquina de garra 3D",
    "subtitle": "Mexa a cabeça e pegue todos",
    "promo": "Mexa a cabeça e a tela vira uma vitrine. Olhe atrás do vidro, mire bem e pegue quinze pelúcias, da comum à lendária.",
    "keywords": "pelúcia,grua,pinça,arcade,kawaii,fofo,brinquedo,prêmio,coleção,parque,paralaxe,bichinho,pegar",
    "description": """Peekaclaw é uma máquina de garra diferente de todas: tem profundidade de verdade, sem óculos.

A câmera frontal encontra a posição da sua cabeça e a imagem é redesenhada a cada instante, como se a tela fosse um vidro. Incline-se para a esquerda e você vê o lado esquerdo da máquina. Levante a cabeça e olhe por cima das pelúcias. Não é enfeite: de frente não dá para saber se a garra está fundo o bastante. É preciso se mexer para mirar bem.

COMO UMA MÁQUINA DE VERDADE
• Deslize a moeda na fenda: ela dá três tentativas.
• Um joystick, um grande botão vermelho e uma garra de três dedos que balança no cabo.
• Bem centralizada, a pelúcia aguenta até a saída. Torta, ela escorrega no caminho.
• O prêmio cai na gaveta sob uma chuva de purpurina.

QUINZE PELÚCIAS PARA COLECIONAR
Rã, ursinho, coelho, raposa, baleia, cogumelo, axolote… depois as raras (panda, fantasma, dragão, abelha, morango) e as lendárias (unicórnio, estrela, nuvem arco-íris), mais pesadas e difíceis de pegar. Compartilhe sua conquista com um toque.

FEITO PARA O IPHONE DUO
Aberto, ele oferece a maior vitrine. Meio dobrado, como um notebook, a máquina fica de pé na metade de cima e os controles ficam sob seus dedos. O jogo também funciona em todos os iPhones e iPads.

SUA PRIVACIDADE
A câmera só serve para encontrar a posição do seu rosto, no aparelho. Nenhuma imagem é gravada ou enviada. Sem câmera, o efeito segue a inclinação do aparelho.

GRÁTIS, SEM ANÚNCIOS
Você ganha moedas grátis todos os dias. O Passe Peekaclaw, uma compra única e opcional, sem assinatura, dá moedas ilimitadas e a garra dourada.""",
}

JA = {
    "name": "Peekaclaw：3Dクレーンゲーム",
    "subtitle": "頭を動かして、のぞいてゲット",
    "promo": "頭を動かすと、画面がショーケースに変わります。ガラスの奥をのぞき、よく狙って、コモンからレジェンドまで15種類のぬいぐるみをゲットしよう。",
    "keywords": "ぬいぐるみ,UFOキャッチャー,アーケード,立体,かわいい,景品,コレクション,おもちゃ,視差,キャッチャー,ゲーセン",
    "description": """Peekaclawは、これまでにないクレーンゲーム。メガネなしで本物の奥行きを感じられます。

フロントカメラが頭の位置をとらえ、画面がガラス窓であるかのように映像を描き直します。左に寄ればマシンの左側が、頭を上げればぬいぐるみの向こうが見えます。これは飾りではありません。正面からではアームが十分奥にあるか分からないので、動いて確かめて狙いましょう。

本物のマシンのように
• コインを投入口にスライドすると3回遊べます。
• レバーと大きな赤いボタン、ワイヤーの先で揺れる3本爪のアーム。
• 真ん中をつかめば出口まで運べます。ずれていると途中で落ちてしまいます。
• ゲットした景品は、キラキラの紙吹雪とともに取り出し口へ。

15種類のぬいぐるみを集めよう
カエル、クマ、ウサギ、キツネ、クジラ、キノコ、ウーパールーパー…さらにレア（パンダ、オバケ、ドラゴン、ハチ、イチゴ）とレジェンド（ユニコーン、星、虹の雲）。重くて取りにくい相手です。ゲットしたらワンタップでシェア。

iPhone Duoのために
開けばいちばん大きなショーケースに。半分に折ってノートパソコンのように置けば、上半分にマシン、手元に操作盤。すべてのiPhoneとiPadでも遊べます。

プライバシー
カメラは顔の位置を知るためだけに、端末内で使われます。映像は保存も送信もされません。カメラなしの場合は、端末の傾きで動きます。

無料・広告なし
毎日無料のコインがもらえます。Peekaclawパス（任意の買い切り、サブスクなし）でコインが無制限になり、ゴールドのアームが使えます。""",
}

KO = {
    "name": "Peekaclaw: 3D 인형뽑기",
    "subtitle": "머리를 움직여 들여다보고 뽑기",
    "promo": "머리를 움직이면 화면이 진열장이 됩니다. 유리 너머를 들여다보고 잘 조준해서 일반부터 전설까지 인형 15종을 뽑아 보세요.",
    "keywords": "인형,뽑기,크레인,집게,오락실,입체,귀여운,장난감,경품,수집,시차,캐처,카와이",
    "description": """Peekaclaw는 어디에도 없던 인형뽑기입니다. 안경 없이 진짜 깊이가 느껴져요.

전면 카메라가 머리 위치를 찾고, 화면이 유리창인 것처럼 매 순간 그림을 다시 그립니다. 왼쪽으로 기울이면 기계의 왼쪽 면이, 머리를 들면 인형들 너머가 보여요. 장식이 아닙니다. 정면에서는 집게가 충분히 안쪽에 있는지 알 수 없어요. 움직여서 확인하고 조준하세요.

진짜 기계처럼
• 동전을 투입구에 밀어 넣으면 세 번 할 수 있어요.
• 조이스틱, 커다란 빨간 버튼, 줄 끝에서 흔들리는 세 발 집게.
• 정확히 가운데를 잡으면 출구까지 가져가고, 비뚤게 잡으면 도중에 미끄러져요.
• 뽑은 인형은 반짝이 가루와 함께 수납함으로 떨어집니다.

모아 보는 인형 15종
개구리, 곰, 토끼, 여우, 고래, 버섯, 우파루파… 그리고 희귀(판다, 유령, 드래곤, 꿀벌, 딸기)와 전설(유니콘, 별, 무지개 구름). 더 무겁고 뽑기 어려워요. 뽑은 인형은 한 번의 탭으로 공유하세요.

iPhone Duo에 맞춘 설계
펼치면 가장 큰 진열장이 됩니다. 반쯤 접어 노트북처럼 놓으면 위쪽 절반에 기계가 서고 조작부는 손끝에 남아요. 모든 iPhone과 iPad에서도 즐길 수 있습니다.

개인정보 보호
카메라는 기기 안에서 얼굴 위치를 찾는 데만 쓰입니다. 영상은 저장되거나 전송되지 않습니다. 카메라 없이도 기기 기울기로 효과를 즐길 수 있어요.

무료, 광고 없음
매일 무료 동전을 받아요. Peekaclaw 패스(선택 사항, 한 번 구매, 구독 없음)를 사면 동전이 무제한이고 황금 집게를 쓸 수 있습니다.""",
}

ZH_HANS = {
    "name": "Peekaclaw：3D 抓娃娃机",
    "subtitle": "动动头，看进玻璃里面",
    "promo": "动动头，屏幕就变成橱窗。看看玻璃后面，瞄准目标，抓走十五只玩偶，从普通到传说。",
    "keywords": "抓娃娃,娃娃机,夹娃娃,玩偶,毛绒,街机,立体,可爱,玩具,奖品,收集,视差,爪子",
    "description": """Peekaclaw 是一台与众不同的抓娃娃机：不用戴眼镜，就有真实的纵深感。

前置摄像头会找到你头部的位置，画面随时重新绘制，仿佛屏幕就是一块玻璃。向左探身，就能看到机器的左侧；抬起头，就能越过玩偶往里看。这不是噱头：从正面看，根本分不清爪子够不够靠后。想瞄得准，就得动起来。

像真的机器一样
• 把金币滑进投币口：可以玩三次。
• 一根摇杆、一个大红按钮，还有一只在钢索上摇晃的三爪夹。
• 抓得正，玩偶能一路带到出口；抓歪了，半路就会滑落。
• 抓到的奖品伴着亮片落进取物口。

十五只玩偶等你收集
青蛙、小熊、兔子、狐狸、鲸鱼、蘑菇、六角恐龙……还有稀有的（熊猫、幽灵、小龙、蜜蜂、草莓）和传说的（独角兽、星星、彩虹云），更重也更难抓。一键分享你的战利品。

为 iPhone Duo 而设计
展开后是最大的橱窗。半折起来像笔记本电脑一样放着，机器立在上半屏，操作台就在指尖。所有 iPhone 和 iPad 也都能玩。

你的隐私
摄像头只在设备上用来定位你的脸。不会录制或发送任何画面。不使用摄像头时，效果会跟随设备倾斜。

免费，无广告
每天都有免费金币。Peekaclaw 通行证是可选的一次性购买，无需订阅：金币无限，还有黄金爪子。""",
}

ZH_HANT = {
    "name": "Peekaclaw：3D 夾娃娃機",
    "subtitle": "動動頭，看進玻璃裡面",
    "promo": "動動頭，螢幕就變成櫥窗。看看玻璃後面，瞄準目標，夾走十五隻玩偶，從普通到傳說。",
    "keywords": "夾娃娃,娃娃機,抓娃娃,玩偶,絨毛,街機,立體,可愛,玩具,獎品,收集,視差,爪子",
    "description": """Peekaclaw 是一台與眾不同的夾娃娃機：不用戴眼鏡，就有真實的景深。

前置相機會找到你頭部的位置，畫面隨時重新繪製，彷彿螢幕就是一片玻璃。向左探身，就能看到機台的左側；抬起頭，就能越過玩偶往裡看。這不是噱頭：從正面看，根本分不清爪子夠不夠靠後。想瞄得準，就得動起來。

像真的機台一樣
• 把金幣滑進投幣口：可以玩三次。
• 一支搖桿、一顆大紅按鈕，還有一隻在鋼索上搖晃的三爪夾。
• 夾得正，玩偶能一路帶到出口；夾歪了，半路就會滑落。
• 夾到的獎品伴著亮片落進取物口。

十五隻玩偶等你收集
青蛙、小熊、兔子、狐狸、鯨魚、蘑菇、六角恐龍……還有稀有的（熊貓、幽靈、小龍、蜜蜂、草莓）和傳說的（獨角獸、星星、彩虹雲），更重也更難夾。一鍵分享你的戰利品。

為 iPhone Duo 而設計
展開後是最大的櫥窗。半摺起來像筆電一樣放著，機台立在上半螢幕，操作台就在指尖。所有 iPhone 和 iPad 也都能玩。

你的隱私
相機只在裝置上用來定位你的臉。不會錄製或傳送任何畫面。不使用相機時，效果會跟隨裝置傾斜。

免費，無廣告
每天都有免費金幣。Peekaclaw 通行證是可選的一次性購買，無需訂閱：金幣無限，還有黃金爪子。""",
}

RU = {
    "name": "Peekaclaw: 3D-автомат игрушек",
    "subtitle": "Двигай головой и хватай",
    "promo": "Двигайте головой — и экран превращается в витрину. Загляните за стекло, цельтесь точнее и соберите пятнадцать игрушек, от обычных до легендарных.",
    "keywords": "игрушка,кран,клешня,хватайка,аркада,объём,кавай,милый,приз,коллекция,параллакс,плюш",
    "description": """Peekaclaw — автомат с игрушками, не похожий на другие: у него настоящая глубина, без очков.

Фронтальная камера находит положение головы, и картинка каждое мгновение перерисовывается так, будто экран — это стекло. Наклонитесь влево — увидите левую сторону автомата. Поднимите голову — заглянете поверх игрушек. Это не украшение: спереди не понять, достаточно ли далеко клешня. Чтобы прицелиться, нужно двигаться.

КАК НАСТОЯЩИЙ АВТОМАТ
• Вставьте монету в прорезь: она даёт три попытки.
• Джойстик, большая красная кнопка и клешня с тремя когтями, которая качается на тросе.
• Схватили по центру — игрушка доедет до люка. Криво — соскользнёт по дороге.
• Приз падает в лоток под дождём из блёсток.

ПЯТНАДЦАТЬ ИГРУШЕК ДЛЯ КОЛЛЕКЦИИ
Лягушка, мишка, зайка, лис, кит, гриб, аксолотль… затем редкие (панда, привидение, дракон, пчёлка, клубничка) и легендарные (единорог, звезда, радужное облако) — тяжелее и капризнее. Делитесь уловом в одно касание.

СОЗДАНО ДЛЯ IPHONE DUO
В раскрытом виде это самая большая витрина. Сложите его наполовину, как ноутбук: автомат встанет на верхней половине, а управление останется под пальцами. Игра работает и на любых iPhone и iPad.

ВАША КОНФИДЕНЦИАЛЬНОСТЬ
Камера нужна только чтобы определить положение лица, прямо на устройстве. Изображение не записывается и не отправляется. Без камеры эффект следует за наклоном устройства.

БЕСПЛАТНО, БЕЗ РЕКЛАМЫ
Каждый день вы получаете бесплатные монеты. Пропуск Peekaclaw — необязательная разовая покупка без подписки: безлимитные монеты и золотая клешня.""",
}

AR = {
    "name": "Peekaclaw: آلة المخلب 3D",
    "subtitle": "حرّك رأسك والتقط الدمى",
    "promo": "حرّك رأسك فتتحول الشاشة إلى واجهة عرض. انظر خلف الزجاج، صوّب جيدًا والتقط خمس عشرة دمية، من الشائعة إلى الأسطورية.",
    "keywords": "مخلب,رافعة,دمية,دمى,أركيد,ثلاثي الأبعاد,لطيف,لعبة,جائزة,تجميع,ملاهي,كاواي",
    "description": """Peekaclaw آلة مخلب لا تشبه غيرها: فيها عمق حقيقي، ومن دون نظارات.

تحدد الكاميرا الأمامية موضع رأسك، وتُعاد رسم الصورة في كل لحظة كأن الشاشة لوح زجاج. مِل إلى اليسار فترى الجانب الأيسر من الآلة. ارفع رأسك فتنظر من فوق الدمى. ليست مجرد زينة: من الأمام لا يمكنك أن تعرف هل المخلب بعيد كفاية. عليك أن تتحرك لتصوّب بدقة.

مثل آلة حقيقية
• أدخل عملتك في الفتحة: تمنحك ثلاث محاولات.
• عصا تحكم، زر أحمر كبير، ومخلب بثلاث أصابع يتأرجح على حبله.
• إذا أمسكت الدمية من وسطها بقيت حتى الفتحة. وإذا أمسكتها مائلة انزلقت في الطريق.
• تسقط جائزتك في الصندوق تحت مطر من البريق.

خمس عشرة دمية للتجميع
ضفدع، دب، أرنب، ثعلب، حوت، فطر، أكسولوتل… ثم النادرة (باندا، شبح، تنين، نحلة، فراولة) والأسطورية (وحيد القرن، نجمة، غيمة قوس قزح)، وهي أثقل وأصعب. شارك ما التقطته بلمسة واحدة.

مصمَّمة لـ iPhone Duo
مفتوحًا يمنحك أكبر واجهة عرض. وإذا طويته نصف طيّة ووضعته كحاسوب محمول وقفت الآلة في النصف العلوي وبقيت أدوات التحكم تحت أصابعك. تعمل اللعبة أيضًا على كل أجهزة iPhone و iPad.

خصوصيتك
تُستخدم الكاميرا فقط لتحديد موضع وجهك، على الجهاز نفسه. لا تُسجَّل أي صورة ولا تُرسَل. ومن دون الكاميرا يتبع التأثير ميلان الجهاز.

مجانية وبلا إعلانات
تحصل على عملات مجانية كل يوم. بطاقة Peekaclaw شراء اختياري لمرة واحدة بلا اشتراك: عملات بلا حدود والمخلب الذهبي.""",
}

HI = {
    "name": "Peekaclaw: 3D क्लॉ मशीन",
    "subtitle": "सिर हिलाओ, खिलौने पकड़ो",
    "promo": "सिर हिलाइए और स्क्रीन एक शोकेस बन जाती है। शीशे के पीछे झाँकिए, सही निशाना लगाइए और आम से पौराणिक तक पंद्रह खिलौने पकड़िए।",
    "keywords": "क्लॉ,क्रेन,खिलौना,टेडी,आर्केड,3D,प्यारा,इनाम,संग्रह,मेला,पंजा,गेम,claw,toy,plush",
    "description": """Peekaclaw एक अनोखी क्लॉ मशीन है: इसमें असली गहराई है, बिना चश्मे के।

फ्रंट कैमरा आपके सिर की जगह पहचानता है, और तस्वीर हर पल ऐसे बनती है मानो स्क्रीन एक शीशा हो। बाईं ओर झुकिए तो मशीन का बायाँ हिस्सा दिखेगा। सिर उठाइए तो खिलौनों के ऊपर से देख पाएँगे। यह सजावट भर नहीं है: सामने से पता नहीं चलता कि पंजा काफ़ी पीछे है या नहीं। सही निशाने के लिए हिलना पड़ता है।

असली मशीन जैसी
• सिक्का स्लॉट में सरकाइए: तीन कोशिशें मिलती हैं।
• एक जॉयस्टिक, एक बड़ा लाल बटन और तार पर झूलता तीन उँगलियों वाला पंजा।
• ठीक बीच से पकड़ें तो खिलौना निकास तक टिकता है। टेढ़ा पकड़ें तो रास्ते में फिसल जाता है।
• जीता हुआ इनाम चमकीली बौछार के साथ डिब्बे में गिरता है।

पंद्रह खिलौने जमा कीजिए
मेंढक, भालू, खरगोश, लोमड़ी, व्हेल, मशरूम, एक्सोलोटल… फिर दुर्लभ (पांडा, भूत, ड्रैगन, मधुमक्खी, स्ट्रॉबेरी) और पौराणिक (यूनिकॉर्न, तारा, इंद्रधनुषी बादल), जो भारी हैं और मुश्किल से पकड़ में आते हैं। अपनी जीत एक टैप में शेयर कीजिए।

IPHONE DUO के लिए बनी
खुला होने पर सबसे बड़ा शोकेस मिलता है। आधा मोड़कर लैपटॉप की तरह रखें तो मशीन ऊपर के हिस्से में खड़ी रहती है और कंट्रोल उँगलियों के नीचे। खेल हर iPhone और iPad पर भी चलता है।

आपकी निजता
कैमरा सिर्फ़ डिवाइस पर आपके चेहरे की जगह जानने के लिए है। कोई तस्वीर रिकॉर्ड या भेजी नहीं जाती। कैमरे के बिना, प्रभाव डिवाइस के झुकाव के साथ चलता है।

मुफ़्त, बिना विज्ञापन
हर दिन मुफ़्त सिक्के मिलते हैं। Peekaclaw पास एक वैकल्पिक, एक बार की खरीद है, बिना सब्सक्रिप्शन: असीमित सिक्के और सुनहरा पंजा।""",
}

ID = {
    "name": "Peekaclaw: Mesin Capit 3D",
    "subtitle": "Gerakkan kepala, raih boneka",
    "promo": "Gerakkan kepala dan layar berubah jadi etalase. Intip di balik kaca, bidik tepat, dan tangkap lima belas boneka, dari biasa sampai legendaris.",
    "keywords": "boneka,derek,arkade,lucu,kawaii,mainan,hadiah,koleksi,pasar malam,paralaks,claw,penjepit",
    "description": """Peekaclaw adalah mesin capit yang berbeda dari yang lain: punya kedalaman sungguhan, tanpa kacamata.

Kamera depan mencari posisi kepalamu, lalu gambar digambar ulang setiap saat seolah-olah layar adalah kaca. Condong ke kiri, kamu melihat sisi kiri mesin. Angkat kepala, kamu melihat dari atas boneka. Ini bukan hiasan: dari depan kamu tidak tahu apakah capit sudah cukup ke belakang. Kamu harus bergerak untuk membidik dengan tepat.

SEPERTI MESIN SUNGGUHAN
• Geser koin ke slot: dapat tiga percobaan.
• Joystick, tombol merah besar, dan capit tiga jari yang berayun di kabelnya.
• Kalau pas di tengah, boneka bertahan sampai lubang keluar. Kalau miring, ia tergelincir di jalan.
• Hadiahmu jatuh ke laci dengan hujan kerlap-kerlip.

LIMA BELAS BONEKA UNTUK DIKOLEKSI
Katak, beruang, kelinci, rubah, paus, jamur, axolotl… lalu yang langka (panda, hantu, naga, lebah, stroberi) dan yang legendaris (unicorn, bintang, awan pelangi), lebih berat dan lebih sulit ditangkap. Bagikan tangkapanmu dengan sekali ketuk.

DIBUAT UNTUK IPHONE DUO
Saat dibuka, ia jadi etalase terbesar. Dilipat setengah seperti laptop, mesin berdiri di bagian atas dan kontrol tetap di bawah jarimu. Game ini juga berjalan di semua iPhone dan iPad.

PRIVASIMU
Kamera hanya dipakai untuk mengetahui posisi wajahmu, di perangkat. Tidak ada gambar yang direkam atau dikirim. Tanpa kamera, efek mengikuti kemiringan perangkat.

GRATIS, TANPA IKLAN
Kamu dapat koin gratis setiap hari. Pass Peekaclaw adalah pembelian sekali yang opsional, tanpa langganan: koin tanpa batas dan capit emas.""",
}

TR = {
    "name": "Peekaclaw: 3D Oyuncak Makinesi",
    "subtitle": "Başını oynat, peluşları yakala",
    "promo": "Başını oynat, ekran bir vitrine dönüşsün. Camın arkasına bak, iyi nişan al ve sıradandan efsaneviye on beş peluşu yakala.",
    "keywords": "peluş,vinç,kıskaç,pençe,atari,sevimli,kawaii,ödül,koleksiyon,lunapark,paralaks,kapmaca",
    "description": """Peekaclaw başka hiçbirine benzemeyen bir oyuncak makinesi: gözlüksüz, gerçek derinliği var.

Ön kamera başının yerini bulur ve görüntü, ekran bir cammış gibi her an yeniden çizilir. Sola eğil, makinenin sol yanını görürsün. Başını kaldır, peluşların üstünden bakarsın. Bu bir süs değil: karşıdan bakınca kıskacın yeterince geride olup olmadığını anlayamazsın. İyi nişan almak için hareket etmen gerekir.

GERÇEK BİR MAKİNE GİBİ
• Jetonu yuvaya kaydır: üç deneme verir.
• Bir kumanda kolu, büyük kırmızı bir düğme ve halatının ucunda sallanan üç parmaklı bir kıskaç.
• Tam ortadan tutarsan peluş çıkışa kadar dayanır. Yamuk tutarsan yolda kayar.
• Ödülün, simli bir yağmurla hazneye düşer.

BİRİKTİRİLECEK ON BEŞ PELUŞ
Kurbağa, ayı, tavşan, tilki, balina, mantar, aksolot… sonra nadirler (panda, hayalet, ejderha, arı, çilek) ve efsaneviler (tek boynuzlu at, yıldız, gökkuşağı bulutu); daha ağır ve yakalaması daha zor. Yakaladığını tek dokunuşla paylaş.

IPHONE DUO İÇİN TASARLANDI
Açıkken en büyük vitrini sunar. Yarı katlayıp dizüstü bilgisayar gibi koyduğunda makine üst yarıda durur, kumandalar parmaklarının altında kalır. Oyun tüm iPhone ve iPad'lerde de çalışır.

GİZLİLİĞİN
Kamera yalnızca cihazda yüzünün konumunu bulmak için kullanılır. Hiçbir görüntü kaydedilmez ve gönderilmez. Kamera olmadan efekt cihazın eğimini izler.

ÜCRETSİZ, REKLAMSIZ
Her gün ücretsiz jeton alırsın. Peekaclaw Pass isteğe bağlı, tek seferlik bir satın almadır, abonelik yoktur: sınırsız jeton ve altın kıskaç.""",
}

# Les nouveautés de la version en cours (« Nouveautés » sur l'App Store), par langue.
VERSION = "1.1"
NEWS = {
    "fr": """La machine de Noël est arrivée !
• Une machine sous la neige et huit nouveaux doudous : pingouin, renne, bonhomme de neige, pain d'épices, sapin, cadeau, lutin et Père Noël.
• Le calendrier de l'Avent : une case à ouvrir chaque jour de décembre, pour des pièces ou un doudou de Noël. Les cases manquées restent ouvrables.
• Une première partie guidée par les doudous, et une musique plus douce.""",
    "en": """The Christmas machine is here!
• A snowy machine and eight new plushies: penguin, reindeer, snowman, gingerbread, Christmas tree, present, elf and Santa.
• The Advent calendar: a door to open every day of December, for coins or a Christmas plushie. Missed doors stay open.
• A first game guided by the plushies, and softer music.""",
    "es": """¡Ya está aquí la máquina de Navidad!
• Una máquina nevada y ocho peluches nuevos: pingüino, reno, muñeco de nieve, pan de jengibre, árbol de Navidad, regalo, duende y Papá Noel.
• El calendario de Adviento: una casilla para abrir cada día de diciembre, con monedas o un peluche de Navidad. Las casillas perdidas siguen disponibles.
• Una primera partida guiada por los peluches y una música más suave.""",
    "de": """Der Weihnachtsautomat ist da!
• Ein verschneiter Automat und acht neue Plüschis: Pinguin, Rentier, Schneemann, Lebkuchen, Weihnachtsbaum, Geschenk, Wichtel und Weihnachtsmann.
• Der Adventskalender: jeden Tag im Dezember ein Türchen mit Münzen oder einem Weihnachts-Plüschi. Verpasste Türchen bleiben offen.
• Ein erstes Spiel, bei dem die Plüschis dich anleiten, und sanftere Musik.""",
    "it": """È arrivata la macchina di Natale!
• Una macchina innevata e otto nuovi peluche: pinguino, renna, pupazzo di neve, pan di zenzero, albero di Natale, regalo, elfo e Babbo Natale.
• Il calendario dell'Avvento: una casella da aprire ogni giorno di dicembre, con monete o un peluche di Natale. Le caselle perse restano apribili.
• Una prima partita guidata dai peluche e una musica più dolce.""",
    "pt": """A máquina de Natal chegou!
• Uma máquina coberta de neve e oito novas pelúcias: pinguim, rena, boneco de neve, biscoito de gengibre, árvore de Natal, presente, duende e Papai Noel.
• O calendário do Advento: uma casinha para abrir a cada dia de dezembro, com moedas ou uma pelúcia de Natal. As casinhas perdidas continuam disponíveis.
• Uma primeira partida guiada pelas pelúcias e uma música mais suave.""",
    "ja": """クリスマスマシンが登場！
• 雪のマシンと8種類の新しいぬいぐるみ：ペンギン、トナカイ、雪だるま、ジンジャーブレッド、ツリー、プレゼント、エルフ、サンタさん。
• アドベントカレンダー：12月は毎日ひとつ窓を開けて、コインやクリスマスのぬいぐるみをもらおう。開け忘れた窓もあとから開けられます。
• ぬいぐるみが教えてくれる最初のプレイと、やさしい音楽。""",
    "ko": """크리스마스 기계가 찾아왔어요!
• 눈 덮인 기계와 새로운 인형 8종: 펭귄, 순록, 눈사람, 진저브레드, 크리스마스트리, 선물, 요정, 산타.
• 어드벤트 캘린더: 12월 매일 한 칸씩 열고 동전이나 크리스마스 인형을 받으세요. 놓친 칸도 나중에 열 수 있어요.
• 인형들이 알려 주는 첫 게임과 더 부드러운 음악.""",
    "zh-Hans": """圣诞娃娃机来啦！
• 一台盖满白雪的机器和八只新玩偶：企鹅、驯鹿、雪人、姜饼、圣诞树、礼物、小精灵和圣诞老人。
• 圣诞倒数日历：十二月每天开一格，获得金币或圣诞玩偶。错过的格子之后也能打开。
• 由玩偶带你玩的第一局，还有更柔和的音乐。""",
    "zh-Hant": """聖誕娃娃機來啦！
• 一台蓋滿白雪的機台和八隻新玩偶：企鵝、馴鹿、雪人、薑餅、聖誕樹、禮物、小精靈和聖誕老人。
• 聖誕倒數月曆：十二月每天開一格，獲得金幣或聖誕玩偶。錯過的格子之後也能打開。
• 由玩偶帶你玩的第一局，還有更柔和的音樂。""",
    "ru": """Рождественский автомат уже здесь!
• Заснеженный автомат и восемь новых игрушек: пингвин, олень, снеговик, пряник, ёлочка, подарок, эльф и Дед Мороз.
• Адвент-календарь: каждый день декабря открывайте окошко и получайте монеты или рождественскую игрушку. Пропущенные окошки остаются доступными.
• Первая игра с подсказками от игрушек и более нежная музыка.""",
    "ar": """وصلت آلة عيد الميلاد!
• آلة مغطاة بالثلج وثماني دمى جديدة: بطريق، رنة، رجل ثلج، خبز الزنجبيل، شجرة الميلاد، هدية، قزم وبابا نويل.
• تقويم عيد الميلاد: خانة تفتحها كل يوم في ديسمبر لتحصل على عملات أو دمية عيد الميلاد. الخانات الفائتة تبقى متاحة.
• لعبة أولى ترشدك فيها الدمى، وموسيقى أكثر هدوءًا.""",
    "hi": """क्रिसमस मशीन आ गई है!
• बर्फ़ से ढकी मशीन और आठ नए खिलौने: पेंगुइन, रेनडियर, स्नोमैन, जिंजरब्रेड, क्रिसमस ट्री, तोहफ़ा, एल्फ़ और सांता।
• एडवेंट कैलेंडर: दिसंबर के हर दिन एक खाना खोलिए और सिक्के या क्रिसमस का खिलौना पाइए। छूटे हुए खाने बाद में भी खुलते हैं।
• खिलौनों के साथ सीखने वाला पहला खेल, और ज़्यादा मधुर संगीत।""",
    "id": """Mesin Natal sudah datang!
• Mesin bersalju dan delapan boneka baru: penguin, rusa kutub, manusia salju, kue jahe, pohon Natal, kado, kurcaci, dan Sinterklas.
• Kalender Adven: buka satu kotak setiap hari di bulan Desember untuk koin atau boneka Natal. Kotak yang terlewat tetap bisa dibuka.
• Permainan pertama yang dipandu para boneka, dan musik yang lebih lembut.""",
    "tr": """Noel makinesi geldi!
• Karla kaplı bir makine ve sekiz yeni peluş: penguen, ren geyiği, kardan adam, zencefilli kurabiye, Noel ağacı, hediye, elf ve Noel Baba.
• Advent takvimi: Aralık'ın her günü bir kutu aç, jeton ya da bir Noel peluşu kazan. Kaçırdığın kutular açık kalır.
• Peluşların yol gösterdiği bir ilk oyun ve daha yumuşak bir müzik.""",
}
# langue des nouveautés pour chaque code App Store Connect
NEWS_OF = {"fr-FR": "fr", "fr-CA": "fr", "en-US": "en", "en-GB": "en", "en-AU": "en", "en-CA": "en", "es-ES": "es", "es-MX": "es",
           "de-DE": "de", "it": "it", "pt-BR": "pt", "pt-PT": "pt", "ja": "ja", "ko": "ko", "zh-Hans": "zh-Hans", "zh-Hant": "zh-Hant",
           "ru": "ru", "ar-SA": "ar", "hi": "hi", "id": "id", "tr": "tr"}

# code App Store Connect : textes
LOCALES = {
    "fr-FR": FR, "fr-CA": FR,
    "en-US": EN, "en-GB": EN, "en-AU": EN, "en-CA": EN,
    "es-ES": ES, "es-MX": ES,
    "de-DE": DE, "it": IT, "pt-BR": PT, "pt-PT": PT,
    "ja": JA, "ko": KO, "zh-Hans": ZH_HANS, "zh-Hant": ZH_HANT,
    "ru": RU, "ar-SA": AR, "hi": HI, "id": ID, "tr": TR,
}

# La rubrique de la politique de confidentialité que la réponse à Apple cite mot pour mot (voir pince/tools/site.py).
FACE_POLICY = (
    "On devices with a TrueDepth camera, Peekaclaw uses Apple's ARKit face tracking for one purpose only: to know where your "
    "head is in front of the screen (left or right, higher or lower, and how far away), so that the 3D machine can be redrawn "
    "from your point of view. The app reads only the position of your head and eyes, frame by frame. It does not use your "
    "facial features, your expressions or a map of your face, and it cannot identify you. This position is used instantly, on "
    "your device, and then discarded: it is never stored, never sent off the device, never shared with us or with any third "
    "party, and never used for advertising, analytics or profiling. Nothing is retained, so there is nothing to delete."
)

REVIEW = (
    "RESPONSE TO GUIDELINE 2.1 (TrueDepth API)\n"
    "1. Information collected: none is collected. On devices with a TrueDepth camera the app runs ARKit face tracking and "
    "reads only the position of the user's head relative to the device (the midpoint between the two eyes of the face "
    "anchor: left/right, up/down, distance) and which way up the head is. It does not read expressions (blend shapes), face "
    "geometry or any image, and it cannot identify the user.\n"
    "2. Purpose, use, retention, deletion, storage: the head position has a single purpose, placing the virtual camera of "
    "the 3D scene so the claw machine is drawn from the player's point of view. Each value is used for the frame being "
    "drawn, then replaced in memory by the next one. It is never written to disk, logged or transmitted, and never used "
    "for advertising, analytics or profiling. Nothing is retained, so there is nothing to delete. The only related setting "
    "saved on the device is an optional screen calibration (three integers giving the orientation of the axes), which "
    "contains no face data.\n"
    "3. Third parties and storage: the data is not shared with anyone and is not stored anywhere. The app has no server, no "
    "account, no analytics and no advertising SDK; its only network use is Apple's StoreKit purchase.\n"
    "4. Privacy policy: https://foldly.netlify.app/peekaclaw/en/privacy.html, first section, \"Face data (TrueDepth "
    "camera)\", and the next section, \"The camera\".\n"
    "5. Quote from that section: \"" + FACE_POLICY + "\"\n\n"
    "ABOUT THE APP\n"
    "Peekaclaw is a claw-machine game drawn with head-coupled perspective: the 3D scene is redrawn as if the screen were a "
    "window. Without a TrueDepth camera, the front camera and the Vision framework are used the same way, on the device. If "
    "camera access is refused, the effect follows the tilt of the device and the game is fully playable.\n\n"
    "The app is free with no ads. In-game coins have no real-world value and cannot be bought one by one: every player gets "
    "free coins each day. There is a single optional in-app purchase, the Peekaclaw Pass (non-consumable, "
    "com.padelup.pince.pass): it refills coins without limit and turns the claw golden. It opens from the star \"Pass\" pill "
    "at the top right of the game screen, or from Settings > Peekaclaw Pass; Restore purchases is on the same card.\n\n"
    "This is not a gambling game: nothing won has any value, prizes are decided by aiming skill, and the purchase contains "
    "no random item."
)


def main():
    for code, m in LOCALES.items():
        assert len(m["name"]) <= 30, (code, "name", len(m["name"]))
        assert len(m["subtitle"]) <= 30, (code, "subtitle", len(m["subtitle"]))
        assert len(m["keywords"]) <= 100, (code, "keywords", len(m["keywords"]))
        assert len(m["promo"]) <= 170, (code, "promo", len(m["promo"]))
        assert len(m["description"]) <= 4000, (code, "description")
    assert len(REVIEW) <= 4000, len(REVIEW)
    for code in LOCALES:
        assert len(NEWS[NEWS_OF[code]]) <= 4000
    meta = {"support": SITE, "version": VERSION,
            "locales": {code: dict(m, whatsNew=NEWS[NEWS_OF[code]]) for code, m in LOCALES.items()}}
    with open(os.path.join(ROOT, "tools", "meta", "peekaclaw.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
        f.write("\n")
    listing = {code: {"name": m["name"], "subtitle": m["subtitle"], "promotionalText": m["promo"],
                      "keywords": m["keywords"], "description": m["description"]} for code, m in LOCALES.items()}
    listing["reviewNotes"] = REVIEW
    with open(os.path.join(ROOT, "pince", "store", "listing.json"), "w", encoding="utf-8") as f:
        json.dump(listing, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(len(LOCALES), "langues")


if __name__ == "__main__":
    main()
