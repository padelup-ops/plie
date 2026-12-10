"""La fiche App Store de ButterPanic (dossier noisette) : français, anglais, japonais, chinois simplifié et traditionnel.

Écrit `tools/meta/butterpanic.json` (lu par `tools/asc_meta.py`) et `noisette/store/listing.json` (les notes pour Apple,
lues par `clapet/tools/asc_release.py`). Vérifie les longueurs imposées par l'App Store.

python3 noisette/tools/listing.py
"""
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SITE = "https://foldly.netlify.app/butterpanic/"

FR = {
    "name": "ButterPanic : nappe la poêle",
    "subtitle": "Incline, fais fondre, nappe",
    "promo": "Ton téléphone devient une poêle. Incline-le : le beurre glisse, fond et nappe le fond. Douze poêles, quatre ingrédients, et un contre-la-montre avec classement mondial.",
    "keywords": "gyroscope,adresse,cuisine,beurre,incliner,arcade,chrono,classement,équilibre,chocolat,miel,réflexe",
    "description": """ButterPanic est un jeu d'adresse qui se joue en inclinant ton téléphone, comme une vraie poêle.

Une noisette de beurre attend au milieu. Penche l'appareil : elle glisse, fond et laisse un voile doré derrière elle. Ton but : napper tout le fond, jusqu'au dernier recoin, le plus vite possible. Trois étoiles si tu es rapide.

TOUT AU GYROSCOPE
• Aucun bouton pendant la partie : la poêle à l'écran suit ta main.
• Tu sens le beurre glisser grâce aux vibrations, et tu l'entends grésiller sur le feu.
• Choisis ta position de jeu : assis, debout ou allongé, « Recentrer » la prend comme repos.
• Pas envie de bouger ? Fais glisser ton doigt sur la poêle.

DOUZE POÊLES, DOUZE PIÈGES
La crêpière pour apprendre, puis le wok creux où le beurre retombe au centre, la poêle bombée où il file vers les bords, le gril à rainures, le moule à savarin et son trou, la tomate cerise qui roule et te bouscule, le réchaud bancal qui penche tout seul…

QUATRE INGRÉDIENTS
• Le beurre : l'équilibre parfait.
• Le miel : lent et collant, il s'étale large.
• Le chocolat : il fige dès qu'il s'arrête, il faut un coup sec pour le décoller.
• L'huile : elle file et rebondit partout.
Chaque ingrédient change la physique, et a sa propre série d'étoiles.

CONTRE LA MONTRE
Enchaîne les poêles sur un seul chrono, sans pause, et compare ton temps au monde entier dans le classement Game Center.

BONUS : LES CRÊPES SAUTÉES
Un coup de poignet vers le haut : la crêpe saute, se retourne, et tu dois la rattraper. Combien d'affilée ?

POUR TOUS LES ÉCRANS
iPhone, iPad et iPhone Duo. Sur un écran large, la poêle prend toute la hauteur et les commandes se rangent à côté.

GRATUIT, SANS PUBLICITÉ
Les quatre premières poêles au beurre et le premier contre-la-montre sont gratuits. Le Pass ButterPanic, un achat unique et facultatif, sans abonnement, débloque les douze poêles, les trois autres ingrédients et le grand contre-la-montre.

TA VIE PRIVÉE
Aucune donnée collectée, aucun compte, aucune publicité. Tes records restent sur ton appareil.""",
}

EN = {
    "name": "ButterPanic: Tilt the Pan",
    "subtitle": "Tilt, melt, coat it all",
    "promo": "Your phone becomes a pan. Tilt it: the butter slides, melts and coats the bottom. Twelve pans, four ingredients, and a time attack with a world ranking.",
    "keywords": "gyroscope,tilt,skill,cooking,butter,arcade,time attack,leaderboard,balance,chocolate,honey,reflex",
    "description": """ButterPanic is a skill game you play by tilting your phone, just like a real pan.

A knob of butter sits in the middle. Tip the device: it slides, melts and leaves a golden film behind it. Your goal: coat the whole bottom, down to the last corner, as fast as you can. Three stars if you are quick.

ALL GYROSCOPE
• No buttons while you play: the pan on screen follows your hand.
• You feel the butter slide through the haptics, and hear it sizzle over the flame.
• Play in any position: sitting, standing or lying down, "Recentre" takes it as rest.
• Do not feel like moving? Drag your finger on the pan.

TWELVE PANS, TWELVE TRICKS
The crêpe pan to learn, then the curved wok where butter slides back to the centre, the warped pan where it runs to the edges, the ridged grill, the ring mould and its hole, the cherry tomato that rolls and shoves you, the wobbly stove that leans on its own…

FOUR INGREDIENTS
• Butter: the perfect balance.
• Honey: slow and sticky, it spreads wide.
• Chocolate: it sets the moment it stops, and needs a sharp tilt to break free.
• Oil: it shoots off and bounces everywhere.
Each ingredient changes the physics and has its own set of stars.

TIME ATTACK
Chain the pans on a single clock, with no break, and compare your time with the whole world on the Game Center leaderboard.

BONUS: CRÊPE FLIP
A flick of the wrist upwards: the crêpe jumps, flips over, and you have to catch it. How many in a row?

FOR EVERY SCREEN
iPhone, iPad and iPhone Duo. On a wide screen the pan takes the full height and the controls sit beside it.

FREE, NO ADS
The first four pans with butter and the first time attack are free. The ButterPanic Pass, a single optional purchase with no subscription, unlocks all twelve pans, the three other ingredients and the long time attack.

YOUR PRIVACY
No data collected, no account, no ads. Your best times stay on your device.""",
}

JA = {
    "name": "ButterPanic：フライパンを傾けよう",
    "subtitle": "傾けて、溶かして、ぜんぶ塗ろう",
    "promo": "スマホがフライパンに。傾けるとバターがすべって溶け、底に広がります。12枚のフライパン、4つの食材、世界ランキング付きのタイムアタック、そしてクレープ返しのボーナス。",
    "keywords": "ジャイロ,傾ける,料理,バター,アーケード,タイムアタック,ランキング,バランス,チョコレート,はちみつ,クレープ,フライパン",
    "description": """ButterPanicは、スマホを本物のフライパンのように傾けて遊ぶアクションゲームです。

真ん中にバターがひとかけ。端末を傾けると、バターはすべって溶け、金色の膜を残していきます。目標は、フライパンの底をすみずみまで、できるだけ早く塗りつくすこと。速ければ星3つ。

ぜんぶジャイロで
• プレイ中にボタンはありません。画面のフライパンがあなたの手の動きについてきます。
• 振動でバターのすべりを感じ、火の上でジュージューいう音が聞こえます。
• 座っても、立っても、寝転んでも。「位置をリセット」でその姿勢が基準になります。
• 動かしたくないときは、指でフライパンをドラッグ。

12枚のフライパン、12の仕掛け
練習用のクレープパンから、バターが真ん中に戻る中華鍋、ふちへ流れるゆがんだフライパン、溝のあるグリルパン、穴のあいたリング型、転がってぶつかるミニトマト、勝手に傾くぐらつくコンロ…

4つの食材
• バター：ちょうどいいバランス。
• はちみつ：ゆっくり、ねっとり、広く伸びる。
• チョコレート：止まるとすぐ固まり、ぐいっと傾けないと動きません。
• オイル：勢いよく走って跳ね回る。
食材ごとに動きが変わり、それぞれに星があります。

タイムアタック
フライパンを休みなしで連続クリア。合計タイムをGame Centerのランキングで世界中のプレイヤーと競えます。

ボーナス：クレープ返し
手首を上にさっと振ると、クレープが跳ねてひっくり返ります。うまくキャッチできるかな？何回続けられる？

すべての画面に
iPhone、iPad、iPhone Duo。横長の画面ではフライパンが大きく表示され、操作は横に並びます。

無料、広告なし
最初の4枚のフライパン（バター）、最初のタイムアタック、クレープ返しは無料。ButterPanic パスは任意の一度きりの購入（サブスクなし）で、12枚すべてのフライパン、残り3つの食材、長いタイムアタックが解放されます。

プライバシー
データの収集なし、アカウントなし、広告なし。記録は端末の中だけに保存されます。""",
}

ZH_HANS = {
    "name": "ButterPanic：倾斜平底锅",
    "subtitle": "倾斜、融化、抹满整个锅",
    "promo": "手机变成平底锅。倾斜它，黄油就会滑动、融化并抹满锅底。十二口锅、四种食材、带世界排行榜的计时赛，还有抛可丽饼奖励关。",
    "keywords": "陀螺仪,倾斜,技巧,烹饪,黄油,街机,计时赛,排行榜,平衡,巧克力,蜂蜜,可丽饼,平底锅,重力感应",
    "description": """ButterPanic 是一款靠倾斜手机来玩的技巧游戏，就像端着一口真正的平底锅。

锅中间有一小块黄油。倾斜设备，它就会滑动、融化，并在身后留下一层金黄色的油膜。你的目标：用最快的速度把整个锅底抹满，一个角落都不落下。够快就能拿三颗星。

全靠陀螺仪
• 游戏过程中没有任何按钮：屏幕上的锅跟着你的手动。
• 通过震动感受黄油的滑动，还能听到它在火上滋滋作响。
• 坐着、站着、躺着都能玩：“重新校准”会把当前姿势当作水平。
• 不想动？用手指在锅上拖动也可以。

十二口锅，十二种机关
先用可丽饼锅练手，然后是黄油总会滑回中间的炒锅、黄油往边上跑的鼓起的平底锅、带凸纹的条纹煎锅、中间有洞的环形模具、滚来滚去撞你的小番茄、自己歪向一边的炉子……

四种食材
• 黄油：最均衡。
• 蜂蜜：又慢又黏，摊得很开。
• 巧克力：一停下就凝固，要用力一斜才能震开。
• 油：到处飞窜弹跳。
每种食材的物理手感都不同，并各有一套星星。

计时赛
连续完成多口锅，中途不停，只计一个总时间。在 Game Center 排行榜上和全世界比一比。

奖励关：抛可丽饼
手腕向上一抖：可丽饼飞起、翻面，你得把它接住。能连续接住多少次？

适配所有屏幕
iPhone、iPad 和 iPhone Duo。在宽屏上，锅占满整个高度，按钮排在旁边。

免费，无广告
前四口锅（黄油）、第一个计时赛和抛可丽饼完全免费。ButterPanic 通行证是一次性的可选购买，没有订阅，可解锁全部十二口锅、另外三种食材和长计时赛。

你的隐私
不收集任何数据，无需账号，没有广告。你的纪录只保存在设备上。""",
}

ZH_HANT = {
    "name": "ButterPanic：傾斜平底鍋",
    "subtitle": "傾斜、融化、抹滿整個鍋",
    "promo": "手機變成平底鍋。傾斜它，奶油就會滑動、融化並抹滿鍋底。十二口鍋、四種食材、附世界排行榜的計時賽，還有拋可麗餅獎勵關。",
    "keywords": "陀螺儀,傾斜,技巧,料理,奶油,街機,計時賽,排行榜,平衡,巧克力,蜂蜜,可麗餅,平底鍋,重力感應",
    "description": """ButterPanic 是一款靠傾斜手機來玩的技巧遊戲，就像端著一口真正的平底鍋。

鍋中間有一小塊奶油。傾斜裝置，它就會滑動、融化，並在身後留下一層金黃色的油膜。你的目標：用最快的速度把整個鍋底抹滿，一個角落都不放過。夠快就能拿三顆星。

全靠陀螺儀
• 遊戲過程中沒有任何按鈕：螢幕上的鍋跟著你的手動。
• 透過震動感受奶油的滑動，還能聽到它在火上滋滋作響。
• 坐著、站著、躺著都能玩：「重新校準」會把目前的姿勢當作水平。
• 不想動？用手指在鍋上拖動也可以。

十二口鍋，十二種機關
先用可麗餅鍋練手，然後是奶油總會滑回中間的炒鍋、奶油往邊上跑的鼓起的平底鍋、帶凸紋的條紋煎鍋、中間有洞的環形模具、滾來滾去撞你的小番茄、自己歪向一邊的爐子……

四種食材
• 奶油：最均衡。
• 蜂蜜：又慢又黏，攤得很開。
• 巧克力：一停下就凝固，要用力一斜才能震開。
• 油：到處飛竄彈跳。
每種食材的物理手感都不同，並各有一套星星。

計時賽
連續完成多口鍋，中途不停，只計一個總時間。在 Game Center 排行榜上和全世界比一比。

獎勵關：拋可麗餅
手腕向上一抖：可麗餅飛起、翻面，你得把它接住。能連續接住多少次？

適用所有螢幕
iPhone、iPad 和 iPhone Duo。在寬螢幕上，鍋佔滿整個高度，按鈕排在旁邊。

免費，無廣告
前四口鍋（奶油）、第一個計時賽和拋可麗餅完全免費。ButterPanic 通行證是一次性的選購項目，沒有訂閱，可解鎖全部十二口鍋、另外三種食材和長計時賽。

你的隱私
不蒐集任何資料，不需帳號，沒有廣告。你的紀錄只儲存在裝置上。""",
}

# code App Store Connect : textes
LOCALES = {
    "fr-FR": FR, "fr-CA": FR,
    "en-US": EN, "en-GB": EN, "en-AU": EN, "en-CA": EN,
    "ja": JA, "zh-Hans": ZH_HANS, "zh-Hant": ZH_HANT,
}

REVIEW = (
    "ButterPanic is a skill game. The device is the frying pan: tilting it makes a knob of butter slide, melt and coat the "
    "bottom of the pan; the level ends when the whole bottom is coated, and the time gives 1 to 3 stars.\n\n"
    "HOW TO PLAY DURING REVIEW: tap a pan on the menu, then \"Let's go!\". Tilt the device to move the butter. If the device "
    "cannot be tilted (on a desk, or in a simulator), drag a finger on the pan instead: it tilts that way. The game uses the "
    "device motion sensors (Core Motion) only; no permission prompt is shown and nothing is recorded or sent.\n\n"
    "The app is free with no ads. There is a single optional in-app purchase, the ButterPanic Pass (non-consumable, "
    "com.padelup.noisette.full). The first 4 pans with butter and the short time attack are free. Tapping a pan or an "
    "ingredient marked \"Pass\" on the menu, or the \"The Pass: unlock everything\" button under the pans, opens the purchase "
    "screen; \"Restore purchase\" is on the same screen. The Pass unlocks all 12 pans, the three other ingredients (honey, "
    "chocolate, oil) and the long time attack.\n\n"
    "BONUS MODE (\"Bonus: crêpe flip\" on the menu): a quick upward flick of the device makes the crêpe jump and flip; "
    "tilting brings it back over the pan. Without moving the device: swipe up on the screen to flip, drag to tilt.\n\n"
    "Game Center: the two time-attack modes post the total time, and the bonus mode posts its score, to three leaderboards "
    "(butterpanic.sprint, butterpanic.marathon and butterpanic.crepes). The app never shows a Game Center sign-in screen at launch; it appears only if the player taps a "
    "trophy button while signed out. The game is fully playable without Game Center."
)


def main():
    for code, m in LOCALES.items():
        assert len(m["name"]) <= 30, (code, "name", len(m["name"]))
        assert len(m["subtitle"]) <= 30, (code, "subtitle", len(m["subtitle"]))
        assert len(m["keywords"]) <= 100, (code, "keywords", len(m["keywords"]))
        assert len(m["promo"]) <= 170, (code, "promo", len(m["promo"]))
        assert len(m["description"]) <= 4000, (code, "description")
    assert len(REVIEW) <= 4000, len(REVIEW)
    meta = {"support": SITE, "locales": LOCALES}
    with open(os.path.join(ROOT, "tools", "meta", "butterpanic.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
        f.write("\n")
    listing = {code: {"name": m["name"], "subtitle": m["subtitle"], "promotionalText": m["promo"],
                      "keywords": m["keywords"], "description": m["description"]} for code, m in LOCALES.items()}
    listing["reviewNotes"] = REVIEW
    os.makedirs(os.path.join(ROOT, "noisette", "store"), exist_ok=True)
    with open(os.path.join(ROOT, "noisette", "store", "listing.json"), "w", encoding="utf-8") as f:
        json.dump(listing, f, ensure_ascii=False, indent=2)
        f.write("\n")
    for code in ("fr-FR", "en-US", "ja", "zh-Hans", "zh-Hant"):
        m = LOCALES[code]
        print(code, "nom", len(m["name"]), "sous-titre", len(m["subtitle"]), "mots-clés", len(m["keywords"]), "promo", len(m["promo"]), "description", len(m["description"]))
    print(len(LOCALES), "langues, notes pour Apple :", len(REVIEW), "caractères")


if __name__ == "__main__":
    main()
