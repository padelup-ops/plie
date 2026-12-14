"""Le site de Peekaclaw (accueil + assistance, confidentialité), en français, en anglais et en coréen.

python3 pince/tools/site.py  -> clapet/tools/site/peekaclaw/{fr,en,ko}/index.html et privacy.html
Une seule feuille de style, écrite dans chaque page : ni police ni script venus d'ailleurs.
"""
import os, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.join(HERE, "..", "..", "clapet", "tools", "site", "peekaclaw")
ICON = os.path.join(HERE, "..", "Pince", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
HERO = os.path.join(HERE, "..", "store", "site-hero.jpg")
MAIL = "hfreecsapple@gmail.com"
UPDATED = {"fr": "3 décembre 2026", "en": "December 3, 2026", "ko": "2026년 12월 3일"}
NAMES = {"fr": "Français", "en": "English", "ko": "한국어"}
STORE = {"fr": "https://apps.apple.com/fr/app/id6840329961", "en": "https://apps.apple.com/app/id6840329961",
         "ko": "https://apps.apple.com/kr/app/id6840329961"}

CSS = """
:root{--cream:#FFF6EC;--rose:#E8558C;--pink:#FFD6E4;--plum:#4A2C4F;--mint:#8FD9C4;--gold:#FFB02E}
*{box-sizing:border-box}
body{margin:0;background:var(--cream);color:var(--plum);font:17px/1.6 ui-rounded,"SF Pro Rounded","Hiragino Maru Gothic ProN","Nunito",system-ui,sans-serif}
a{color:var(--rose)}
.wrap{max-width:860px;margin:0 auto;padding:0 20px}
header{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:8px 12px;padding:18px 0}
.brand{display:flex;align-items:center;gap:10px;font-weight:800;font-size:20px;color:var(--plum);text-decoration:none}
.brand img{border-radius:22%}
nav{display:flex;flex-wrap:wrap;gap:4px 16px}
nav a{font-weight:700;text-decoration:none}
.hero{background:linear-gradient(180deg,var(--pink),#FFE9C9);border-radius:32px;padding:38px 26px;text-align:center;margin:8px 0 34px}
.hero img.shot{display:block;max-width:100%;width:520px;margin:26px auto 0;border-radius:24px;box-shadow:0 14px 40px rgba(74,44,79,.22)}
h1{font-size:clamp(30px,6vw,46px);line-height:1.1;margin:0 0 12px;color:var(--rose)}
h2{font-size:24px;margin:36px 0 8px}
.lede{font-size:19px;max-width:620px;margin:0 auto}
.pill{display:inline-block;margin-top:20px;background:var(--rose);color:#fff;font-weight:800;padding:12px 26px;border-radius:999px;text-decoration:none}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:16px;margin:20px 0}
.card{background:#fff;border-radius:22px;padding:18px 20px;box-shadow:0 4px 0 rgba(74,44,79,.08)}
.card b{display:block;font-size:18px;margin-bottom:4px}
details{background:#fff;border-radius:18px;padding:14px 18px;margin:10px 0;box-shadow:0 4px 0 rgba(74,44,79,.08)}
summary{font-weight:800;cursor:pointer}
footer{margin:48px 0 30px;padding-top:18px;border-top:2px dashed var(--pink);font-size:15px;display:flex;flex-wrap:wrap;gap:8px 18px;justify-content:space-between}
.page{max-width:680px}
:lang(ko){word-break:keep-all}
"""

T = {
    "fr": dict(
        privacy="Confidentialité", support="Assistance",
        title="Peekaclaw : la machine à pince en relief",
        desc="Peekaclaw est une machine à pince en relief : bouge la tête, l'écran devient une vitrine. 23 doudous à attraper, dont huit à Noël, sur iPhone, iPad et iPhone Duo.",
        h1="La machine à pince en relief",
        lede="Bouge la tête : l'écran devient une vitrine. Regarde derrière la vitre, vise juste et attrape 23 doudous, du plus courant au légendaire. Huit d'entre eux ne sortent qu'à Noël.",
        cta="Gratuit sur l'App Store",
        cards=[("Un vrai relief", "La caméra avant repère ta tête et l'image se redessine comme si l'écran était une vitre. Sans lunettes."),
               ("Comme une vraie machine", "Une pièce dans la fente, trois essais, une pince à trois griffes qui se balance au bout de son câble."),
               ("23 doudous", "Quinze toute l'année : des courants, des rares et des légendaires, plus lourds et plus difficiles à attraper. Huit de plus pendant les fêtes, dans la machine de Noël, du 25 novembre au 6 janvier."),
               ("Pensé pour l'iPhone Duo", "Ouvert, c'est la plus grande vitrine. À moitié plié, la machine se dresse et les commandes restent sous tes doigts.")],
        faq_h="Assistance",
        faq=[("L'image ne suit pas ma tête.", "Place-toi face à l'écran, dans la lumière, et vérifie que la caméra est autorisée dans Réglages > Peekaclaw. Dans le jeu, Réglages > « Régler le relief pour cet écran » recale le suivi en trois poses. Le bouton Recentrer remet la vue en face."),
             ("Puis-je jouer sans la caméra ?", "Oui. Si tu refuses la caméra, le relief suit l'inclinaison de l'appareil. Tu peux aussi le couper dans Réglages > Relief."),
             ("Comment avoir des pièces ?", "Chaque doudou attrapé rapporte des pièces, et un cadeau t'attend chaque jour quand la bourse est vide. Le Pass Peekaclaw (un seul achat, sans abonnement) donne des pièces à volonté et la pince dorée."),
             ("J'ai changé d'appareil : où est mon Pass ?", "Ouvre la carte du Pass (la pastille étoilée en haut du jeu, ou Réglages > Pass Peekaclaw) et touche « Restaurer mes achats »."),
             ("C'est trop difficile.", "Bouge la tête pour vérifier que la pince est bien au-dessus du doudou, de côté comme de face. Réglages > Mode facile rend les prises plus tolérantes.")],
        contact="Une question, un souci ? Écris-nous :",
        p_title="Peekaclaw : confidentialité",
        p_short="Peekaclaw ne collecte aucune donnée. Pas de compte, pas de publicité, pas de statistiques, aucun service tiers.",
        p=[("Données du visage (caméra TrueDepth)", "Sur les appareils équipés d'une caméra TrueDepth, Peekaclaw utilise le suivi du visage d'ARKit, fourni par Apple, dans un seul but : savoir où se trouve ta tête devant l'écran (à gauche ou à droite, plus haut ou plus bas, et à quelle distance), pour redessiner la machine en relief depuis ton point de vue. L'app lit uniquement la position de ta tête et de tes yeux, image après image. Elle n'utilise ni les traits de ton visage, ni tes expressions, ni une carte de ton visage, et elle ne peut pas t'identifier. Cette position sert à l'instant, sur ton appareil, puis elle est oubliée : elle n'est jamais enregistrée, jamais envoyée hors de l'appareil, jamais partagée avec nous ni avec un tiers, et jamais utilisée pour de la publicité, des statistiques ou du profilage. Rien n'est conservé : il n'y a donc rien à supprimer. Le seul réglage que l'app garde est le calage facultatif de l'écran (où sont la gauche, la droite, le haut et le bas pour ton écran), qui ne contient aucune donnée de visage. Sur les appareils sans TrueDepth, la caméra avant et l'outil Vision d'Apple servent de la même façon, avec les mêmes règles."),
           ("La caméra", "La caméra avant sert uniquement à repérer la position de ta tête, pour dessiner la machine en relief. Le calcul se fait sur ton appareil, à chaque image, avec les outils d'Apple (ARKit et Vision). Aucune image et aucune donnée de visage ne sont enregistrées ni envoyées, à nous ou à qui que ce soit. Tu peux refuser la caméra : le relief suit alors l'inclinaison de l'appareil."),
           ("Sur ton appareil", "Tes pièces, tes doudous et tes réglages restent sur ton appareil. Ils n'en sortent jamais."),
           ("Achat", "L'achat du Pass Peekaclaw est géré par Apple. Nous ne recevons aucune information de paiement."),
           ("Enfants", "Le jeu ne demande aucune information personnelle et ne contient ni publicité ni lien vers des réseaux sociaux."),
           ("Ce site", "Ce site n'utilise ni cookies ni traceurs.")],
        contact_h="Contact", updated="Mis à jour le", made="Fait pour l'iPhone Duo. © 2026"),
    "en": dict(
        privacy="Privacy", support="Support",
        title="Peekaclaw: the claw machine in real 3D",
        desc="Peekaclaw is a claw machine with real depth: move your head and the screen becomes a window. 23 plushies to grab, eight of them at Christmas, on iPhone, iPad and iPhone Duo.",
        h1="The claw machine in real 3D",
        lede="Move your head and the screen becomes a window. Peek behind the glass, aim true and grab 23 plushies, from common to legendary. Eight of them only come out at Christmas.",
        cta="Free on the App Store",
        cards=[("Real depth", "The front camera finds your head and the picture is redrawn as if the screen were a pane of glass. No glasses needed."),
               ("Like a real machine", "A coin in the slot, three tries, a three-prong claw that swings on its cable."),
               ("23 plushies", "Fifteen all year round: common, rare and legendary ones, heavier and harder to grab. Eight more over the holidays, in the Christmas machine, from November 25 to January 6."),
               ("Made for iPhone Duo", "Unfolded, it is the biggest window. Half folded, the machine stands up and the controls stay under your fingers.")],
        faq_h="Support",
        faq=[("The picture does not follow my head.", "Sit facing the screen, in good light, and check that the camera is allowed in Settings > Peekaclaw. In the game, Settings > “Tune the 3D effect for this screen” recalibrates tracking in three poses. The Recenter button brings the view back to the front."),
             ("Can I play without the camera?", "Yes. If you refuse the camera, the effect follows the tilt of the device. You can also turn it off in Settings > 3D effect."),
             ("How do I get coins?", "Every plushie you grab pays coins, and a gift is waiting each day when you run out. The Peekaclaw Pass (one purchase, no subscription) gives unlimited coins and the golden claw."),
             ("I changed device: where is my Pass?", "Open the Pass card (the star pill at the top of the game, or Settings > Peekaclaw Pass) and tap “Restore purchases”."),
             ("It is too hard.", "Move your head to check that the claw is right above the plushie, from the side as well as from the front. Settings > Easy mode makes grabs more forgiving.")],
        contact="A question or a problem? Write to us:",
        p_title="Peekaclaw: privacy",
        p_short="Peekaclaw collects no data. No account, no ads, no analytics, no third-party service.",
        p=[("Face data (TrueDepth camera)", "On devices with a TrueDepth camera, Peekaclaw uses Apple's ARKit face tracking for one purpose only: to know where your head is in front of the screen (left or right, higher or lower, and how far away), so that the 3D machine can be redrawn from your point of view. The app reads only the position of your head and eyes, frame by frame. It does not use your facial features, your expressions or a map of your face, and it cannot identify you. This position is used instantly, on your device, and then discarded: it is never stored, never sent off the device, never shared with us or with any third party, and never used for advertising, analytics or profiling. Nothing is retained, so there is nothing to delete. The only setting the app keeps is the optional screen calibration (which way is left, right, up and down for your screen), which contains no face data. On devices without TrueDepth, the front camera and Apple's Vision framework are used in the same way, under the same rules."),
           ("The camera", "The front camera is only used to find the position of your head, so the machine can be drawn with depth. The computation happens on your device, frame by frame, with Apple's own tools (ARKit and Vision). No image and no face data are stored or sent, to us or to anyone. You can refuse the camera: the effect then follows the tilt of the device."),
           ("On your device", "Your coins, plushies and settings stay on your device. They never leave it."),
           ("Purchase", "The Peekaclaw Pass purchase is handled by Apple. We receive no payment information."),
           ("Children", "The game asks for no personal information and contains no ads and no links to social networks."),
           ("This site", "This site uses no cookies and no trackers.")],
        contact_h="Contact", updated="Updated", made="Made for iPhone Duo. © 2026"),
    "ko": dict(
        privacy="개인정보", support="지원",
        title="Peekaclaw: 진짜 3D 인형뽑기",
        desc="Peekaclaw는 진짜 깊이가 느껴지는 인형뽑기입니다. 머리를 움직이면 화면이 유리창이 돼요. iPhone, iPad, iPhone Duo에서 인형 23종을 뽑아 보세요. 그중 8종은 크리스마스에만 나와요.",
        h1="진짜 3D 인형뽑기",
        lede="머리를 움직이면 화면이 진열장이 됩니다. 유리 너머를 들여다보고 잘 조준해서 일반부터 전설까지 인형 23종을 뽑아 보세요. 그중 8종은 크리스마스에만 나와요.",
        cta="App Store에서 무료",
        cards=[("진짜 깊이", "전면 카메라가 머리 위치를 찾고, 화면이 유리창인 것처럼 그림을 다시 그립니다. 안경은 필요 없어요."),
               ("진짜 기계처럼", "투입구에 동전 하나, 세 번의 기회, 줄 끝에서 흔들리는 세 발 집게."),
               ("인형 23종", "15종은 일 년 내내 만날 수 있어요. 일반, 희귀, 전설 인형이 있고, 귀할수록 무겁고 뽑기 어려워요. 나머지 8종은 11월 25일부터 1월 6일까지 크리스마스 기계에 나와요."),
               ("iPhone Duo를 위해", "펼치면 가장 큰 진열장이 됩니다. 반쯤 접으면 기계가 세워지고 조작부는 손끝에 남아요.")],
        faq_h="지원",
        faq=[("화면이 머리를 따라오지 않아요.", "밝은 곳에서 화면을 마주 보고 앉은 뒤, 설정 > Peekaclaw에서 카메라가 허용되어 있는지 확인하세요. 게임 안에서는 설정 > ‘이 화면에 맞게 3D 효과 조정’으로 세 가지 자세를 따라 하며 추적을 다시 맞출 수 있어요. ‘가운데로’ 버튼은 시점을 정면으로 되돌립니다."),
             ("카메라 없이도 할 수 있나요?", "네. 카메라를 허용하지 않으면 3D 효과가 기기 기울기를 따라 움직여요. 설정 > 3D 효과에서 끌 수도 있습니다."),
             ("동전은 어떻게 얻나요?", "인형을 뽑을 때마다 동전을 받고, 동전이 떨어지면 매일 선물이 기다리고 있어요. Peekaclaw 패스(한 번만 결제, 구독 없음)를 구매하면 동전이 무제한이 되고 황금 집게가 열립니다."),
             ("기기를 바꿨어요. 패스는 어디에 있나요?", "패스 카드(게임 위쪽의 별 모양 버튼 또는 설정 > Peekaclaw 패스)를 열고 ‘구매 복원’을 누르세요."),
             ("너무 어려워요.", "머리를 움직여 집게가 인형 바로 위에 있는지 정면뿐 아니라 옆에서도 확인하세요. 설정 > 쉬운 모드를 켜면 더 쉽게 잡을 수 있어요.")],
        contact="궁금한 점이나 문제가 있나요? 메일을 보내 주세요:",
        p_title="Peekaclaw: 개인정보 처리방침",
        p_short="Peekaclaw는 어떤 데이터도 수집하지 않습니다. 계정도, 광고도, 통계도, 제3자 서비스도 없습니다.",
        p=[("얼굴 데이터(TrueDepth 카메라)", "TrueDepth 카메라가 있는 기기에서 Peekaclaw는 Apple의 ARKit 얼굴 추적을 단 하나의 목적으로만 사용합니다. 머리가 화면 앞 어디에 있는지(왼쪽인지 오른쪽인지, 높은지 낮은지, 얼마나 떨어져 있는지) 알아내어 사용자의 시점에서 3D 기계를 다시 그리기 위해서입니다. 앱은 매 프레임 머리와 눈의 위치만 읽습니다. 얼굴 생김새, 표정, 얼굴 지도는 사용하지 않으며 사용자를 식별할 수 없습니다. 이 위치는 기기 안에서 즉시 사용된 뒤 버려집니다. 저장되지 않고, 기기 밖으로 전송되지 않으며, 저희나 제3자와 공유되지 않고, 광고, 통계, 프로파일링에 쓰이지 않습니다. 보관되는 것이 없으므로 삭제할 것도 없습니다. 앱이 보관하는 유일한 설정은 선택 사항인 화면 보정(이 화면에서 왼쪽, 오른쪽, 위, 아래가 어느 방향인지)이며, 여기에는 얼굴 데이터가 들어 있지 않습니다. TrueDepth가 없는 기기에서는 전면 카메라와 Apple의 Vision 프레임워크를 같은 방식으로, 같은 규칙에 따라 사용합니다."),
           ("카메라", "전면 카메라는 기계를 입체로 그리기 위해 머리 위치를 찾는 데만 쓰입니다. 계산은 Apple의 도구(ARKit과 Vision)로 기기 안에서 매 프레임 이루어집니다. 어떤 영상도, 어떤 얼굴 데이터도 저장되거나 저희 또는 다른 누구에게 전송되지 않습니다. 카메라를 허용하지 않아도 됩니다. 그러면 3D 효과가 기기 기울기를 따라 움직입니다."),
           ("기기 안에", "동전, 인형, 설정은 기기 안에만 남습니다. 기기 밖으로 나가지 않습니다."),
           ("구매", "Peekaclaw 패스 구매는 Apple이 처리합니다. 저희는 결제 정보를 받지 않습니다."),
           ("어린이", "게임은 개인정보를 요구하지 않으며 광고나 소셜 네트워크 링크가 없습니다."),
           ("이 사이트", "이 사이트는 쿠키나 추적기를 사용하지 않습니다.")],
        contact_h="문의", updated="업데이트:", made="iPhone Duo를 위해 만들었습니다. © 2026"),
}


def head(t, lang, title, privacy=False):
    page = "privacy.html" if privacy else ""
    others = [l for l in T if l != lang]
    alternates = "\n".join(f'<link rel="alternate" hreflang="{l}" href="../{l}/{page}">' for l in others)
    langs = "".join(f'<a href="../{l}/{page}" lang="{l}">{NAMES[l]}</a>' for l in others)
    return f"""<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title>
<meta name="description" content="{t['p_short'] if privacy else t['desc']}">
<meta name="theme-color" content="#FFD6E4">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{t['p_short'] if privacy else t['desc']}">
<meta property="og:image" content="https://foldly.netlify.app/peekaclaw/icon.png">
<link rel="icon" href="../icon.png">
<link rel="apple-touch-icon" href="../icon.png">
{alternates}
<style>{CSS}</style>
</head>
<body>
<div class="wrap">
<header>
  <a class="brand" href="./"><img src="../icon.png" alt="" width="40" height="40">Peekaclaw</a>
  <nav><a href="./#support">{t['support']}</a><a href="privacy.html">{t['privacy']}</a>{langs}</nav>
</header>
"""


def foot(t, lang):
    return f"""<footer>
  <span>{t['made']}</span>
  <span><a href="./#support">{t['support']}</a> · <a href="privacy.html">{t['privacy']}</a> · <a href="mailto:{MAIL}">{MAIL}</a></span>
</footer>
</div>
</body>
</html>
"""


def home(lang):
    t = T[lang]
    cards = "\n".join(f'  <div class="card"><b>{a}</b>{b}</div>' for a, b in t["cards"])
    faq = "\n".join(f"<details><summary>{q}</summary><p>{a}</p></details>" for q, a in t["faq"])
    shot = '\n  <img class="shot" src="../hero.jpg" alt="">' if os.path.exists(HERO) else ""
    return head(t, lang, t["title"]) + f"""<main>
<section class="hero">
  <h1>{t['h1']}</h1>
  <p class="lede">{t['lede']}</p>
  <a class="pill" href="{STORE[lang]}">{t['cta']}</a>{shot}
</section>
<div class="grid">
{cards}
</div>
<h2 id="support">{t['faq_h']}</h2>
{faq}
<p>{t['contact']} <a href="mailto:{MAIL}">{MAIL}</a></p>
</main>
""" + foot(t, lang)


def privacy(lang):
    t = T[lang]
    body = "\n".join(f"<h2>{a}</h2>\n<p>{b}</p>" for a, b in t["p"])
    return head(t, lang, t["p_title"], privacy=True) + f"""<main class="page">
<h1>{t['privacy']}</h1>
<p class="lede" style="margin:0">{t['p_short']}</p>
{body}
<h2>{t['contact_h']}</h2>
<p><a href="mailto:{MAIL}">{MAIL}</a></p>
<p style="margin-top:36px">{t['updated']} {UPDATED[lang]}.</p>
</main>
""" + foot(t, lang)


def main():
    for lang in T:
        os.makedirs(os.path.join(SITE, lang), exist_ok=True)
        open(os.path.join(SITE, lang, "index.html"), "w", encoding="utf-8").write(home(lang))
        open(os.path.join(SITE, lang, "privacy.html"), "w", encoding="utf-8").write(privacy(lang))
    open(os.path.join(SITE, "index.html"), "w", encoding="utf-8").write(
        '<!doctype html><meta charset="utf-8"><title>Peekaclaw</title>'
        '<script>var l=(navigator.language||"en").slice(0,2);location.replace(l=="fr"?"fr/":l=="ko"?"ko/":"en/")</script><a href="en/">Peekaclaw</a>')
    shutil.copyfile(ICON, os.path.join(SITE, "icon.png"))
    if os.path.exists(HERO):
        shutil.copyfile(HERO, os.path.join(SITE, "hero.jpg"))
    print("site écrit dans", os.path.normpath(SITE))


if __name__ == "__main__":
    main()
