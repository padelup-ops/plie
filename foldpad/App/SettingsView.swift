import SwiftUI
import UIKit

/// The settings of the pad, the same as in Foldpad's menu in Safari: they are shared with the extension through the
/// keychain (SharedPrefs), and the extension takes them as soon as Safari comes back to the screen.
@MainActor
final class PrefsModel: ObservableObject {
    /// As in the pad (foldpad.js, PREF_DEFAULTS).
    static let defaults: [String: Any] = [
        "speed": 1.5, "scrollRate": 0.6, "naturalScroll": true, "momentum": true, "pinchZoom": true,
        "doubleClickMs": 300, "longPressMs": 450, "effects": true, "stayOpen": true, "ownKeyboard": true,
        "cursorSize": 1.0, "cursorColor": "blue", "searchEngine": "google", "padSize": 1.0,
    ]

    @Published private(set) var prefs: [String: Any] = PrefsModel.defaults
    @Published private(set) var haptics = true
    @Published private(set) var wide = true // on with Foldpad Pro unless turned off
    private var saving: Task<Void, Never>?

    init() { load() }

    /// What the extension (or this app) saved last.
    func load() {
        guard saving == nil, let saved = SharedPrefs.read() else { return }
        var merged = Self.defaults
        if let theirs = saved.values["prefs"] as? [String: Any] {
            for (key, value) in theirs { merged[key] = value }
        }
        prefs = merged
        if let on = saved.values["haptics"] as? Bool { haptics = on }
        if let on = saved.values["wide"] as? Bool { wide = on }
    }

    func number(_ key: String) -> Double {
        (prefs[key] as? NSNumber)?.doubleValue ?? (Self.defaults[key] as? NSNumber)?.doubleValue ?? 0
    }

    func flag(_ key: String) -> Bool {
        (prefs[key] as? Bool) ?? (Self.defaults[key] as? Bool) ?? false
    }

    func choice(_ key: String) -> String {
        (prefs[key] as? String) ?? (Self.defaults[key] as? String) ?? ""
    }

    func set(_ key: String, _ value: Any) {
        prefs[key] = value
        save()
    }

    func setHaptics(_ on: Bool) { haptics = on; save() }
    func setWide(_ on: Bool) { wide = on; save() }

    func reset() {
        prefs = Self.defaults
        save()
    }

    /// Written a moment after the last change (a slider moves through many values).
    private func save() {
        saving?.cancel()
        saving = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard let self, !Task.isCancelled else { return }
            SharedPrefs.write(SharedPrefs.Saved(values: ["prefs": self.prefs, "haptics": self.haptics, "wide": self.wide],
                                                stamp: SharedPrefs.now))
            self.saving = nil
        }
    }
}

struct SettingsView: View {
    /// Shows the Foldpad Pro part (a locked setting was touched).
    let showPro: () -> Void
    @StateObject private var model = PrefsModel()
    @EnvironmentObject private var store: ProStore
    private let words = PrefWords.current

    private static let colors: [(String, Color)] = [
        ("blue", Color(red: 0x0A / 255, green: 0x84 / 255, blue: 1)),
        ("white", .white),
        ("black", Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)),
        ("orange", Color(red: 1, green: 0x9F / 255, blue: 0x0A / 255)),
        ("pink", Color(red: 1, green: 0x37 / 255, blue: 0x5F / 255)),
        ("green", Color(red: 0x30 / 255, green: 0xD1 / 255, blue: 0x58 / 255)),
    ]
    private static let engines: [(String, String)] = [
        ("google", "Google"), ("duckduckgo", "DuckDuckGo"), ("bing", "Bing"), ("ecosia", "Ecosia"), ("qwant", "Qwant"),
    ]

    private var pro: Bool { store.isPro }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(words.note)
                .font(Look.sans(17))
                .foregroundStyle(Look.ink)
                .fixedSize(horizontal: false, vertical: true)

            group(words.touch) {
                slider("speed", words.cursor, 0.5...4, step: 0.25, locked: false) { String(format: "%g×", $0) }
                slider("scrollRate", words.scroll, 0.2...3, step: 0.1, locked: false) { String(format: "%.1f×", $0) }
                toggle("naturalScroll", words.natural, locked: !pro)
                toggle("momentum", words.momentum, locked: !pro)
                toggle("pinchZoom", words.pinch, locked: false)
                slider("doubleClickMs", words.dbl, 180...800, step: 20, locked: !pro) { "\(Int($0)) ms" }
                slider("longPressMs", words.long, 250...1200, step: 50, locked: !pro) { "\(Int($0)) ms" }
            }
            group(words.pad) {
                slider("padSize", words.padSize, 0.6...1.6, step: 0.05, locked: false) { "\(Int(($0 * 100).rounded())) %" }
                toggle("stayOpen", words.stay, locked: false)
                toggle("ownKeyboard", words.ownKeyboard, locked: !pro)
                engine
                slider("cursorSize", words.pointerSize, 0.75...2, step: 0.25, locked: !pro) { String(format: "%g×", $0) }
                colorRow
                toggle("effects", words.effects, locked: false)
                row(locked: false) {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: Binding(get: { model.haptics }, set: { model.setHaptics($0) })) { label(words.haptics, locked: false) }
                        Text(words.hapticsNote)
                            .font(Look.sans(14))
                            .foregroundStyle(Look.dim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                row(locked: !pro) {
                    Toggle(isOn: Binding(get: { model.wide }, set: { model.setWide($0) })) {
                        HStack(spacing: 8) {
                            label(words.wide, locked: !pro)
                            mono(words.beta, size: 10)
                        }
                    }
                    .disabled(!pro)
                }
            }

            Button(words.reset) { model.reset() }
                .buttonStyle(OutlineButton())
                .padding(.top, 32)
        }
        .tint(Look.accent)
        // Back in the app: the settings may have been changed in Safari meanwhile.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            model.load()
        }
    }

    // MARK: Rows

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            mono(title).padding(.bottom, 10)
            content()
            Hairline()
        }
        .padding(.top, 34)
    }

    /// A row between hairlines. Locked (Foldpad Pro), it is dimmed, and touching it shows Foldpad Pro.
    private func row<Content: View>(locked: Bool, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Hairline()
            content()
                .padding(.vertical, 13)
                .overlay {
                    if locked {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture(perform: showPro)
                            .accessibilityElement()
                            .accessibilityLabel(words.locked)
                            .accessibilityAddTraits(.isButton)
                    }
                }
        }
    }

    private func label(_ text: String, locked: Bool) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .font(Look.sans(17))
                .foregroundStyle(locked ? Look.dim : Look.ink)
                .fixedSize(horizontal: false, vertical: true)
            if locked {
                Text("PRO")
                    .font(Look.mono(10))
                    .tracking(0.8)
                    .foregroundStyle(Look.accent)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Look.accent.opacity(0.6), lineWidth: 1))
            }
        }
    }

    private func toggle(_ key: String, _ text: String, locked: Bool) -> some View {
        row(locked: locked) {
            Toggle(isOn: Binding(get: { model.flag(key) }, set: { model.set(key, $0) })) { label(text, locked: locked) }
                .disabled(locked)
        }
    }

    private func slider(_ key: String, _ text: String, _ range: ClosedRange<Double>, step: Double, locked: Bool,
                        show: @escaping (Double) -> String) -> some View {
        row(locked: locked) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    label(text, locked: locked)
                    Spacer(minLength: 8)
                    mono(show(model.number(key)), Look.ink)
                }
                Slider(value: Binding(get: { model.number(key) }, set: { value in
                    let stepped = (value / step).rounded() * step
                    // Whole numbers for the delays, two decimals at most for the rest (as the pad takes them).
                    if step >= 1 { model.set(key, Int(stepped)) } else { model.set(key, (stepped * 100).rounded() / 100) }
                }), in: range, step: step)
                .disabled(locked)
                .accessibilityLabel(text)
                .accessibilityValue(show(model.number(key)))
            }
        }
    }

    private var engine: some View {
        row(locked: !pro) {
            HStack {
                label(words.searchEngine, locked: !pro)
                Spacer(minLength: 8)
                Picker(words.searchEngine, selection: Binding(get: { model.choice("searchEngine") }, set: { model.set("searchEngine", $0) })) {
                    ForEach(Array(Self.engines.enumerated()), id: \.offset) { _, engine in
                        Text(engine.1).tag(engine.0)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .disabled(!pro)
            }
        }
    }

    private var colorRow: some View {
        row(locked: !pro) {
            VStack(alignment: .leading, spacing: 12) {
                label(words.pointerColor, locked: !pro)
                HStack(spacing: 14) {
                    ForEach(Array(Self.colors.enumerated()), id: \.offset) { index, item in
                        let chosen = model.choice("cursorColor") == item.0
                        Button {
                            model.set("cursorColor", item.0)
                        } label: {
                            Circle()
                                .fill(item.1)
                                .frame(width: 26, height: 26)
                                .overlay(Circle().stroke(Look.dim.opacity(0.6), lineWidth: 1))
                                .padding(4)
                                .overlay(Circle().stroke(chosen ? Look.ink : Color.clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .disabled(!pro)
                        .opacity(pro ? 1 : 0.45)
                        .accessibilityLabel(words.colors[index])
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
            }
        }
    }
}

/// The words of the settings, in the 11 languages of the app (those of the extension's menu, popup.js).
struct PrefWords {
    let title: String
    let note: String
    let touch: String
    let pad: String
    let cursor: String
    let scroll: String
    let natural: String
    let momentum: String
    let pinch: String
    let dbl: String
    let long: String
    let padSize: String
    let stay: String
    let ownKeyboard: String
    let searchEngine: String
    let pointerSize: String
    let pointerColor: String
    let effects: String
    let haptics: String
    let hapticsNote: String
    let wide: String
    let beta: String
    let reset: String
    let locked: String
    let colors: [String] // blue, white, black, orange, pink, green

    static var current: PrefWords {
        let tag = (Locale.preferredLanguages.first ?? "en").lowercased()
        if tag.hasPrefix("zh") {
            let traditional = tag.contains("hant") || tag.hasSuffix("-tw") || tag.hasSuffix("-hk") || tag.hasSuffix("-mo")
            return traditional ? zhHant : zhHans
        }
        return all[String(tag.prefix(2))] ?? en
    }

    static let all: [String: PrefWords] = ["en": en, "fr": fr, "de": de, "es": es, "it": it, "nl": nl, "pt": pt, "ja": ja, "ko": ko]

    static let en = PrefWords(
        title: "Settings",
        note: "The same settings as in Foldpad’s menu in Safari. Change them here or there: the other follows.",
        touch: "Touch", pad: "Trackpad",
        cursor: "Pointer speed", scroll: "Scrolling speed", natural: "Natural scrolling", momentum: "Keep gliding after a flick",
        pinch: "Pinch to zoom", dbl: "Double-click delay", long: "Long press (right-click)",
        padSize: "Trackpad size", stay: "Stay open from page to page", ownKeyboard: "Full-width keyboard", searchEngine: "Search engine",
        pointerSize: "Pointer size", pointerColor: "Pointer color", effects: "Light under the fingers",
        haptics: "Haptic feedback",
        hapticsNote: "The iPhone gives it like the tick of a switch: System Haptics must be on in Settings › Sounds & Haptics.",
        wide: "Full width · front screen", beta: "beta", reset: "Restore defaults", locked: "With Foldpad Pro",
        colors: ["Blue", "White", "Black", "Orange", "Pink", "Green"])

    static let fr = PrefWords(
        title: "Réglages",
        note: "Les mêmes réglages que dans le menu Foldpad de Safari. Changez-les ici ou là-bas : l’autre suit.",
        touch: "Toucher", pad: "Pavé",
        cursor: "Vitesse du curseur", scroll: "Vitesse de défilement", natural: "Défilement naturel", momentum: "Élan après un geste rapide",
        pinch: "Pincer pour zoomer", dbl: "Délai du double-clic", long: "Appui long (clic droit)",
        padSize: "Taille du pavé", stay: "Rester ouvert d’une page à l’autre", ownKeyboard: "Clavier pleine largeur", searchEngine: "Moteur de recherche",
        pointerSize: "Taille du curseur", pointerColor: "Couleur du curseur", effects: "Lumière sous les doigts",
        haptics: "Retour haptique",
        hapticsNote: "L’iPhone le donne comme le petit clic d’un interrupteur : le retour haptique système doit être activé dans Réglages › Sons et vibrations.",
        wide: "Pleine largeur · écran avant", beta: "bêta", reset: "Réglages d’origine", locked: "Avec Foldpad Pro",
        colors: ["Bleu", "Blanc", "Noir", "Orange", "Rose", "Vert"])

    static let de = PrefWords(
        title: "Einstellungen",
        note: "Dieselben Einstellungen wie im Foldpad-Menü in Safari. Ändere sie hier oder dort: Das andere folgt.",
        touch: "Berührung", pad: "Trackpad",
        cursor: "Zeigertempo", scroll: "Scrolltempo", natural: "Natürliches Scrollen", momentum: "Nach dem Wischen weitergleiten",
        pinch: "Zum Zoomen auseinanderziehen", dbl: "Doppelklick-Intervall", long: "Langes Drücken (Rechtsklick)",
        padSize: "Größe des Trackpads", stay: "Von Seite zu Seite geöffnet bleiben", ownKeyboard: "Tastatur in voller Breite", searchEngine: "Suchmaschine",
        pointerSize: "Zeigergröße", pointerColor: "Zeigerfarbe", effects: "Licht unter den Fingern",
        haptics: "Haptisches Feedback",
        hapticsNote: "Das iPhone gibt es wie das Klicken eines Schalters: System-Haptik muss unter Einstellungen › Töne & Haptik aktiviert sein.",
        wide: "Volle Breite · Frontdisplay", beta: "Beta", reset: "Standard wiederherstellen", locked: "Mit Foldpad Pro",
        colors: ["Blau", "Weiß", "Schwarz", "Orange", "Pink", "Grün"])

    static let es = PrefWords(
        title: "Ajustes",
        note: "Los mismos ajustes que en el menú de Foldpad en Safari. Cámbialos aquí o allí: el otro se actualiza.",
        touch: "Tacto", pad: "Trackpad",
        cursor: "Velocidad del puntero", scroll: "Velocidad de desplazamiento", natural: "Desplazamiento natural", momentum: "Seguir deslizando tras un gesto rápido",
        pinch: "Pellizcar para ampliar", dbl: "Intervalo del doble clic", long: "Pulsación larga (clic derecho)",
        padSize: "Tamaño del trackpad", stay: "Seguir abierto de una página a otra", ownKeyboard: "Teclado a todo lo ancho", searchEngine: "Motor de búsqueda",
        pointerSize: "Tamaño del puntero", pointerColor: "Color del puntero", effects: "Luz bajo los dedos",
        haptics: "Respuesta háptica",
        hapticsNote: "El iPhone la da como el clic de un interruptor: la vibración del sistema debe estar activada en Ajustes › Sonidos y vibraciones.",
        wide: "Ancho completo · pantalla frontal", beta: "beta", reset: "Restaurar ajustes", locked: "Con Foldpad Pro",
        colors: ["Azul", "Blanco", "Negro", "Naranja", "Rosa", "Verde"])

    static let it = PrefWords(
        title: "Impostazioni",
        note: "Le stesse impostazioni del menu di Foldpad in Safari. Cambiale qui o lì: l’altro si adegua.",
        touch: "Tocco", pad: "Trackpad",
        cursor: "Velocità del puntatore", scroll: "Velocità di scorrimento", natural: "Scorrimento naturale", momentum: "Continua a scorrere dopo un gesto rapido",
        pinch: "Pizzica per ingrandire", dbl: "Intervallo del doppio clic", long: "Pressione prolungata (clic destro)",
        padSize: "Dimensioni del trackpad", stay: "Resta aperto da una pagina all’altra", ownKeyboard: "Tastiera a larghezza piena", searchEngine: "Motore di ricerca",
        pointerSize: "Dimensioni puntatore", pointerColor: "Colore puntatore", effects: "Luce sotto le dita",
        haptics: "Feedback aptico",
        hapticsNote: "L’iPhone lo dà come lo scatto di un interruttore: il feedback aptico di sistema deve essere attivo in Impostazioni › Suoni e feedback aptico.",
        wide: "Larghezza piena · schermo frontale", beta: "beta", reset: "Ripristina impostazioni", locked: "Con Foldpad Pro",
        colors: ["Blu", "Bianco", "Nero", "Arancione", "Rosa", "Verde"])

    static let nl = PrefWords(
        title: "Instellingen",
        note: "Dezelfde instellingen als in het Foldpad-menu in Safari. Wijzig ze hier of daar: de ander volgt.",
        touch: "Aanraken", pad: "Trackpad",
        cursor: "Aanwijzersnelheid", scroll: "Scrolsnelheid", natural: "Natuurlijk scrollen", momentum: "Doorglijden na een snelle veeg",
        pinch: "Knijp om te zoomen", dbl: "Interval dubbelklik", long: "Lang drukken (rechtsklik)",
        padSize: "Grootte van het trackpad", stay: "Open blijven van pagina tot pagina", ownKeyboard: "Toetsenbord over de volle breedte", searchEngine: "Zoekmachine",
        pointerSize: "Grootte aanwijzer", pointerColor: "Kleur aanwijzer", effects: "Licht onder de vingers",
        haptics: "Haptische feedback",
        hapticsNote: "De iPhone geeft het als het tikje van een schakelaar: systeemvoelfeedback moet aanstaan in Instellingen › Geluiden en voelfeedback.",
        wide: "Volle breedte · voorscherm", beta: "bèta", reset: "Herstel standaard", locked: "Met Foldpad Pro",
        colors: ["Blauw", "Wit", "Zwart", "Oranje", "Roze", "Groen"])

    static let pt = PrefWords(
        title: "Ajustes",
        note: "Os mesmos ajustes do menu do Foldpad no Safari. Altere aqui ou lá: o outro acompanha.",
        touch: "Toque", pad: "Trackpad",
        cursor: "Velocidade do cursor", scroll: "Velocidade de rolagem", natural: "Rolagem natural", momentum: "Continuar deslizando após um gesto rápido",
        pinch: "Pinçar para ampliar", dbl: "Intervalo do clique duplo", long: "Toque longo (clique direito)",
        padSize: "Tamanho do trackpad", stay: "Permanecer aberto de uma página para outra", ownKeyboard: "Teclado em largura total", searchEngine: "Buscador",
        pointerSize: "Tamanho do cursor", pointerColor: "Cor do cursor", effects: "Luz sob os dedos",
        haptics: "Resposta tátil",
        hapticsNote: "O iPhone a dá como o clique de um interruptor: a resposta tátil do sistema precisa estar ativada em Ajustes › Sons e Tato.",
        wide: "Largura total · tela frontal", beta: "beta", reset: "Restaurar padrões", locked: "Com o Foldpad Pro",
        colors: ["Azul", "Branco", "Preto", "Laranja", "Rosa", "Verde"])

    static let ja = PrefWords(
        title: "設定",
        note: "Safari の Foldpad メニューと同じ設定です。ここでもあちらでも変更でき、もう一方に反映されます。",
        touch: "タッチ", pad: "トラックパッド",
        cursor: "ポインタの速度", scroll: "スクロールの速さ", natural: "ナチュラルなスクロール", momentum: "スワイプ後も慣性でスクロール",
        pinch: "ピンチでズーム", dbl: "ダブルクリックの間隔", long: "長押し（右クリック）",
        padSize: "トラックパッドのサイズ", stay: "ページを移動しても開いたままにする", ownKeyboard: "全幅キーボード", searchEngine: "検索エンジン",
        pointerSize: "ポインタのサイズ", pointerColor: "ポインタのカラー", effects: "指の下の光",
        haptics: "触覚フィードバック",
        hapticsNote: "iPhone がスイッチのクリックのように伝えます。「設定」›「サウンドと触覚」でシステムの触覚をオンにしてください。",
        wide: "全幅表示・前面ディスプレイ", beta: "ベータ", reset: "デフォルトに戻す", locked: "Foldpad Pro で利用可能",
        colors: ["ブルー", "ホワイト", "ブラック", "オレンジ", "ピンク", "グリーン"])

    static let ko = PrefWords(
        title: "설정",
        note: "Safari의 Foldpad 메뉴와 같은 설정입니다. 여기서나 그곳에서 변경하면 다른 쪽도 따라갑니다.",
        touch: "터치", pad: "트랙패드",
        cursor: "포인터 속도", scroll: "스크롤 속도", natural: "자연스러운 스크롤", momentum: "빠르게 쓸어넘긴 후 계속 이동",
        pinch: "핀치하여 확대/축소", dbl: "이중 클릭 간격", long: "길게 누르기(오른쪽 클릭)",
        padSize: "트랙패드 크기", stay: "페이지를 이동해도 열어 두기", ownKeyboard: "전체 너비 키보드", searchEngine: "검색 엔진",
        pointerSize: "포인터 크기", pointerColor: "포인터 색상", effects: "손가락 아래의 빛",
        haptics: "햅틱 피드백",
        hapticsNote: "iPhone이 스위치를 누를 때처럼 전달합니다. 설정 › 사운드 및 햅틱에서 시스템 햅틱을 켜 두어야 합니다.",
        wide: "전체 너비 · 전면 디스플레이", beta: "베타", reset: "기본값으로 복원", locked: "Foldpad Pro에서 사용 가능",
        colors: ["파란색", "흰색", "검은색", "주황색", "분홍색", "초록색"])

    static let zhHans = PrefWords(
        title: "设置",
        note: "与 Safari 中 Foldpad 菜单里的设置相同。在这里或那里更改，另一边都会同步。",
        touch: "触控", pad: "触控板",
        cursor: "指针速度", scroll: "滚动速度", natural: "自然滚动", momentum: "快速轻扫后继续滑动",
        pinch: "双指捏合缩放", dbl: "连按间隔", long: "长按（右键）",
        padSize: "触控板大小", stay: "切换页面时保持打开", ownKeyboard: "全宽键盘", searchEngine: "搜索引擎",
        pointerSize: "指针大小", pointerColor: "指针颜色", effects: "手指下的光",
        haptics: "触感反馈",
        hapticsNote: "iPhone 会像拨动开关那样给出触感：请在“设置”›“声音与触感”中打开系统触感。",
        wide: "全宽 · 外屏", beta: "测试版", reset: "恢复默认设置", locked: "需要 Foldpad Pro",
        colors: ["蓝色", "白色", "黑色", "橙色", "粉色", "绿色"])

    static let zhHant = PrefWords(
        title: "設定",
        note: "與 Safari 中 Foldpad 選單裡的設定相同。在這裡或那裡更改，另一邊都會同步。",
        touch: "觸控", pad: "觸控式軌跡板",
        cursor: "指標速度", scroll: "捲動速度", natural: "自然捲動", momentum: "快速滑動後繼續滑行",
        pinch: "雙指開合縮放", dbl: "按兩下間隔", long: "長按（右鍵）",
        padSize: "觸控式軌跡板大小", stay: "切換頁面時保持開啟", ownKeyboard: "全寬鍵盤", searchEngine: "搜尋引擎",
        pointerSize: "指標大小", pointerColor: "指標顏色", effects: "手指下的光",
        haptics: "觸覺回饋",
        hapticsNote: "iPhone 會像撥動開關那樣給出觸覺回饋：請在「設定」›「聲音與觸覺」中開啟系統觸覺回饋。",
        wide: "全寬 · 外螢幕", beta: "Beta 版", reset: "回復預設值", locked: "需要 Foldpad Pro",
        colors: ["藍色", "白色", "黑色", "橘色", "粉紅色", "綠色"])
}
