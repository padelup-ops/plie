import Foundation

/// The app's words beside `Copy`: the site's headlines and Foldpad Pro, in the same 11 languages.
struct Words {
    let forDevice: String
    let support: String
    let hero: String
    let proBig: String
    let proList: [String]
    let proWide: String
    let proWideNote: String
    let proBefore: String
    let proAfter: String
    let proBuy: String
    let proRestore: String
    let proTerms: String
    let proDone: String
    let proDoneNote: String
    let notFound: String
    let offline: String
    let pagesTitle: String
    let pagesBig: String

    static var current: Words {
        let tag = (Locale.preferredLanguages.first ?? "en").lowercased()
        if tag.hasPrefix("zh") {
            let traditional = tag.contains("hant") || tag.hasSuffix("-tw") || tag.hasSuffix("-hk") || tag.hasSuffix("-mo")
            return traditional ? zhHant : zhHans
        }
        return all[String(tag.prefix(2))] ?? en
    }

    static let all: [String: Words] = ["en": en, "fr": fr, "de": de, "es": es, "it": it, "nl": nl, "pt": pt, "ja": ja, "ko": ko]

    static let en = Words(
        forDevice: "For iPhone Duo",
        support: "Help",
        hero: "A *trackpad* and a cursor, in the fold of your screen.",
        proBig: "The trackpad is *free*. Pro adds the rest, once.",
        proList: ["Full width on the front screen of iPhone Duo: pages to the edge of the glass", "Tabs and search, right in the trackpad", "Full-width keyboard on the lower screen", "Fine settings: scrolling, momentum, delays", "Pointer size and color", "Drag and drop, three-finger drag, middle click"],
        proWide: "Pages that use the *whole* front screen.",
        proWideNote: "On iPhone Duo, folded, Safari keeps a column for its buttons and lays pages out beside it. With Pro, pictures, headers and colours reach the edge of the glass, and what you read or tap still ends before the buttons.",
        proBefore: "Safari alone",
        proAfter: "With Foldpad Pro",
        proBuy: "Unlock Foldpad Pro",
        proRestore: "Restore purchases",
        proTerms: "One purchase · no subscription",
        proDone: "Foldpad Pro is *unlocked*. Thank you.",
        proDoneNote: "In Safari, it turns on from the next page you open.",
        notFound: "No purchase found for this Apple Account.",
        offline: "The App Store isn’t answering. Try again in a moment.",
        pagesTitle: "Your pages",
        pagesBig: "Nothing leaves the *device*.")

    static let fr = Words(
        forDevice: "Pour iPhone Duo",
        support: "Assistance",
        hero: "Un pavé *tactile*, dans le pli de votre écran.",
        proBig: "Le pavé est *gratuit*. Pro ajoute le reste, une seule fois.",
        proList: ["Pleine largeur sur l’écran avant de l’iPhone Duo : les pages jusqu’au bord de la vitre", "Onglets et recherche dans le pavé", "Clavier pleine largeur sur l’écran du bas", "Réglages fins : défilement, élan, délais", "Taille et couleur du curseur", "Glisser-déposer, glisser à trois doigts, clic du milieu"],
        proWide: "Des pages sur *tout* l’écran avant.",
        proWideNote: "Sur iPhone Duo, plié, Safari garde une colonne pour ses boutons et pose les pages à côté. Avec Pro, les images, les bandeaux et les couleurs vont jusqu’au bord de la vitre, et ce qu’on lit ou touche s’arrête toujours avant les boutons.",
        proBefore: "Safari seul",
        proAfter: "Avec Foldpad Pro",
        proBuy: "Débloquer Foldpad Pro",
        proRestore: "Restaurer mes achats",
        proTerms: "Un seul achat · sans abonnement",
        proDone: "Foldpad Pro est *débloqué*. Merci.",
        proDoneNote: "Dans Safari, il s’active dès la prochaine page ouverte.",
        notFound: "Aucun achat trouvé pour ce compte Apple.",
        offline: "L’App Store ne répond pas. Réessayez dans un instant.",
        pagesTitle: "Vos pages",
        pagesBig: "Rien ne sort de *l’appareil*.")

    static let de = Words(
        forDevice: "Für iPhone Duo",
        support: "Hilfe",
        hero: "Ein *Trackpad* und ein Zeiger, im Knick deines Bildschirms.",
        proBig: "Das Trackpad ist *kostenlos*. Pro bringt den Rest, ein einziges Mal.",
        proList: ["Volle Breite auf dem Frontdisplay des iPhone Duo: Seiten bis an den Rand des Glases", "Tabs und Suche direkt im Trackpad", "Tastatur in voller Breite auf dem unteren Bildschirm", "Feine Einstellungen: Scrollen, Nachgleiten, Intervalle", "Größe und Farbe des Zeigers", "Ziehen und Ablegen, mit drei Fingern ziehen, Mittelklick"],
        proWide: "Seiten auf dem *ganzen* Frontdisplay.",
        proWideNote: "Beim zugeklappten iPhone Duo hält Safari eine Spalte für seine Tasten frei und legt die Seiten daneben an. Mit Pro reichen Bilder, Kopfleisten und Farben bis an den Rand des Glases, und was du liest oder tippst, endet weiter vor den Tasten.",
        proBefore: "Nur Safari",
        proAfter: "Mit Foldpad Pro",
        proBuy: "Foldpad Pro freischalten",
        proRestore: "Käufe wiederherstellen",
        proTerms: "Ein Kauf · kein Abo",
        proDone: "Foldpad Pro ist *freigeschaltet*. Danke.",
        proDoneNote: "In Safari ist es ab der nächsten geöffneten Seite aktiv.",
        notFound: "Für diesen Apple Account wurde kein Kauf gefunden.",
        offline: "Der App Store antwortet nicht. Versuche es gleich noch einmal.",
        pagesTitle: "Deine Seiten",
        pagesBig: "Nichts verlässt das *Gerät*.")

    static let es = Words(
        forDevice: "Para iPhone Duo",
        support: "Ayuda",
        hero: "Un *trackpad* y un cursor, en el pliegue de tu pantalla.",
        proBig: "El trackpad es *gratis*. Pro añade el resto, una sola vez.",
        proList: ["Ancho completo en la pantalla frontal del iPhone Duo: páginas hasta el borde del cristal", "Pestañas y búsqueda en el trackpad", "Teclado de ancho completo en la pantalla de abajo", "Ajustes finos: desplazamiento, inercia, intervalos", "Tamaño y color del puntero", "Arrastrar y soltar, arrastrar con tres dedos, clic central"],
        proWide: "Páginas en *toda* la pantalla frontal.",
        proWideNote: "En el iPhone Duo plegado, Safari reserva una columna para sus botones y coloca las páginas al lado. Con Pro, las imágenes, las cabeceras y los colores llegan hasta el borde del cristal, y lo que lees o tocas sigue terminando antes de los botones.",
        proBefore: "Solo Safari",
        proAfter: "Con Foldpad Pro",
        proBuy: "Desbloquear Foldpad Pro",
        proRestore: "Restaurar compras",
        proTerms: "Una sola compra · sin suscripción",
        proDone: "Foldpad Pro está *desbloqueado*. Gracias.",
        proDoneNote: "En Safari, se activa desde la próxima página que abras.",
        notFound: "No se encontró ninguna compra para esta cuenta de Apple.",
        offline: "El App Store no responde. Inténtalo de nuevo en un momento.",
        pagesTitle: "Tus páginas",
        pagesBig: "Nada sale del *dispositivo*.")

    static let it = Words(
        forDevice: "Per iPhone Duo",
        support: "Assistenza",
        hero: "Un *trackpad* e un cursore, nella piega del tuo schermo.",
        proBig: "Il trackpad è *gratis*. Pro aggiunge il resto, una volta sola.",
        proList: ["Larghezza piena sullo schermo frontale di iPhone Duo: pagine fino al bordo del vetro", "Pannelli e ricerca nel trackpad", "Tastiera a tutta larghezza sullo schermo in basso", "Impostazioni fini: scorrimento, inerzia, intervalli", "Dimensioni e colore del puntatore", "Trascina e rilascia, trascinamento a tre dita, clic centrale"],
        proWide: "Pagine su *tutto* lo schermo frontale.",
        proWideNote: "Su iPhone Duo chiuso, Safari tiene una colonna per i suoi pulsanti e mette le pagine accanto. Con Pro, immagini, intestazioni e colori arrivano fino al bordo del vetro, e ciò che leggi o tocchi finisce sempre prima dei pulsanti.",
        proBefore: "Solo Safari",
        proAfter: "Con Foldpad Pro",
        proBuy: "Sblocca Foldpad Pro",
        proRestore: "Ripristina acquisti",
        proTerms: "Un solo acquisto · nessun abbonamento",
        proDone: "Foldpad Pro è *sbloccato*. Grazie.",
        proDoneNote: "In Safari si attiva dalla prossima pagina che apri.",
        notFound: "Nessun acquisto trovato per questo Account Apple.",
        offline: "L’App Store non risponde. Riprova tra un momento.",
        pagesTitle: "Le tue pagine",
        pagesBig: "Nulla esce dal *dispositivo*.")

    static let nl = Words(
        forDevice: "Voor iPhone Duo",
        support: "Hulp",
        hero: "Een *trackpad* en een cursor, in de vouw van je scherm.",
        proBig: "De trackpad is *gratis*. Pro voegt de rest toe, één keer.",
        proList: ["Volle breedte op het voorscherm van iPhone Duo: pagina’s tot de rand van het glas", "Tabbladen en zoeken in het trackpad", "Toetsenbord over de volle breedte op het onderste scherm", "Fijne instellingen: scrollen, doorglijden, intervallen", "Grootte en kleur van de aanwijzer", "Slepen en neerzetten, slepen met drie vingers, middelklik"],
        proWide: "Pagina’s over het *hele* voorscherm.",
        proWideNote: "Op een dichtgevouwen iPhone Duo houdt Safari een kolom vrij voor zijn knoppen en zet de pagina’s ernaast. Met Pro lopen afbeeldingen, kopbalken en kleuren door tot de rand van het glas, en wat je leest of aantikt eindigt nog steeds vóór de knoppen.",
        proBefore: "Alleen Safari",
        proAfter: "Met Foldpad Pro",
        proBuy: "Ontgrendel Foldpad Pro",
        proRestore: "Herstel aankopen",
        proTerms: "Eén aankoop · geen abonnement",
        proDone: "Foldpad Pro is *ontgrendeld*. Dank je.",
        proDoneNote: "In Safari werkt het vanaf de volgende pagina die je opent.",
        notFound: "Geen aankoop gevonden voor dit Apple Account.",
        offline: "De App Store reageert niet. Probeer het zo opnieuw.",
        pagesTitle: "Je pagina’s",
        pagesBig: "Niets verlaat het *toestel*.")

    static let pt = Words(
        forDevice: "Para iPhone Duo",
        support: "Ajuda",
        hero: "Um *trackpad* e um cursor, na dobra da sua tela.",
        proBig: "O trackpad é *grátis*. O Pro acrescenta o resto, uma única vez.",
        proList: ["Largura total na tela frontal do iPhone Duo: páginas até a borda do vidro", "Abas e busca no trackpad", "Teclado de largura total na tela de baixo", "Ajustes finos: rolagem, inércia, intervalos", "Tamanho e cor do cursor", "Arrastar e soltar, arrastar com três dedos, clique do meio"],
        proWide: "Páginas na tela frontal *inteira*.",
        proWideNote: "No iPhone Duo dobrado, o Safari reserva uma coluna para os botões e coloca as páginas ao lado. Com o Pro, imagens, cabeçalhos e cores vão até a borda do vidro, e o que você lê ou toca continua terminando antes dos botões.",
        proBefore: "Só o Safari",
        proAfter: "Com o Foldpad Pro",
        proBuy: "Desbloquear o Foldpad Pro",
        proRestore: "Restaurar compras",
        proTerms: "Uma única compra · sem assinatura",
        proDone: "O Foldpad Pro está *desbloqueado*. Obrigado.",
        proDoneNote: "No Safari, ele é ativado a partir da próxima página aberta.",
        notFound: "Nenhuma compra encontrada para esta Conta Apple.",
        offline: "A App Store não responde. Tente de novo em instantes.",
        pagesTitle: "Suas páginas",
        pagesBig: "Nada sai do *aparelho*.")

    static let ja = Words(
        forDevice: "iPhone Duo 用",
        support: "サポート",
        hero: "画面の折り目に、*トラックパッド*とカーソルを。",
        proBig: "トラックパッドは*無料*。Pro は残りの機能を、一度の購入で。",
        proList: ["iPhone Duo の前面ディスプレイで全幅表示：ページがガラスの端まで", "トラックパッド内のタブと検索", "下の画面に全幅キーボード", "細かな設定：スクロール、慣性、間隔", "ポインタのサイズとカラー", "ドラッグ＆ドロップ、3本指ドラッグ、中クリック"],
        proWide: "前面ディスプレイ*いっぱい*にページを。",
        proWideNote: "iPhone Duo を折りたたむと、Safari はボタン用の列を確保し、その横にページを配置します。Pro なら画像やヘッダー、背景色がガラスの端まで広がり、読む部分やタップする部分はボタンの手前で止まります。",
        proBefore: "Safari のみ",
        proAfter: "Foldpad Pro",
        proBuy: "Foldpad Pro を入手",
        proRestore: "購入を復元",
        proTerms: "一度の購入 · サブスクリプションなし",
        proDone: "Foldpad Pro が*有効*になりました。ありがとうございます。",
        proDoneNote: "Safari では、次に開いたページから有効になります。",
        notFound: "この Apple アカウントの購入は見つかりませんでした。",
        offline: "App Store が応答しません。しばらくしてからもう一度お試しください。",
        pagesTitle: "あなたのページ",
        pagesBig: "何も*端末*の外に出ません。")

    static let ko = Words(
        forDevice: "iPhone Duo용",
        support: "지원",
        hero: "화면의 접힌 곳에 *트랙패드*와 커서를.",
        proBig: "트랙패드는 *무료*입니다. Pro는 나머지를 한 번의 구입으로.",
        proList: ["iPhone Duo 전면 디스플레이 전체 너비: 유리 끝까지 이어지는 페이지", "트랙패드 안의 탭과 검색", "아래 화면의 전체 너비 키보드", "세부 설정: 스크롤, 관성, 간격", "포인터 크기와 색상", "드래그 앤 드롭, 세 손가락 드래그, 가운데 클릭"],
        proWide: "전면 디스플레이 *전체*를 쓰는 페이지.",
        proWideNote: "iPhone Duo를 접으면 Safari는 버튼을 위한 열을 남겨 두고 그 옆에 페이지를 배치합니다. Pro를 사용하면 이미지, 헤더, 색상이 유리 끝까지 이어지고, 읽거나 탭하는 부분은 여전히 버튼 앞에서 끝납니다.",
        proBefore: "Safari만",
        proAfter: "Foldpad Pro 사용",
        proBuy: "Foldpad Pro 잠금 해제",
        proRestore: "구입 내역 복원",
        proTerms: "한 번 구입 · 구독 없음",
        proDone: "Foldpad Pro가 *잠금 해제*되었습니다. 감사합니다.",
        proDoneNote: "Safari에서는 다음에 여는 페이지부터 적용됩니다.",
        notFound: "이 Apple 계정에 대한 구입 내역이 없습니다.",
        offline: "App Store가 응답하지 않습니다. 잠시 후 다시 시도하세요.",
        pagesTitle: "나의 페이지",
        pagesBig: "아무것도 *기기* 밖으로 나가지 않습니다.")

    static let zhHans = Words(
        forDevice: "适用于 iPhone Duo",
        support: "帮助",
        hero: "在屏幕的折痕处，一块*触控板*和一个光标。",
        proBig: "触控板*免费*。Pro 一次购买，补全其余功能。",
        proList: ["iPhone Duo 外屏全宽显示：网页延伸到玻璃边缘", "触控板中的标签页与搜索", "下半屏的全宽键盘", "精细设置：滚动、惯性、间隔", "指针大小与颜色", "拖放、三指拖移、中键单击"],
        proWide: "网页占满*整个*外屏。",
        proWideNote: "iPhone Duo 合上时，Safari 会为按钮留出一列，并把网页放在旁边。有了 Pro，图片、页眉和背景色一直延伸到玻璃边缘，而文字和可点按的内容仍止于按钮之前。",
        proBefore: "仅 Safari",
        proAfter: "使用 Foldpad Pro",
        proBuy: "解锁 Foldpad Pro",
        proRestore: "恢复购买",
        proTerms: "一次购买 · 无需订阅",
        proDone: "Foldpad Pro 已*解锁*。谢谢。",
        proDoneNote: "在 Safari 浏览器中，从下一个打开的网页起生效。",
        notFound: "未找到此 Apple 账户的购买记录。",
        offline: "App Store 没有响应，请稍后再试。",
        pagesTitle: "你的网页",
        pagesBig: "一切都不离开*设备*。")

    static let zhHant = Words(
        forDevice: "適用於 iPhone Duo",
        support: "支援",
        hero: "在螢幕的摺痕處，一塊*觸控式軌跡板*和一個游標。",
        proBig: "觸控式軌跡板*免費*。Pro 一次購買，補齊其餘功能。",
        proList: ["iPhone Duo 外螢幕全寬顯示：網頁延伸到玻璃邊緣", "觸控式軌跡板中的分頁與搜尋", "下半部螢幕的全寬鍵盤", "精細設定：捲動、慣性、間隔", "指標大小與顏色", "拖放、三指拖移、中鍵按一下"],
        proWide: "網頁佔滿*整個*外螢幕。",
        proWideNote: "iPhone Duo 闔上時，Safari 會為按鈕保留一欄，並把網頁放在旁邊。有了 Pro，圖片、頁首和背景色一直延伸到玻璃邊緣，而文字和可點按的內容仍止於按鈕之前。",
        proBefore: "僅 Safari",
        proAfter: "使用 Foldpad Pro",
        proBuy: "解鎖 Foldpad Pro",
        proRestore: "恢復購買",
        proTerms: "一次購買 · 無需訂閱",
        proDone: "Foldpad Pro 已*解鎖*。謝謝。",
        proDoneNote: "在 Safari 中，從下一個打開的網頁起生效。",
        notFound: "找不到此 Apple 帳號的購買記錄。",
        offline: "App Store 沒有回應，請稍後再試。",
        pagesTitle: "你的網頁",
        pagesBig: "一切都不離開*裝置*。")
}
