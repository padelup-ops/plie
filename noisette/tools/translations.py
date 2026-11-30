"""BUTTERPANIC (dossier noisette) : les textes du jeu en japonais, chinois simplifié et chinois traditionnel.

Chaque entrée est rangée sous le texte anglais du code (voir strings.py) : (japonais, chinois simplifié, chinois traditionnel).
%@ marque une valeur glissée dans la phrase ; %1$@, %2$@ quand l'ordre change.

python3 noisette/tools/translations.py  -> noisette/Noisette/Strings.json
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Noisette", "Strings.json")

T = {
    # --- Menu
    "Tilt. Melt. Coat it all.": ("傾けて、溶かして、ぜんぶ塗ろう。", "倾斜、融化、抹满整个锅。", "傾斜、融化、抹滿整個鍋。"),
    "Tilt your phone like a pan. The ingredient slides, melts and coats the bottom. The faster you coat it all, the more stars you earn.":
        ("スマホをフライパンのように傾けよう。食材がすべって溶け、底に広がります。早くぜんぶ塗るほど、星がたくさんもらえます。",
         "把手机当平底锅来倾斜。食材会滑动、融化并抹满锅底。抹得越快，星星越多。",
         "把手機當平底鍋來傾斜。食材會滑動、融化並抹滿鍋底。抹得越快，星星越多。"),
    "Challenges": ("チャレンジ", "挑战", "挑戰"),
    "Time attack: %@, %@": ("タイムアタック：%@、%@", "计时赛：%@，%@", "計時賽：%@，%@"),
    "The rush": ("ラッシュアワー", "高峰时刻", "尖峰時刻"),
    "The full service": ("フルコース", "全套出餐", "全套出餐"),
    "%@ pans in a row": ("フライパン%@枚を連続で", "连续 %@ 口锅", "連續 %@ 口鍋"),
    " · Pass": (" · パス", " · 通行证", " · 通行證"),
    " · best %@ s": (" · ベスト %@ 秒", " · 最佳 %@ 秒", " · 最佳 %@ 秒"),
    "Ranking: %@": ("ランキング：%@", "排行榜：%@", "排行榜：%@"),
    "Sign in to Game Center in the Settings app to see the ranking.":
        ("ランキングを見るには、「設定」アプリでGame Centerにサインインしてください。", "请在“设置”App 中登录 Game Center 以查看排行榜。", "請在「設定」App 中登入 Game Center 以查看排行榜。"),
    "Bonus: crêpe flip": ("ボーナス：クレープ返し", "奖励关：抛可丽饼", "獎勵關：拋可麗餅"),
    "A flick of the wrist · best %@": ("手首をひと振り · ベスト %@", "手腕一抖 · 最佳 %@", "手腕一抖 · 最佳 %@"),
    "A flick of the wrist upwards, then catch it": ("手首を上に振って、キャッチしよう", "手腕向上一抖，再把它接住", "手腕向上一抖，再把它接住"),
    "Crêpe flip ranking": ("クレープ返しのランキング", "抛可丽饼排行榜", "拋可麗餅排行榜"),
    "%@, in the Pass": ("%@（パスで解放）", "%@，包含在通行证中", "%@，包含在通行證中"),
    "%@, %@ stars": ("%1$@、星%2$@個", "%1$@，%2$@ 颗星", "%1$@，%2$@ 顆星"),
    "Pan %@: %@, in the Pass": ("フライパン%1$@：%2$@（パスで解放）", "第 %1$@ 口锅：%2$@，包含在通行证中", "第 %1$@ 口鍋：%2$@，包含在通行證中"),
    "Pan %@: %@": ("フライパン%1$@：%2$@", "第 %1$@ 口锅：%2$@", "第 %1$@ 口鍋：%2$@"),
    "Pan %@, locked: finish the previous one": ("フライパン%@はロック中：前のフライパンをクリアしよう", "第 %@ 口锅未解锁：先完成上一口", "第 %@ 口鍋未解鎖：先完成上一口"),
    "The Pass: unlock everything": ("パス：すべてを解放", "通行证：解锁全部内容", "通行證：解鎖全部內容"),
    # --- Le Pass
    "Close": ("閉じる", "关闭", "關閉"),
    "The ButterPanic Pass": ("ButterPanic パス", "ButterPanic 通行证", "ButterPanic 通行證"),
    "One purchase, forever. No subscription, no ads.": ("一度の購入で、ずっと。サブスクなし、広告なし。", "一次购买，永久拥有。无订阅，无广告。", "一次購買，永久擁有。無訂閱，無廣告。"),
    "All %@ pans: wok, grill, ring mould, wobbly stove…": ("全%@枚のフライパン：中華鍋、グリル、リング型、ぐらつくコンロ…", "全部 %@ 口锅：炒锅、条纹煎锅、环形模具、歪斜的炉子……", "全部 %@ 口鍋：炒鍋、條紋煎鍋、環形模具、歪斜的爐子……"),
    "Honey, slow and sticky": ("はちみつ：ゆっくり、ねっとり", "蜂蜜：又慢又黏", "蜂蜜：又慢又黏"),
    "Chocolate, which sets as soon as it stops": ("チョコレート：止まるとすぐ固まる", "巧克力：一停下就凝固", "巧克力：一停下就凝固"),
    "Oil, which shoots off and bounces everywhere": ("オイル：勢いよく走って跳ね回る", "油：到处飞窜弹跳", "油：到處飛竄彈跳"),
    "The full service: all %@ pans in a row, with a world ranking": ("フルコース：全%@枚を連続で、世界ランキング付き", "全套出餐：连续 %@ 口锅，附带世界排行榜", "全套出餐：連續 %@ 口鍋，附帶世界排行榜"),
    "%@ stars to earn": ("集められる星は%@個", "共 %@ 颗星等你来拿", "共 %@ 顆星等你來拿"),
    "One moment…": ("少々お待ちください…", "请稍候……", "請稍候……"),
    "Unlock everything · %@": ("すべてを解放 · %@", "解锁全部内容 · %@", "解鎖全部內容 · %@"),
    "Restore purchase": ("購入を復元", "恢复购买", "恢復購買"),
    "Unlock everything": ("すべてを解放", "解锁全部内容", "解鎖全部內容"),
    "The App Store isn't answering. Try again in a moment.": ("App Storeに接続できません。しばらくしてからもう一度お試しください。", "App Store 没有响应，请稍后再试。", "App Store 沒有回應，請稍後再試。"),
    "Purchase waiting for approval.": ("購入は承認待ちです。", "购买正在等待批准。", "購買正在等待核准。"),
    "No purchase to restore.": ("復元できる購入はありません。", "没有可恢复的购买。", "沒有可恢復的購買。"),
    # --- Le jeu
    "The pan": ("フライパン", "平底锅", "平底鍋"),
    "Back to menu": ("メニューに戻る", "返回菜单", "返回選單"),
    "Restart": ("やり直す", "重新开始", "重新開始"),
    "Time: %@ seconds": ("タイム：%@秒", "用时：%@ 秒", "用時：%@ 秒"),
    "Pan %@ % coated": ("フライパンの%@%を塗りました", "锅底已抹 %@%", "鍋底已抹 %@%"),
    "%@ pans in a row, one clock. No break between pans!": ("フライパン%@枚を連続で、タイマーはひとつ。途中で休めません！", "连续 %@ 口锅，只计一个时间。中途不停！", "連續 %@ 口鍋，只計一個時間。中途不停！"),
    "Hold your phone the way you want to play: this position becomes “pan held flat”.":
        ("遊びたい姿勢でスマホを持ってください。その角度が「フライパンが水平」になります。", "按你想玩的姿势拿好手机：这个姿势就算作“锅端平了”。", "按你想玩的姿勢拿好手機：這個姿勢就算作「鍋端平了」。"),
    "No motion sensor here: drag your finger on the pan to tilt it.": ("モーションセンサーがありません。フライパンを指でドラッグして傾けてください。", "这里没有运动传感器：用手指在锅上拖动来倾斜它。", "這裡沒有動作感測器：用手指在鍋上拖動來傾斜它。"),
    "Let's go!": ("スタート！", "开始！", "開始！"),
    "Pan %@ of %@… ready?": ("フライパン %1$@／%2$@… 準備はいい？", "第 %1$@ 口锅，共 %2$@ 口……准备好了吗？", "第 %1$@ 口鍋，共 %2$@ 口……準備好了嗎？"),
    "Set! Give it a sharp tilt.": ("固まった！ぐいっと傾けよう。", "凝固了！用力一斜把它震开。", "凝固了！用力一斜把它震開。"),
    "Best: %@ s": ("ベスト：%@秒", "最佳：%@ 秒", "最佳：%@ 秒"),
    "First try": ("初挑戦", "首次挑战", "首次挑戰"),
    "Recentre": ("位置をリセット", "重新校准", "重新校準"),
    "Perfect coat!": ("完ぺきな仕上がり！", "抹得完美！", "抹得完美！"),
    "Nicely buttered!": ("いい塗り具合！", "抹得不错！", "抹得不錯！"),
    "Coated.": ("塗り終わり。", "抹好了。", "抹好了。"),
    "%@ of 3 stars": ("星3個中%@個", "3 颗星中的 %@ 颗", "3 顆星中的 %@ 顆"),
    "New best!": ("新記録！", "新纪录！", "新紀錄！"),
    "Again": ("もう一度", "再来一次", "再來一次"),
    "Next": ("次へ", "下一口", "下一口"),
    "Menu": ("メニュー", "菜单", "選單"),
    "%@: done!": ("%@：クリア！", "%@：完成！", "%@：完成！"),
    "Your best time ranks #%@ worldwide": ("あなたのベストタイムは世界%@位", "你的最佳时间排名世界第 %@", "你的最佳時間排名世界第 %@"),
    "World ranking": ("世界ランキング", "世界排行榜", "世界排行榜"),
    "Ranking": ("ランキング", "排行榜", "排行榜"),
    # --- Le bonus
    "The pan and its crêpe": ("フライパンとクレープ", "平底锅和可丽饼", "平底鍋和可麗餅"),
    "Crêpe flip": ("クレープ返し", "抛可丽饼", "拋可麗餅"),
    "Dead centre! +%@": ("ど真ん中！+%@", "正中央！+%@", "正中央！+%@"),
    "Double flip! +%@": ("2回転！+%@", "连翻两圈！+%@", "連翻兩圈！+%@"),
    "%@ points": ("%@ポイント", "%@ 分", "%@ 分"),
    "Best: %@": ("ベスト：%@", "最佳：%@", "最佳：%@"),
    "Flip the crêpe!": ("クレープをひっくり返そう！", "把可丽饼抛起来！", "把可麗餅拋起來！"),
    "A flick of the wrist upwards flips it. Then tilt the device to bring it back over the pan. A big flick: double flip.":
        ("手首を上にさっと振るとクレープが跳ねます。そのあと端末を傾けて、フライパンの上に戻しましょう。大きく振ると2回転。",
         "手腕向上一抖，可丽饼就会翻起来。然后倾斜设备，让它落回锅里。用力一抖：连翻两圈。",
         "手腕向上一抖，可麗餅就會翻起來。然後傾斜裝置，讓它落回鍋裡。用力一抖：連翻兩圈。"),
    "Swipe up on the screen to flip it, then drag your finger to tilt the pan.": ("画面を上にスワイプして跳ね上げ、指でドラッグしてフライパンを傾けます。", "在屏幕上向上轻扫把它抛起，再用手指拖动来倾斜平底锅。", "在螢幕上向上滑動把它拋起，再用手指拖動來傾斜平底鍋。"),
    "Hold your device firmly, with both hands if needed.": ("端末をしっかり持ってください。必要なら両手で。", "请拿稳设备，必要时用双手。", "請拿穩裝置，必要時用雙手。"),
    "Missed!": ("落とした！", "没接住！", "沒接住！"),
    "Your best ranks #%@ worldwide": ("あなたのベストは世界%@位", "你的最佳成绩排名世界第 %@", "你的最佳成績排名世界第 %@"),
    # --- Les poêles
    "The crêpe pan": ("クレープパン", "可丽饼锅", "可麗餅鍋"),
    "Tilt your phone: the butter slides and melts. Coat the whole pan!": ("スマホを傾けると、バターがすべって溶けます。フライパン全体に塗ろう！", "倾斜手机：黄油会滑动并融化。把整个锅抹满！", "傾斜手機：奶油會滑動並融化。把整個鍋抹滿！"),
    "The fish pan": ("魚用フライパン", "煎鱼锅", "煎魚鍋"),
    "The butter shrinks as it melts: do the wide areas first.": ("バターは溶けるほど小さくなります。広いところから先に。", "黄油越融越小：先抹大片的地方。", "奶油越融越小：先抹大片的地方。"),
    "The griddle": ("鉄板", "铁板", "鐵板"),
    "Corners take care: hug the edges.": ("角はていねいに。ふちに沿って進もう。", "角落要用心：贴着边走。", "角落要用心：貼著邊走。"),
    "The wok": ("中華鍋", "炒锅", "炒鍋"),
    "The bottom is curved: the butter always slides back to the centre.": ("底が丸いので、バターはいつも真ん中に戻ってきます。", "锅底是凹的：黄油总会滑回中间。", "鍋底是凹的：奶油總會滑回中間。"),
    "The grill pan": ("グリルパン", "条纹煎锅", "條紋煎鍋"),
    "The ridges slow the butter crosswise. Follow them!": ("溝を横切るとバターが遅くなります。溝に沿って進もう！", "横着过凸纹，黄油会变慢。顺着纹路走！", "橫著過凸紋，奶油會變慢。順著紋路走！"),
    "The ring mould": ("リング型", "环形模具", "環形模具"),
    "A hole in the middle: go around it.": ("真ん中に穴があります。ぐるっと回ろう。", "中间有个洞：绕着它走。", "中間有個洞：繞著它走。"),
    "The warped pan": ("ゆがんだフライパン", "鼓起的平底锅", "鼓起的平底鍋"),
    "This pan got too hot: the middle bulges and the butter runs to the edges.": ("熱しすぎたフライパン。真ん中がふくらんで、バターはふちへ流れます。", "这口锅烧得太热：中间鼓了起来，黄油会往边上跑。", "這口鍋燒得太熱：中間鼓了起來，奶油會往邊上跑。"),
    "The cherry tomato": ("ミニトマト", "小番茄", "小番茄"),
    "A cherry tomato rolls around the pan and shoves your butter.": ("ミニトマトがフライパンの中を転がって、バターを押しのけます。", "一颗小番茄在锅里滚来滚去，把你的黄油撞开。", "一顆小番茄在鍋裡滾來滾去，把你的奶油撞開。"),
    "Three garlic cloves": ("にんにく3かけ", "三瓣大蒜", "三瓣大蒜"),
    "Three garlic cloves bounce the butter around.": ("にんにく3かけがバターをはじき返します。", "三瓣大蒜会把黄油弹来弹去。", "三瓣大蒜會把奶油彈來彈去。"),
    "The wobbly stove": ("ぐらつくコンロ", "歪斜的炉子", "歪斜的爐子"),
    "The stove leans: keep correcting.": ("コンロが傾いています。ずっと調整し続けよう。", "炉子是歪的：要一直修正方向。", "爐子是歪的：要一直修正方向。"),
    "The hatch": ("通り抜け", "狭缝", "狹縫"),
    "Lemon slices split the pan in two. Slip through the middle.": ("レモンの輪切りがフライパンを2つに分けています。真ん中を通り抜けよう。", "柠檬片把锅分成两半。从中间穿过去。", "檸檬片把鍋分成兩半。從中間穿過去。"),
    "The big mess": ("大さわぎ", "大乱炖", "大亂燉"),
    "Everything at once. Good luck, chef!": ("ぜんぶ一度に。シェフ、がんばって！", "所有机关一起上。祝你好运，主厨！", "所有機關一起上。祝你好運，主廚！"),
    # --- Les ingrédients
    "Butter": ("バター", "黄油", "奶油"),
    "Honey": ("はちみつ", "蜂蜜", "蜂蜜"),
    "Honey is slow and sticky: it barely bounces and spreads wide.": ("はちみつはゆっくりでねっとり。ほとんど跳ねず、広く伸びます。", "蜂蜜又慢又黏：几乎不弹，摊得很开。", "蜂蜜又慢又黏：幾乎不彈，攤得很開。"),
    "Chocolate": ("チョコレート", "巧克力", "巧克力"),
    "Chocolate sets as soon as it stops: a sharp tilt gets it moving again.": ("チョコレートは止まるとすぐ固まります。ぐいっと傾ければまた動きます。", "巧克力一停下就凝固：用力一斜才能让它再动起来。", "巧克力一停下就凝固：用力一斜才能讓它再動起來。"),
    "Oil": ("オイル", "油", "油"),
    "Oil shoots off and bounces everywhere: tiny moves only.": ("オイルは勢いよく走って跳ね回ります。動きはほんの少しだけ。", "油到处飞窜弹跳：动作一定要很小。", "油到處飛竄彈跳：動作一定要很小。"),
    # --- Réglage du sens du capteur (écran intérieur de l'iPhone Duo)
    "Open-screen setup": ("開いた画面の設定", "展开屏幕设置", "展開螢幕設定"),
    "Tilt your phone to the right, as if to slide the butter that way.":
        ("スマホを右に傾けてください。バターを右にすべらせるように。", "把手机向右倾斜，就像要让黄油滑向右边一样。", "把手機向右傾斜，就像要讓奶油滑向右邊一樣。"),
    "You only do this once: the game then knows which way to read your moves on this screen.":
        ("一度だけでOK。この画面での動きの向きをゲームが覚えます。", "只需设置一次：之后游戏就知道在这块屏幕上如何读取你的动作方向。", "只需設定一次：之後遊戲就知道在這塊螢幕上如何讀取你的動作方向。"),
    "Later": ("あとで", "以后再说", "稍後再說"),
    "Butter going the wrong way? Fix the direction": ("バターが変な方向に動く？向きを直す", "黄油滑的方向不对？校正方向", "奶油滑的方向不對？校正方向"),
}


def main():
    table = {en: {"ja": ja, "zh-Hans": hans, "zh-Hant": hant} for en, (ja, hans, hant) in T.items()}
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(table, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write("\n")
    print(len(table), "textes écrits dans", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
