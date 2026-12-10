import SwiftUI
import UIKit

/// The one screen of the app, set like foldpad.netlify.app: what Foldpad is, how to turn the extension on in Safari,
/// its settings (shared with Safari), Foldpad Pro, and the gestures, played. Safari opens it on its Foldpad Pro part
/// with foldpad://pro.
struct HomeView: View {
    private let copy = Copy.current
    private let words = Words.current
    @EnvironmentObject private var store: ProStore
    @Environment(\.openURL) private var openURL

    private var site: URL? {
        URL(string: copy.french ? "https://foldpad.netlify.app/fr/#support" : "https://foldpad.netlify.app/en/#support")
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    top
                    serifLine(words.hero, size: 56)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 64)
                    Text(copy.lead)
                        .font(Look.sans(17))
                        .foregroundStyle(Look.dim)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 20)

                    Part("01 — " + copy.enableTitle) { enable }
                    Part("02 — " + PrefWords.current.title) {
                        SettingsView(showPro: {
                            withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo("pro", anchor: .top) }
                        })
                    }.id("settings")
                    Part("03 — Foldpad Pro") { pro }.id("pro")
                    Part("04 — " + copy.useTitle) { gestures }.id("use")
                    Part("05 — " + words.pagesTitle) { pages }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 56)
                .frame(maxWidth: 600, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Color.black.ignoresSafeArea())
            .onOpenURL { url in
                guard url.host == "pro" else { return }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo("pro", anchor: .top) }
                }
            }
            .onAppear {
                // Screenshots: launched with "-FoldpadPart pro" (or "use"), the app opens on that part; "buy" shows the
                // list of Foldpad Pro down to its purchase button (the picture of the purchase for Apple's review).
                guard let part = UserDefaults.standard.string(forKey: "FoldpadPart") else { return }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    proxy.scrollTo(part, anchor: part == "buy" ? .bottom : .top)
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(Look.accent)
    }

    private var top: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                mono("Foldpad", Look.ink)
                mono(words.forDevice)
            }
            Spacer()
            if let site {
                Link(destination: site) { mono(words.support, Look.ink).underline() }
            }
        }
        .padding(.top, 10)
    }

    private var enable: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(copy.steps.enumerated()), id: \.offset) { index, step in
                VStack(spacing: 0) {
                    Hairline()
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("\(index + 1)").font(Look.serif(24, italic: true)).foregroundStyle(Look.dim)
                            .frame(width: 34, alignment: .leading)
                        Text(step).font(Look.serif(24)).foregroundStyle(Look.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                }
            }
            Hairline()
            Button(copy.settings) {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(OutlineButton())
            .padding(.top, 32)
        }
    }

    @ViewBuilder private var pro: some View {
        if store.isPro {
            serifLine(words.proDone, size: 38)
                .fixedSize(horizontal: false, vertical: true)
            Text(words.proDoneNote)
                .font(Look.sans(17))
                .foregroundStyle(Look.dim)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)
        } else {
            serifLine(words.proWide, size: 38)
                .fixedSize(horizontal: false, vertical: true)
            WideFigure(before: words.proBefore, after: words.proAfter)
                .padding(.top, 26)
            Text(words.proWideNote)
                .font(Look.sans(17))
                .foregroundStyle(Look.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 20)
            serifLine(words.proBig, size: 28)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 34)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(words.proList, id: \.self) { item in
                    Hairline()
                    mono(item, Look.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 12)
                }
                Hairline()
            }
            .padding(.top, 30)
            Button {
                Task { await store.buy() }
            } label: {
                Text(words.proBuy + (store.product.map { " · " + $0.displayPrice } ?? ""))
            }
            .buttonStyle(OutlineButton())
            .disabled(store.busy)
            .padding(.top, 32)
            .id("buy")
            mono(words.proTerms).padding(.top, 14)
            Button {
                Task { await store.restore() }
            } label: {
                mono(words.proRestore, Look.ink).underline()
            }
            .disabled(store.busy)
            .padding(.top, 26)
        }
        if let note = store.note {
            Text(text(of: note))
                .font(Look.sans(15))
                .foregroundStyle(Look.accent)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
        }
    }

    private func text(of note: ProStore.Note) -> String {
        switch note {
        case .notFound: return words.notFound
        case .offline: return words.offline
        case .failed(let reason): return reason
        }
    }

    private var gestures: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(copy.use)
                .font(Look.sans(17))
                .foregroundStyle(Look.ink)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(copy.gestures.enumerated()), id: \.offset) { index, row in
                    Hairline()
                    // Each line is played: the drawing shows its gestures one after the other.
                    GestureRow(number: index + 1, title: row.0, items: row.1.components(separatedBy: " · "))
                        .padding(.top, 16)
                        .padding(.bottom, 18)
                }
                Hairline()
            }
            .padding(.top, 30)
        }
    }

    private var pages: some View {
        VStack(alignment: .leading, spacing: 0) {
            serifLine(words.pagesBig, size: 38)
                .fixedSize(horizontal: false, vertical: true)
            Text(copy.note)
                .font(Look.sans(17))
                .foregroundStyle(Look.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)
            if let site {
                Link(destination: site) { mono(copy.help, Look.ink).underline() }
                    .padding(.top, 20)
            }
        }
    }
}

struct Copy {
    let lead: String
    let enableTitle: String
    let steps: [String]
    let settings: String
    let useTitle: String
    let use: String
    let gestures: [(String, String)]
    let note: String
    let help: String
    var french = false

    /// The text in the phone's language, English otherwise.
    static var current: Copy {
        let tag = (Locale.preferredLanguages.first ?? "en").lowercased()
        if tag.hasPrefix("zh") {
            let traditional = tag.contains("hant") || tag.hasSuffix("-tw") || tag.hasSuffix("-hk") || tag.hasSuffix("-mo")
            return traditional ? zhHant : zhHans
        }
        return all[String(tag.prefix(2))] ?? en
    }

    static let all: [String: Copy] = ["en": en, "fr": fr, "de": de, "es": es, "it": it, "nl": nl, "pt": pt, "ja": ja, "ko": ko]

    static let en = Copy(
        lead: "Half-fold your phone like a small laptop: the web page stays on top, and the lower half becomes a trackpad with a real cursor.",
        enableTitle: "Turn on the extension",
        steps: ["Open Settings › Apps › Safari › Extensions.", "Tap Foldpad and turn it on.", "Choose Allow for All Websites.", "Then in Settings › Apps › Safari › Advanced › Feature Flags, turn on Device Posture API and Viewport Segments API: the trackpad then opens by itself when you fold, at the exact size of the lower screen."],
        settings: "Open Settings",
        useTitle: "Use it",
        use: "In Safari, tap the Extensions button, then Foldpad, then show the trackpad. A round Foldpad button is also drawn on the page.",
        gestures: [("1 finger", "Move the cursor · tap to click · double tap · long press for a right click · drag and drop (Pro)"),
                   ("2 fingers", "Scroll · pinch to zoom · tap for a right click · swipe from an edge for back and forward"),
                   ("3 fingers", "Swipe for back, forward, top and bottom · drag and middle click (Pro)"),
                   ("4 fingers", "Tap for the keyboard · swipe down to hide the trackpad")],
        note: "Everything happens on your phone. Foldpad sends nothing anywhere.",
        help: "Help and questions")

    static let fr = Copy(
        lead: "Pliez le téléphone à moitié, comme un petit ordinateur : la page web reste en haut, et la moitié du bas devient un pavé tactile avec un vrai curseur.",
        enableTitle: "Activer l’extension",
        steps: ["Ouvrez Réglages › Apps › Safari › Extensions.", "Touchez Foldpad et activez l’extension.", "Choisissez Autoriser pour Tous les sites web.", "Puis, dans Réglages › Apps › Safari › Avancé › Feature Flags, activez Device Posture API et Viewport Segments API : le pavé s’ouvre alors tout seul au pliage, à la taille exacte de l’écran du bas."],
        settings: "Ouvrir Réglages",
        useTitle: "Utiliser",
        use: "Dans Safari, touchez le bouton Extensions, puis Foldpad, puis affichez le pavé. Un bouton rond Foldpad est aussi dessiné sur la page.",
        gestures: [("1 doigt", "Déplacer le curseur · tap pour cliquer · double tap · appui long pour un clic droit · glisser-déposer (Pro)"),
                   ("2 doigts", "Défiler · pincer pour zoomer · tap pour un clic droit · glisser depuis un bord pour précédent et suivant"),
                   ("3 doigts", "Balayer pour précédent, suivant, haut et bas · glisser et clic du milieu (Pro)"),
                   ("4 doigts", "Tap pour le clavier · balayer vers le bas pour masquer le pavé")],
        note: "Tout se passe sur votre téléphone. Foldpad n’envoie rien, nulle part.",
        help: "Aide et questions",
        french: true)

    static let de = Copy(
        lead: "Klappe das Telefon halb zu wie einen kleinen Laptop: Die Webseite bleibt oben, die untere Hälfte wird zum Trackpad mit einem echten Zeiger.",
        enableTitle: "Erweiterung einschalten",
        steps: ["Öffne Einstellungen › Apps › Safari › Erweiterungen.", "Tippe auf Foldpad und schalte die Erweiterung ein.", "Wähle Erlauben für Alle Websites.", "Dann unter Einstellungen › Apps › Safari › Erweitert › Feature Flags „Device Posture API“ und „Viewport Segments API“ einschalten: Das Trackpad erscheint dann beim Falten von selbst, genau so groß wie der untere Bildschirm."],
        settings: "Einstellungen öffnen",
        useTitle: "Benutzen",
        use: "Tippe in Safari auf die Erweiterungen-Taste, dann auf Foldpad, dann das Trackpad einblenden. Auf der Seite erscheint auch eine runde Foldpad-Taste.",
        gestures: [("1 Finger", "Zeiger bewegen · Tippen zum Klicken · Doppeltipp · langes Drücken für Rechtsklick · Ziehen und Ablegen (Pro)"),
                   ("2 Finger", "Scrollen · Auf- und Zuziehen zum Zoomen · Tippen für Rechtsklick · vom Rand wischen für zurück und vorwärts"),
                   ("3 Finger", "Wischen für zurück, vorwärts, Anfang und Ende · Ziehen und Mittelklick (Pro)"),
                   ("4 Finger", "Tippen für die Tastatur · nach unten wischen, um das Trackpad auszublenden")],
        note: "Alles geschieht auf deinem Telefon. Foldpad sendet nichts.",
        help: "Hilfe und Fragen")

    static let es = Copy(
        lead: "Dobla el teléfono a medias, como un pequeño portátil: la página web queda arriba y la mitad de abajo se convierte en un trackpad con un cursor de verdad.",
        enableTitle: "Activar la extensión",
        steps: ["Abre Ajustes › Apps › Safari › Extensiones.", "Toca Foldpad y actívala.", "Elige Permitir para Todos los sitios web.", "Después, en Ajustes › Apps › Safari › Avanzado › Feature Flags, activa Device Posture API y Viewport Segments API: el trackpad se abrirá solo al plegar el teléfono, del tamaño exacto de la pantalla inferior."],
        settings: "Abrir Ajustes",
        useTitle: "Usarlo",
        use: "En Safari, toca el botón de extensiones, luego Foldpad y muestra el trackpad. También se dibuja un botón redondo de Foldpad en la página.",
        gestures: [("1 dedo", "Mover el cursor · toque para hacer clic · doble toque · pulsación larga para clic derecho · arrastrar y soltar (Pro)"),
                   ("2 dedos", "Desplazar · pellizcar para ampliar · toque para clic derecho · deslizar desde un borde para atrás y adelante"),
                   ("3 dedos", "Deslizar para atrás, adelante, principio y final · arrastrar y clic central (Pro)"),
                   ("4 dedos", "Toque para el teclado · deslizar hacia abajo para ocultar el trackpad")],
        note: "Todo ocurre en tu teléfono. Foldpad no envía nada.",
        help: "Ayuda y preguntas")

    static let it = Copy(
        lead: "Piega il telefono a metà, come un piccolo portatile: la pagina web resta in alto e la metà in basso diventa un trackpad con un vero cursore.",
        enableTitle: "Attivare l’estensione",
        steps: ["Apri Impostazioni › App › Safari › Estensioni.", "Tocca Foldpad e attivala.", "Scegli Consenti per Tutti i siti web.", "Poi, in Impostazioni › App › Safari › Avanzate › Feature Flags, attiva Device Posture API e Viewport Segments API: il trackpad si aprirà da solo quando pieghi il telefono, grande esattamente come lo schermo inferiore."],
        settings: "Apri Impostazioni",
        useTitle: "Come si usa",
        use: "In Safari, tocca il pulsante delle estensioni, poi Foldpad, poi mostra il trackpad. Sulla pagina compare anche un pulsante rotondo di Foldpad.",
        gestures: [("1 dito", "Muovere il cursore · tocco per fare clic · doppio tocco · pressione prolungata per il clic destro · trascina e rilascia (Pro)"),
                   ("2 dita", "Scorrere · pizzicare per ingrandire · tocco per il clic destro · scorrere da un bordo per indietro e avanti"),
                   ("3 dita", "Scorrere per indietro, avanti, inizio e fine · trascinamento e clic centrale (Pro)"),
                   ("4 dita", "Tocco per la tastiera · scorrere verso il basso per nascondere il trackpad")],
        note: "Tutto avviene sul tuo telefono. Foldpad non invia nulla.",
        help: "Aiuto e domande")

    static let nl = Copy(
        lead: "Vouw je telefoon half dicht als een kleine laptop: de webpagina blijft boven en de onderste helft wordt een trackpad met een echte cursor.",
        enableTitle: "De extensie aanzetten",
        steps: ["Open Instellingen › Apps › Safari › Extensies.", "Tik op Foldpad en zet de extensie aan.", "Kies Sta toe voor Alle websites.", "Zet daarna in Instellingen › Apps › Safari › Geavanceerd › Feature Flags Device Posture API en Viewport Segments API aan: het trackpad opent dan vanzelf als je de telefoon vouwt, precies zo groot als het onderste scherm."],
        settings: "Open Instellingen",
        useTitle: "Gebruiken",
        use: "Tik in Safari op de extensieknop, dan op Foldpad en toon de trackpad. Op de pagina staat ook een ronde Foldpad-knop.",
        gestures: [("1 vinger", "Cursor bewegen · tik om te klikken · dubbeltik · lang indrukken voor rechtsklik · slepen en neerzetten (Pro)"),
                   ("2 vingers", "Scrollen · knijpen om te zoomen · tik voor rechtsklik · vanaf een rand vegen voor terug en vooruit"),
                   ("3 vingers", "Vegen voor terug, vooruit, begin en einde · slepen en middelklik (Pro)"),
                   ("4 vingers", "Tik voor het toetsenbord · omlaag vegen om de trackpad te verbergen")],
        note: "Alles gebeurt op je telefoon. Foldpad verstuurt niets.",
        help: "Hulp en vragen")

    static let pt = Copy(
        lead: "Dobre o telefone pela metade, como um pequeno notebook: a página fica em cima e a metade de baixo vira um trackpad com um cursor de verdade.",
        enableTitle: "Ativar a extensão",
        steps: ["Abra Ajustes › Apps › Safari › Extensões.", "Toque em Foldpad e ative.", "Escolha Permitir para Todos os sites.", "Depois, em Ajustes › Apps › Safari › Avançado › Feature Flags, ative Device Posture API e Viewport Segments API: o trackpad abre sozinho quando você dobra o telefone, do tamanho exato da tela de baixo."],
        settings: "Abrir Ajustes",
        useTitle: "Como usar",
        use: "No Safari, toque no botão de extensões, depois em Foldpad e mostre o trackpad. Um botão redondo do Foldpad também aparece na página.",
        gestures: [("1 dedo", "Mover o cursor · toque para clicar · toque duplo · toque longo para o clique direito · arrastar e soltar (Pro)"),
                   ("2 dedos", "Rolar · pinça para ampliar · toque para o clique direito · deslizar de uma borda para voltar e avançar"),
                   ("3 dedos", "Deslizar para voltar, avançar, início e fim · arrastar e clique do meio (Pro)"),
                   ("4 dedos", "Toque para o teclado · deslizar para baixo para ocultar o trackpad")],
        note: "Tudo acontece no seu telefone. O Foldpad não envia nada.",
        help: "Ajuda e perguntas")

    static let ja = Copy(
        lead: "小さなノートパソコンのように半分だけ折ると、Webページは上に残り、下半分が本物のカーソル付きトラックパッドになります。",
        enableTitle: "機能拡張をオンにする",
        steps: ["設定 › アプリ › Safari › 機能拡張 を開きます。", "Foldpad をタップしてオンにします。", "「すべてのWebサイト」で「許可」を選びます。", "次に 設定 › アプリ › Safari › 詳細 › Feature Flags で「Device Posture API」と「Viewport Segments API」をオンにします。折りたたむとトラックパッドが自動で開き、下の画面にぴったり合います。"],
        settings: "設定を開く",
        useTitle: "使い方",
        use: "Safariで機能拡張ボタン、Foldpad の順にタップし、トラックパッドを表示します。ページ上にも丸い Foldpad ボタンが表示されます。",
        gestures: [("1本指", "カーソルを動かす · タップでクリック · ダブルタップ · 長押しで右クリック · ドラッグ＆ドロップ（Pro）"),
                   ("2本指", "スクロール · ピンチで拡大 · タップで右クリック · 端からスワイプで戻る／進む"),
                   ("3本指", "スワイプで戻る、進む、先頭、末尾 · ドラッグと中クリック（Pro）"),
                   ("4本指", "タップでキーボード · 下にスワイプでトラックパッドを隠す")],
        note: "すべてお使いのiPhone上で動作します。Foldpad は何も送信しません。",
        help: "ヘルプと質問")

    static let ko = Copy(
        lead: "작은 노트북처럼 반만 접으면 웹 페이지는 위에 그대로 있고, 아래쪽 절반은 진짜 커서가 있는 트랙패드가 됩니다.",
        enableTitle: "확장 프로그램 켜기",
        steps: ["설정 › 앱 › Safari › 확장 프로그램을 엽니다.", "Foldpad를 탭하고 켭니다.", "‘모든 웹 사이트’에서 ‘허용’을 선택합니다.", "그런 다음 설정 › 앱 › Safari › 고급 › Feature Flags에서 Device Posture API와 Viewport Segments API를 켭니다. 접으면 트랙패드가 저절로 열리고 아래 화면 크기에 꼭 맞습니다."],
        settings: "설정 열기",
        useTitle: "사용하기",
        use: "Safari에서 확장 프로그램 버튼, Foldpad를 차례로 탭한 다음 트랙패드를 표시하세요. 페이지에도 둥근 Foldpad 버튼이 나타납니다.",
        gestures: [("한 손가락", "커서 이동 · 탭하여 클릭 · 이중 탭 · 길게 눌러 오른쪽 클릭 · 드래그 앤 드롭(Pro)"),
                   ("두 손가락", "스크롤 · 핀치로 확대 · 탭하여 오른쪽 클릭 · 가장자리에서 쓸어 뒤로, 앞으로"),
                   ("세 손가락", "쓸어서 뒤로, 앞으로, 맨 위, 맨 아래 · 드래그와 가운데 클릭(Pro)"),
                   ("네 손가락", "탭하여 키보드 · 아래로 쓸어 트랙패드 가리기")],
        note: "모든 것이 휴대전화 안에서 이루어집니다. Foldpad는 아무것도 전송하지 않습니다.",
        help: "도움말 및 질문")

    static let zhHans = Copy(
        lead: "像小笔记本电脑一样把手机半折：网页留在上半屏，下半屏变成一块带真正光标的触控板。",
        enableTitle: "开启扩展",
        steps: ["打开 设置 › App › Safari 浏览器 › 扩展。", "轻点 Foldpad 并将其打开。", "为“所有网站”选择“允许”。", "然后在 设置 › App › Safari 浏览器 › 高级 › Feature Flags 中打开 Device Posture API 和 Viewport Segments API：折叠手机时触控板会自动打开，大小正好是下方屏幕。"],
        settings: "打开设置",
        useTitle: "使用方法",
        use: "在 Safari 浏览器中轻点扩展按钮，再轻点 Foldpad，然后显示触控板。网页上也会出现一个圆形的 Foldpad 按钮。",
        gestures: [("单指", "移动光标 · 轻点即点击 · 轻点两下 · 长按为右键点击 · 拖放（Pro）"),
                   ("双指", "滚动 · 捏合缩放 · 轻点为右键点击 · 从边缘轻扫可后退和前进"),
                   ("三指", "轻扫可后退、前进、回到顶部和底部 · 拖移和中键单击（Pro）"),
                   ("四指", "轻点唤出键盘 · 向下轻扫隐藏触控板")],
        note: "一切都在你的手机上完成。Foldpad 不发送任何数据。",
        help: "帮助与问题")

    static let zhHant = Copy(
        lead: "像小筆電一樣把手機半摺：網頁留在上半部，下半部變成一塊帶有真正游標的觸控式軌跡板。",
        enableTitle: "開啟延伸功能",
        steps: ["打開 設定 › App › Safari › 延伸功能。", "點一下 Foldpad 並將其開啟。", "為「所有網站」選擇「允許」。", "接著在 設定 › App › Safari › 進階 › Feature Flags 中開啟 Device Posture API 與 Viewport Segments API：摺疊手機時觸控板會自動開啟，大小剛好是下方螢幕。"],
        settings: "打開設定",
        useTitle: "使用方式",
        use: "在 Safari 中點一下延伸功能按鈕，再點一下 Foldpad，然後顯示軌跡板。網頁上也會出現一個圓形的 Foldpad 按鈕。",
        gestures: [("單指", "移動游標 · 點一下即點按 · 點兩下 · 長按為右鍵點按 · 拖放（Pro）"),
                   ("兩指", "捲動 · 兩指開合縮放 · 點一下為右鍵點按 · 從邊緣滑動可上一頁和下一頁"),
                   ("三指", "滑動可上一頁、下一頁、回到頂端和底部 · 拖移和中鍵按一下（Pro）"),
                   ("四指", "點一下叫出鍵盤 · 向下滑動隱藏軌跡板")],
        note: "一切都在你的手機上完成。Foldpad 不傳送任何資料。",
        help: "輔助說明與問題")
}
