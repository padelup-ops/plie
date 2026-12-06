import CoreMotion
import Translation
import SwiftUI
import UIKit

// MARK: - Installation

struct SetupView: View {
    @Binding var done: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section {
                step(1, "Open Foldboard’s page in Settings with the button below.")
                step(2, "Tap **Keyboards**, turn on **Foldboard**, then **Allow Full Access**.")
                step(3, "In any app, hold the globe key 🌐 under the keyboard and pick **Foldboard**.")
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Label("Open Settings", systemImage: "gear")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .listRowSeparator(.hidden)
            } header: {
                Text("3 steps")
            }

            Section {
                Label("Full Access is only used for vibrations, typing sounds and to share your settings between the app and the keyboard.", systemImage: "hand.raised")
                Label("The keyboard has no internet access: what you type stays on your iPhone.", systemImage: "wifi.slash")
            } header: {
                Text("Why Full Access?")
            }
            .font(.subheadline)

            Section {
                Toggle("Foldboard is set up", isOn: $done)
            }
        }
        .navigationTitle("Add the keyboard")
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.accentColor))
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Aperçu en bas des réglages

struct PreviewDock: View {
    @Environment(SettingsModel.self) private var model
    @Environment(Store.self) private var store
    @Environment(\.verticalSizeClass) private var vClass
    @State private var text = ""
    /// En paysage, l'aperçu se replie (sinon il cache tout) : on l'ouvre d'un toucher.
    @State private var open: Bool?
    /// Replié au départ (premier lancement : les réglages d'abord).
    var startClosed = false
    @State private var width: CGFloat = 0
    /// Le vrai clavier est à l'écran (on écrit dans un champ des réglages, une phrase par exemple) : l'aperçu lui
    /// laisse la place, sinon deux claviers se chevauchent.
    @State private var typing = false

    /// Assez de hauteur pour l'aperçu (pas en paysage sur le Duo ni sur l'iPhone).
    private var roomy: Bool {
        _ = width
        if vClass == .compact { return false }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let h = scene?.windows.first { $0.isKeyWindow }?.bounds.height ?? 800
        return h >= 600
    }

    private var shown: Bool { open ?? (roomy && !startClosed) }

    var body: some View {
        VStack(spacing: 0) {
          if !typing {
            HStack {
                Text(text.isEmpty ? NSLocalizedString("Preview: try the keys", comment: "") : text)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .foregroundStyle(text.isEmpty ? .secondary : .primary)
                Spacer()
                if !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                }
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { open = !shown }
                } label: {
                    Image(systemName: shown ? "keyboard.chevron.compact.down" : "keyboard")
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)
            if shown {
                KeyboardPreview(settings: model.settings, pro: true, text: $text) { s in model.settings = s }
                    .frame(height: KeyboardPreview.height(model.settings))
                    .ignoresSafeArea(.container, edges: .horizontal)
                    .transition(.move(edge: .bottom))
            }
          }
        }
        .background(Color(.systemBackground))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { w in
            // Largeur nulle : l'aperçu s'est effacé devant le vrai clavier, ce n'est pas un changement d'écran.
            if w != width, w > 0 { width = w; open = nil }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
    }
}

/// L'écran entier du Duo : l'écran intérieur réserve une colonne d'un seul côté (appareil photo, heure) ;
/// l'app passe dessous. Les marges d'un iPhone classique (des deux côtés, ou en haut) ne bougent pas.
struct DuoFullWidth: ViewModifier {
    @State private var edges: Edge.Set = []

    /// Réglage d'essai (captures sur simulateur) : façon de garder les marges des listes égales des deux côtés.
    static var variant: String { UserDefaults.standard.string(forKey: "duoVariant") ?? "d" }

    @ViewBuilder
    private func fitted(_ content: Content) -> some View {
        switch Self.variant {
        case "a":
            content.ignoresSafeArea(.container, edges: edges)
        case "b":
            content.contentMargins(.horizontal, edges.isEmpty ? nil : 20, for: .scrollContent)
                .ignoresSafeArea(.container, edges: edges)
        case "c":
            content.safeAreaPadding(edges, edges.isEmpty ? 0 : 20)
                .ignoresSafeArea(.container, edges: edges)
        default:
            content.contentMargins(edges, edges.isEmpty ? nil : 20, for: .scrollContent)
                .ignoresSafeArea(.container, edges: edges)
        }
    }

    func body(content: Content) -> some View {
        fitted(content)
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { update(g.safeAreaInsets) }
                    .onChange(of: g.safeAreaInsets) { _, v in update(v) }
            })
            .statusBarHidden(true)
    }

    private func update(_ i: EdgeInsets) {
        var e: Edge.Set = []
        if i.trailing > 30 && i.leading < 8 { e.insert(.trailing) }
        if i.leading > 30 && i.trailing < 8 { e.insert(.leading) }
        if e != edges { edges = e }
    }
}

/// Apprend la largeur de chaque écran du Duo (la charnière dit lequel est utilisé) : le clavier, qui ne voit pas
/// la charnière dans les autres apps, s'en sert pour savoir s'il est sur l'écran extérieur ou intérieur.
/// Le petit côté de l'écran utilisé, en pixels.
func kbNativeShort() -> Double? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else { return nil }
    let b = scene.screen.nativeBounds
    return b.width > 0 ? Double(min(b.width, b.height)) : nil
}

struct ScreenLearner: ViewModifier {
    @Environment(SettingsModel.self) private var model
    @State private var closed: Bool?

    func body(content: Content) -> some View {
        content
            .modifier(HingeWatch { c in closed = c; learn() })
            .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in learn() }
    }

    private func learn() {
        guard let closed else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let size = (scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first)?.bounds.size,
              size.width > 0, size.height > 0 else { return }
        let short = Double(min(size.width, size.height))
        let px = scene.map { Double(min($0.screen.nativeBounds.width, $0.screen.nativeBounds.height)) } ?? 0
        let key = closed ? "closed" : "open"
        guard abs((model.settings.screenWidths[key] ?? 0) - short) > 1
                || (px > 0 && abs((model.settings.screenWidths[key + "Px"] ?? 0) - px) > 1) else { return }
        var s = model.settings
        s.screenWidths[key] = short
        if px > 0 { s.screenWidths[key + "Px"] = px }
        model.settings = s
    }
}

extension View {
    /// Tout l'écran du Duo, sans la colonne de l'heure (l'heure est masquée dans l'app).
    func fullScreenDuo() -> some View { modifier(DuoFullWidth()) }
}

extension KeyboardPreview {
    /// La hauteur de l'aperçu : celle du vrai clavier sur cet écran (hauteur de touches du Duo ouvert si elle est
    /// réglée à part, grandes touches du clavier entier, rangée de la barre d'espace). Avant, l'aperçu prenait la
    /// hauteur de l'écran fermé : régler l'un semblait agrandir l'autre.
    static func height(_ s: KBSettings) -> CGFloat {
        let b = UIScreen.main.bounds
        let open = min(b.width, b.height) > 500
        let landscape = b.width > b.height
        var k: Double = s.keyHeight
        if open, s.keyHeightOpen > 0 { k = s.keyHeightOpen }
        let side: String = open ? "open-" : "closed-"
        let ctx: String = side + (landscape ? "landscape" : "portrait")
        if open, b.width >= 560, s.mode(for: ctx) == .full { k *= 1.24 }
        if s.mode(for: ctx) == .split, s.keyHeightSplit > 0 { k = s.keyHeightSplit }
        let rows: Double = s.numberRow ? 5 : 4
        let keys: Double = rows * k
        let space: Double = open && s.spaceRowScaleOpen > 0 ? s.spaceRowScaleOpen : s.spaceRowScale
        let spaceExtra: Double = (k * (space - 1)).rounded()
        let gaps: Double = (rows - 1) * 11
        let total: Double = keys + spaceExtra + gaps + 14
        return KeyboardCanvas.topBarHeight + CGFloat(total)
    }
}

/// Un rappel discret : ce réglage ne s'applique qu'avec Foldboard Pro (ou pendant l'essai).
struct ProBadge: View {
    @Environment(Store.self) private var store
    var body: some View {
        if !store.isPro {
            Text("Pro")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.accentColor))
        }
    }
}

// MARK: - Position et taille

struct PositionView: View {
    @Environment(SettingsModel.self) private var model
    @State private var confirmReset = false
    @State private var confirmForget = false

    var body: some View {
        @Bindable var m = model
        List {
            Section {
                Picker("Layout", selection: $m.settings.layout) {
                    ForEach(KBLayout.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
            } header: {
                Text("Layout")
            }

            Section {
                // Dans l'ordre choisi (« Ordre des positions ») : le même que dans le menu du clavier.
                ForEach(m.settings.orderedModes) { mode in
                    Button {
                        m.settings.mode = mode
                        // Choisi ici : partout. Les choix faits écran par écran depuis le clavier ne l'emportent plus
                        // (un testeur choisissait « main gauche » ici, et le clavier suivait encore sa main).
                        m.settings.screenModes = [:]
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: mode.symbol).frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(modeTitle(mode)).foregroundStyle(.primary)
                                Text(modeDetail(mode)).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if mode == .auto || mode == .split { ProBadge() }
                            if m.settings.mode == mode { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                        }
                    }
                }
                NavigationLink {
                    PositionOrderView()
                } label: {
                    Label("Order of the positions", systemImage: "arrow.up.arrow.down")
                }
                if m.settings.mode == .auto {
                    Button(role: .destructive) { confirmForget = true } label: {
                        Label("Forget my hands and start over", systemImage: "arrow.counterclockwise")
                    }
                    .confirmationDialog("Forget what Foldboard learned about how you hold your iPhone?", isPresented: $confirmForget, titleVisibility: .visible) {
                        Button("Forget and start over", role: .destructive) {
                            var s = m.settings
                            s.resetCalibration()
                            m.settings = s
                        }
                    }
                }
            } header: {
                Text("Position")
            } footer: {
                Text("Follows your hand moves the keyboard to the hand you type with. Prefer to choose yourself? Pick One hand, left, One hand, right, Full width or Two hands: the keyboard stays there on every screen.")
            }

            // Comment le clavier change de côté : chacun garde les méthodes qu'il aime.
            Section {
                if m.settings.mode == .auto {
                    Toggle(isOn: $m.settings.followTilt) {
                        Label("The way you hold the iPhone", systemImage: "iphone.gen3.radiowaves.left.and.right")
                    }
                    Toggle(isOn: $m.settings.followThumbs) {
                        Label("Your thumbs as you type", systemImage: "hand.point.up.left")
                    }
                }
                Toggle(isOn: $m.settings.knockToMove) {
                    Label("Knock the side of the iPhone to move the keyboard", systemImage: "hand.tap")
                }
                if m.settings.knockToMove {
                    NavigationLink {
                        KnockTestView()
                    } label: {
                        Label("Try it and set the sensitivity", systemImage: "dot.radiowaves.left.and.right")
                    }
                }
                if m.settings.knockToMove || m.settings.tapSideToMove {
                    KnockDiagram().padding(.vertical, 6)
                }
                Toggle(isOn: $m.settings.tapSideToMove) {
                    Label("Tap the empty side to move the keyboard", systemImage: "arrow.left.and.right")
                }
            } header: {
                Text("Changing side")
            } footer: {
                Text("Pick the ways you like. Follows your hand can use how you hold the iPhone, your thumbs, or both. And you can always move the keyboard yourself: knock the edge of the iPhone, or tap the empty side.")
            }

            // Une disposition par écran : par exemple toute la largeur en « liseuse » (deux mains),
            // deux moitiés en paysage, et le clavier qui suit la main sur l'écran extérieur.
            Section {
                ForEach([("closed-portrait", "Duo closed"), ("open-portrait", "Duo open, portrait"), ("open-landscape", "Duo open, landscape")], id: \.0) { ctx, name in
                    Picker(LocalizedStringKey(name), selection: Binding(
                        get: { m.settings.screenModes[ctx] },
                        set: { m.settings.screenModes[ctx] = $0 })) {
                        Text("Same as above").tag(KBMode?.none)
                        ForEach(m.settings.orderedModes) { mode in Text(modeTitle(mode)).tag(KBMode?.some(mode)) }
                    }
                }
                Toggle("Layout switcher only when the Duo is open", isOn: $m.settings.layoutSwitchOpenOnly)
            } header: {
                Text("For each screen")
            } footer: {
                Text("Choose how the keyboard sits on each screen of your Duo. Picking a position from the keyboard's position button also sets it for that screen only. The three buttons on the keyboard (follows your hand, full width, split) stay hidden while the Duo is folded when this is on.")
            }

            if m.settings.mode == .auto {
                TiltCalibration()
            }

            // Deux groupes plus simples à lire : la hauteur des touches, puis la largeur (et un retour aux réglages
            // d'origine, demandé par les testeurs perdus dans les curseurs).
            Section {
                slider("Key height", value: $m.settings.keyHeight, in: 34...60, format: { "\(Int($0)) pt" })
                Toggle("Different key height when open", isOn: Binding(
                    get: { m.settings.keyHeightOpen > 0 },
                    set: { m.settings.keyHeightOpen = $0 ? m.settings.keyHeight : 0 }))
                if m.settings.keyHeightOpen > 0 {
                    slider("Key height, Duo open", value: $m.settings.keyHeightOpen, in: 34...60, format: { "\(Int($0)) pt" })
                }
                Toggle("Different key height when split", isOn: Binding(
                    get: { m.settings.keyHeightSplit > 0 },
                    set: { m.settings.keyHeightSplit = $0 ? (m.settings.keyHeightOpen > 0 ? m.settings.keyHeightOpen : m.settings.keyHeight) * 1.24 : 0 }))
                if m.settings.keyHeightSplit > 0 {
                    slider("Key height, split keyboard", value: $m.settings.keyHeightSplit, in: 34...75, format: { "\(Int($0)) pt" })
                }
                Toggle("Number row", isOn: $m.settings.numberRow)
                if m.settings.numberRow {
                    Toggle("Number row in a different color", isOn: $m.settings.numberRowTint)
                }
                Toggle("Dictation key in color", isOn: $m.settings.micTint)
                Toggle(isOn: $m.settings.roundAllCorners) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Round all four corners")
                        Text("For Spotlight and the apps where the keyboard floats above the bottom of the screen.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                slider("Space bar row height", value: $m.settings.spaceRowScale, in: 0.8...1.5, format: { "\(Int(($0 * 100).rounded())) %" })
                Toggle("Different space bar row when open", isOn: Binding(
                    get: { m.settings.spaceRowScaleOpen > 0 },
                    set: { m.settings.spaceRowScaleOpen = $0 ? m.settings.spaceRowScale : 0 }))
                if m.settings.spaceRowScaleOpen > 0 {
                    slider("Space bar row, Duo open", value: $m.settings.spaceRowScaleOpen, in: 0.8...1.5, format: { "\(Int(($0 * 100).rounded())) %" })
                }
            } header: {
                Text("Keys")
            } footer: {
                Text("Taller keys are easier to hit. Smaller keys leave more room for the app.")
            }

            Section {
                slider("One-hand width", value: $m.settings.oneHandWidth, in: 0.45...0.95, format: { "\(Int($0 * 100)) %" })
                slider("One-hand width, Duo open", value: $m.settings.oneHandWidthOpen, in: 0.4...0.9, format: { "\(Int($0 * 100)) %" })
                slider("Two-hand width (each side)", value: $m.settings.splitWidth, in: 0.22...0.48, format: { "\(Int($0 * 100)) %" })
                slider("Distance from the edge", value: $m.settings.edgeMargin, in: 0...120, format: { "\(Int($0)) pt" })
            } header: {
                Text("Keyboard width")
            } footer: {
                Text("One-hand widths are for the small keyboard on one side. Two-hand width is each half of the split keyboard. Distance from the edge moves the one-hand keyboard away from the side of the screen. Full width needs no setting. You can also resize the keyboard from its top bar: position button › Adjust the keyboard.")
            }

            Section {
                Button("Reset size to default", role: .destructive) { confirmReset = true }
                    .confirmationDialog("Reset the size of the keyboard?", isPresented: $confirmReset, titleVisibility: .visible) {
                        Button("Reset", role: .destructive) {
                            let d = KBSettings()
                            m.settings.keyHeight = d.keyHeight
                            m.settings.keyHeightOpen = d.keyHeightOpen
                            m.settings.keyHeightSplit = d.keyHeightSplit
                            m.settings.oneHandWidth = d.oneHandWidth
                            m.settings.oneHandWidthOpen = d.oneHandWidthOpen
                            m.settings.splitWidth = d.splitWidth
                            m.settings.edgeMargin = d.edgeMargin
                            m.settings.spaceRowScale = d.spaceRowScale
                            m.settings.spaceRowScaleOpen = d.spaceRowScaleOpen
                        }
                    } message: {
                        Text("Key height and widths go back to their original values. Your positions and everything Foldboard learned stay.")
                    }
            }

            Section {
                Toggle("Position button", isOn: $m.settings.showHandButton)
                if m.settings.showHandButton {
                    Toggle("Position button only when the Duo is open", isOn: $m.settings.handButtonOpenOnly)
                }
                Toggle("Settings button", isOn: $m.settings.showSettingsButton)
                Toggle("Mic button", isOn: $m.settings.showMicButton)
                Toggle("Clipboard button", isOn: $m.settings.showClipboardButton)
                Toggle("Hide keyboard button", isOn: $m.settings.hideKeyButton)
                Toggle("Switch side", isOn: $m.settings.showSwapButton)
                Toggle("Keyboard in the middle", isOn: $m.settings.showCenterButton)
                Toggle("Layout menu", isOn: $m.settings.showLayoutMenu)
                Toggle("Layout switcher", isOn: $m.settings.showLayoutSwitch)
                if m.settings.showLayoutSwitch {
                    Toggle("Layout switcher on the left", isOn: $m.settings.layoutSwitchLeft)
                }
                Toggle("More", isOn: $m.settings.showMoreButton)
                Toggle("✨ Fix button", isOn: $m.settings.wandButton)
                Picker("Buttons", selection: $m.settings.barLayout) {
                    Text("On the right").tag("right")
                    Text("On the left").tag("left")
                    Text("On both sides").tag("split")
                }
                Toggle("Square keys", isOn: $m.settings.squareKeys)
                // Tous les conseils du clavier (pas seulement ceux de l'apprentissage) : coupé, il ne dit plus que les
                // erreurs et les confirmations demandées.
                Toggle(isOn: $m.settings.learningTips) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tips and learning messages")
                        Text("The short tips and notes the keyboard shows in its top bar. Errors and the confirmations you ask for still show.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Top bar")
            } footer: {
                Text("Turn off for a cleaner bar with more room for suggestions. To move or resize the keyboard, turn them back on or use this screen. If the … button is hidden, its menu comes back from here. Learning messages are the short notes shown when Foldboard learns your grip: it keeps learning when they're off.")
            }
        }
        .navigationTitle("Position and size")
        .safeAreaInset(edge: .bottom, spacing: 0) { PreviewDock() }
    }

    private func modeTitle(_ m: KBMode) -> LocalizedStringKey { m.titleKey }

    private func modeDetail(_ m: KBMode) -> LocalizedStringKey {
        switch m {
        case .auto: return "Comes to the hand holding the phone. Both hands: split on the open Duo, full width on the outer screen."
        case .left: return "For your left thumb."
        case .right: return "For your right thumb."
        case .full: return "The classic keyboard, edge to edge."
        case .split: return "Two halves at both edges of the open Duo."
        }
    }
}

extension KBMode {
    /// Le nom affiché dans l'app (clé de traduction, la même que dans le menu du clavier).
    var titleKey: LocalizedStringKey {
        switch self {
        case .auto: return "Follows your hand"
        case .left: return "One hand, left"
        case .right: return "One hand, right"
        case .full: return "Full width"
        case .split: return "Two hands"
        }
    }
}

/// L'ordre des positions : celui du menu du bouton de position dans le clavier, et des listes de l'app.
/// Les poignées sont toujours là (liste en mode édition) : on fait glisser une ligne pour la déplacer.
struct PositionOrderView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var m = model
        List {
            Section {
                ForEach(m.settings.orderedModes) { mode in
                    Label(mode.titleKey, systemImage: mode.symbol)
                }
                .onMove { from, to in
                    var order = m.settings.orderedModes
                    order.move(fromOffsets: from, toOffset: to)
                    m.settings.positionOrder = order.map(\.rawValue)
                }
            } footer: {
                Text("Drag the positions into the order you want. The keyboard's position menu and the lists in this app follow it.")
            }
            Section {
                Button("Back to the default order") { m.settings.positionOrder = [] }
                    .buttonStyle(.borderless)
                    .disabled(m.settings.orderedModes == KBMode.allCases)
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Order of the positions")
    }
}

func slider(_ title: LocalizedStringKey, value: Binding<Double>, in range: ClosedRange<Double>, format: @escaping (Double) -> String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        HStack {
            Text(title)
            Spacer()
            Text(format(value.wrappedValue)).foregroundStyle(.secondary).monospacedDigit()
        }
        Slider(value: value, in: range)
    }
}

// MARK: - Couleurs et police

struct LookView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var m = model
        List {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 12)], spacing: 12) {
                    ForEach(KBTheme.all) { t in
                        Button { m.settings.theme = t.id } label: {
                            VStack(spacing: 6) {
                                ThemeSwatch(theme: t)
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.accentColor, lineWidth: m.settings.theme == t.id ? 3 : 0))
                                Text(LocalizedStringKey(t.name)).font(.caption).foregroundStyle(.primary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            } header: {
                HStack { Text("Colors"); ProBadge() }
            }

            Section {
                Picker("Font", selection: $m.settings.font) {
                    ForEach(KBFont.allCases) { f in
                        Text(fontName(f)).font(.system(size: 17, design: f.design)).tag(f)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                HStack { Text("Font"); ProBadge() }
            }
        }
        .navigationTitle("Colors and font")
        .safeAreaInset(edge: .bottom, spacing: 0) { PreviewDock() }
    }

    private func fontName(_ f: KBFont) -> LocalizedStringKey {
        switch f {
        case .system: return "Classic"
        case .rounded: return "Rounded"
        case .serif: return "Serif"
        case .mono: return "Monospaced"
        }
    }
}

struct ThemeSwatch: View {
    let theme: KBTheme
    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(theme.id == "glass"
                  ? AnyShapeStyle(LinearGradient(colors: [Color(red: 0.36, green: 0.55, blue: 0.95), Color(red: 0.62, green: 0.38, blue: 0.86)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                  : AnyShapeStyle(Color(uiColor: theme.background)))
            .frame(height: 58)
            .overlay(
                VStack(spacing: 4) {
                    HStack(spacing: 4) { ForEach(0..<4, id: \.self) { _ in key(Color(uiColor: theme.key)) } }
                    HStack(spacing: 4) {
                        key(Color(uiColor: theme.special))
                        key(Color(uiColor: theme.key)).frame(width: 30)
                        key(Color(uiColor: theme.accent))
                    }
                }
                .padding(8)
            )
    }

    private func key(_ c: Color) -> some View {
        RoundedRectangle(cornerRadius: 3).fill(c).frame(height: 16)
    }
}

// MARK: - Son, vibrations, glissement

struct FeelView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var m = model
        List {
            Section {
                slider("Vibration strength", value: $m.settings.haptics, in: 0...1, format: { $0 < 0.01 ? NSLocalizedString("Off", comment: "") : "\(Int($0 * 100)) %" })
                Toggle("Use iOS system vibration", isOn: $m.settings.systemHaptics)
            } header: {
                HStack { Text("Vibrations"); ProBadge() }
            } footer: {
                Text("Vibrations and sounds need Full Access in the keyboard settings. If your keyboard sometimes stops vibrating, turn on iOS system vibration: a crisp tap, played more reliably by iOS.")
            }

            Section {
                Picker("Typing sound", selection: $m.settings.sound) {
                    ForEach(KBSound.allCases) { s in Text(soundName(s)).tag(s) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .onChange(of: m.settings.sound) { _, s in KBFeedback.shared.tap(sound: s, haptics: m.settings.haptics) }
            } header: {
                HStack { Text("Typing sound"); ProBadge() }
            } footer: {
                Text("Sounds follow the silent switch of your iPhone.")
            }

            Section {
                slider("Swipe sensitivity", value: $m.settings.swipe, in: 0...1, format: { "\(Int($0 * 100)) %" })
            } header: {
                HStack { Text("Swipe on the space bar"); ProBadge() }
            } footer: {
                Text("Slide your thumb on the space bar to move the cursor. Higher is faster.")
            }
        }
        .navigationTitle("Sound, vibrations and swipe")
        .safeAreaInset(edge: .bottom, spacing: 0) { PreviewDock() }
    }

    private func soundName(_ s: KBSound) -> LocalizedStringKey {
        switch s {
        case .off: return "Off"
        case .click: return "Click"
        case .soft: return "Soft"
        case .pop: return "Pop"
        case .wood: return "Wood"
        }
    }
}

// MARK: - Phrases et emojis

struct PhrasesView: View {
    @Environment(SettingsModel.self) private var model
    @State private var newPhrase = ""
    @State private var emojiText = ""

    var body: some View {
        @Bindable var m = model
        List {
            Section {
                ForEach(Array(m.settings.phrases.enumerated()), id: \.offset) { item in
                    Text(item.element)
                }
                .onDelete { m.settings.phrases.remove(atOffsets: $0) }
                .onMove { m.settings.phrases.move(fromOffsets: $0, toOffset: $1) }
                HStack {
                    TextField("New phrase", text: $newPhrase)
                        .onSubmit(add)
                    Button("Add", action: add).disabled(newPhrase.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                HStack { Text("Your phrases"); ProBadge() }
            } footer: {
                Text("They show above the keys: one tap writes the whole phrase.")
            }

            Section {
                // Coupé : plus d'emojis à côté du clavier à une main, la place libre ne sert qu'à le déplacer.
                Toggle("Show emoji next to the keys", isOn: $m.settings.sideEmojis)
                TextField("Emoji", text: $emojiText)
                    .font(.title2)
                    .onChange(of: emojiText) { _, t in
                        let list = t.filter { $0.isEmojiLike }.map(String.init)
                        if !list.isEmpty { m.settings.emojis = Array(list.prefix(24)) }
                    }
                Button("Back to the default emoji") {
                    m.settings.emojis = KBSettings.defaultEmojis
                    emojiText = KBSettings.defaultEmojis.joined()
                }
            } header: {
                HStack { Text("Emoji next to the keys"); ProBadge() }
            } footer: {
                Text("In one-hand mode, the free space next to the keyboard shows these emoji (up to 24).")
            }
        }
        .navigationTitle("Phrases and emoji")
        .toolbar { EditButton() }
        .onAppear { emojiText = model.settings.emojis.joined() }
        .safeAreaInset(edge: .bottom, spacing: 0) { PreviewDock() }
    }

    private func add() {
        let p = newPhrase.trimmingCharacters(in: .whitespaces)
        guard !p.isEmpty else { return }
        model.settings.phrases.append(p)
        newPhrase = ""
    }
}

extension Character {
    var isEmojiLike: Bool {
        guard let s = unicodeScalars.first else { return false }
        return s.properties.isEmojiPresentation || (s.properties.isEmoji && unicodeScalars.count > 1)
    }
}

// MARK: - Écriture

/// Mention exigée par la licence FUTO Model Weights 1.0 : le produit est « powered by FUTO Swipe » technology.
/// La phrase anglaise reste affichée telle quelle dans toutes les langues, avec la traduction au-dessus.
private var futoCredit: some View {
    let translated = NSLocalizedString("Powered by FUTO Swipe technology.", comment: "Required FUTO Swipe attribution")
    return VStack(alignment: .leading, spacing: 2) {
        Text(translated).font(.caption2)
        if translated != "Powered by FUTO Swipe technology." {
            Text(verbatim: "Powered by FUTO Swipe technology.").font(.caption2)
        }
    }
}

struct TypingView: View {
    @Environment(SettingsModel.self) private var model
    @State private var confirmForget = false
    @State private var showDictation = false
    @State private var neuralTitle = ""
    @State private var neuralDetail = ""

    var body: some View {
        @Bindable var m = model
        List {
            Section {
                Toggle("Auto-correction", isOn: $m.settings.autocorrect)
                Toggle("Slide to type", isOn: $m.settings.glide)
                Toggle("Word suggestions", isOn: $m.settings.suggestions)
                Toggle("Contact names in suggestions", isOn: $m.settings.contactNames)
                Button("Forget learned words", role: .destructive) { confirmForget = true }
                    .confirmationDialog("Forget the words Foldboard learned from your typing?", isPresented: $confirmForget, titleVisibility: .visible) {
                        Button("Forget", role: .destructive) {
                            m.settings.wordsResetAt = Date().timeIntervalSince1970
                            m.settings.hiddenWords = []
                        }
                    } message: {
                        Text("Suggestions start fresh. Tip: press and hold a suggestion to remove just that word.")
                    }
                Toggle("Capital letter at the start of a sentence", isOn: $m.settings.autoCaps)
                Toggle("Double space adds a period", isOn: $m.settings.doubleSpacePeriod)
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Hold a letter for its accents (é, è, à, ç…). Hold delete to erase word by word.")
                    Text("Word lists: FrequencyWords by Hermit Dave, CC BY-SA 4.0.").font(.caption2)
                    Text("Language model: Leipzig Corpora Collection, CC BY 4.0.").font(.caption2)
                    Text("Everyday sentences: Tatoeba, CC BY 2.0 FR.").font(.caption2)
                    futoCredit
                    if !neuralTitle.isEmpty {
                        Text(neuralTitle).font(.caption2)
                        if !neuralDetail.isEmpty { Text(neuralDetail).font(.caption2) }
                    }
                }
            }
            .onAppear {
                let s = NeuralSwipe.userFacingStatus()
                neuralTitle = s.title
                neuralDetail = s.detail
            }

            Section {
                NavigationLink { RemovedWordsView().fullScreenDuo() } label: {
                    LabeledContent {
                        Text(m.settings.hiddenWords.count, format: .number)
                    } label: {
                        Label("Removed suggestions", systemImage: "eye.slash")
                    }
                }
                NavigationLink { CapitalNamesView().fullScreenDuo() } label: {
                    LabeledContent {
                        Text(m.settings.capitalNames.count, format: .number)
                    } label: {
                        Label("Names to capitalize", systemImage: "textformat.size.larger")
                    }
                }
                NavigationLink { MyWordsView().fullScreenDuo() } label: {
                    LabeledContent {
                        Text(m.settings.myWords.count, format: .number)
                    } label: {
                        Label("My words", systemImage: "text.book.closed")
                    }
                }
            } footer: {
                Text("Words Foldboard never corrects. When you undo the correction of the same word twice, it's added here.")
            }

            Section {
                Toggle("Dictation key", isOn: $m.settings.dictationKey)
                if m.settings.dictationKey {
                    Toggle("Mic next to return", isOn: $m.settings.micByReturn)
                    if m.settings.micByReturn {
                        Toggle("Hold the mic to dictate", isOn: $m.settings.micHold)
                        if m.settings.micHold {
                            Toggle("Remind me when I just tap the mic", isOn: $m.settings.micHoldHint)
                        }
                    }
                    if m.settings.translateKey {
                        Toggle("Translate what I say", isOn: $m.settings.dictTranslate)
                    }
                    Button("Turn on dictation now") {
                        DictationService.shared.startSession()
                        showDictation = true
                    }
                    .sheet(isPresented: $showDictation) { DictationView() }
                }
            } footer: {
                Text("A mic above the keys. The first time, Foldboard opens for a moment to turn on the microphone (iOS doesn't let keyboards use it), then you go back and talk. It is transcribed on your iPhone.")
            }

            if m.settings.dictationKey { ParakeetSection() }
            if #available(iOS 18.0, *) { TranslateSection() }

            Section {
                NavigationLink { TapMapView().fullScreenDuo() } label: {
                    Label("Where you tap", systemImage: "hand.point.up.left")
                }
            } footer: {
                Text("The keys adjust to where your thumbs really land.")
            }
            Section {
                Toggle("Foldboard emoji key", isOn: $m.settings.emojiKey)
                Toggle("Show the globe as a smiley", isOn: $m.settings.globeAsEmoji)
                Toggle("Emoji suggestions", isOn: $m.settings.emojiSuggest)
            } header: {
                Text("Emoji")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Prefer Apple’s emoji keyboard with stickers and Genmoji? Hide the Foldboard emoji key, then in Settings › General › Keyboard › Keyboards tap Edit and drag Emoji right below Foldboard: the globe key opens it in one tap.")
                    Text("With the keyboard on one side, “Show the globe as a smiley” makes the smiley button open Apple’s emoji keyboard instead of Foldboard’s.")
                }
            }
            Section {
                Toggle("Save everything I copy", isOn: $m.settings.clipAutoSave)
                if m.settings.clipAutoSave {
                    Button("Stop the “Allow Paste” prompt") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                }
            } header: {
                Text("Clipboard")
            } footer: {
                Text("Off: Foldboard reads what you copied only when you tap Paste or open the clipboard, so iOS doesn’t ask for permission each time you copy. To save everything automatically without that prompt, first choose Allow in iOS Settings › Foldboard › Paste from Other Apps.")
            }
        }
        .navigationTitle("Typing")
        .safeAreaInset(edge: .bottom, spacing: 0) { PreviewDock() }
    }
}

// MARK: - Foldboard Pro

struct ProView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 40))
                        .foregroundStyle(Color.accentColor)
                    Text("Foldboard Pro").font(.largeTitle.bold())
                    VStack(alignment: .leading, spacing: 12) {
                        feature("rectangle.split.2x1", "Two hands", "Two halves at both edges of the open Duo.")
                        feature("hand.raised.fingers.spread", "Follows your hand", "The keyboard comes to the hand holding the phone, or splits for two hands.")
                        feature("paintpalette", "Colors and fonts", "8 color themes and 4 fonts.")
                        feature("text.bubble", "Your phrases and emoji", "Write your usual phrases in one tap.")
                        feature("waveform", "Sounds, vibrations, swipe", "Pick the sound, the vibration strength and the cursor speed.")
                    }
                    Text("One-hand left and right, full width, AZERTY and QWERTY stay free forever.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    if store.access.purchased {
                        Label("Foldboard Pro is unlocked. Thank you!", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                    } else {
                        if store.access.trialStart == nil {
                            Button {
                                Task { await store.buy(KBProducts.trial) }
                            } label: {
                                VStack(spacing: 2) {
                                    Text("Start the 3-day free trial").font(.headline)
                                    Text("Free, nothing renews").font(.caption)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent)
                        } else if store.access.endlessTrial {
                            Text("Test version: Pro stays unlocked.")
                                .font(.subheadline.weight(.semibold))
                        } else if let end = store.access.trialEnd, store.isPro {
                            Text(String(format: NSLocalizedString("Free trial until %@", comment: ""), end.formatted(date: .abbreviated, time: .shortened)))
                                .font(.subheadline.weight(.semibold))
                        }
                        if store.access.trialStart == nil {
                            buyButton.buttonStyle(.bordered)
                        } else {
                            buyButton.buttonStyle(.borderedProminent)
                        }
                        Text("One payment, yours forever. No subscription.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                    if store.busy { ProgressView().frame(maxWidth: .infinity) }
                    if let msg = store.message {
                        Text(msg).font(.footnote).foregroundStyle(.red)
                    }
                    Button("Restore purchases") { Task { await store.restore() } }
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                    if KBBuild.isTest {
                        // Versions TestFlight seulement : voir ce qui se bloque à la fin de l'essai.
                        VStack(alignment: .leading, spacing: 6) {
                            Toggle("Simulate: trial over", isOn: Binding(
                                get: { store.simulatingTrialOver },
                                set: { on in Task { await store.simulateTrialOver(on) } }))
                            Text("Test versions only. The keyboard acts as if the free trial had just ended, with nothing bought. Turn it off to get your real purchases back.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.orange.opacity(0.6)))
                    }
                }
                .padding(24)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task { await store.load() }
        }
    }

    private var buyButton: some View {
        Button {
            Task { await store.buy(KBProducts.pro) }
        } label: {
            Text(buyTitle)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
    }

    private var buyTitle: String {
        let price = store.price(KBProducts.pro) ?? ""
        return price.isEmpty ? NSLocalizedString("Unlock Foldboard Pro", comment: "")
            : String(format: NSLocalizedString("Unlock Foldboard Pro for %@", comment: ""), price)
    }

    private func feature(_ icon: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(Color.accentColor).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

extension KBFont {
    var design: Font.Design {
        switch self {
        case .system: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        case .mono: return .monospaced
        }
    }
}

// MARK: - Étalonnage de la prise en main (clavier qui suit la main)

@Observable
final class TiltReader {
    var roll: Double?
    var incline: Double?
    /// Change à chaque mesure : l'écran relit alors la fenêtre (Duo plié / déplié, rotation).
    var tick = 0
    @ObservationIgnored private let motion = CMMotionManager()

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 20
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            let planar = (g.x * g.x + g.y * g.y).squareRoot()
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
            let a = kbWrap(atan2(g.x, -g.y) * 180 / .pi - kbAngleOffset(scene?.interfaceOrientation))
            let i = asin(max(-1, min(1, -g.z))) * 180 / .pi
            self.roll = planar > 0.2 ? (self.roll.map { kbWrap($0 + kbWrap(a - $0) * 0.2) } ?? a) : nil
            self.incline = self.incline.map { $0 * 0.8 + i * 0.2 } ?? i
            self.tick &+= 1
        }
    }

    func stop() { motion.stopDeviceMotionUpdates() }
}

struct TiltCalibration: View {
    @Environment(SettingsModel.self) private var model
    @State private var reader = TiltReader()

    /// La situation choisie à la main dans la liste (sinon celle détectée).
    @State private var picked: String?

    /// La situation détectée : Duo fermé ou ouvert, portrait ou paysage (d'après la fenêtre active).
    private var detected: String {
        _ = reader.tick
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let window = scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first
        let size = window?.bounds.size ?? scene?.screen.bounds.size ?? .zero
        return KBSettings.context(screen: size, closed: hingeClosed, known: model.settings.screenWidths, native: kbNativeShort())
    }

    /// La charnière du Duo (fermé / ouvert), lue par l'API d'Apple quand elle existe.
    @State private var hingeClosed: Bool?

    /// La situation qu'on étalonne.
    private var context: String { picked ?? detected }

    /// La prise qu'on enregistre (feuille d'étalonnage par la frappe).
    @State private var recordingGrip: KBGrip?

    var body: some View {
        Section {
            HStack {
                Label(contextName(context), systemImage: context.hasPrefix("open") ? "rectangle.portrait.split.2x1" : "iphone")
                    .font(.headline)
                Spacer()
                Text(reader.roll.map { String(format: "%+.0f°", $0) } ?? "—").monospacedDigit().foregroundStyle(.secondary)
            }
            .fullScreenCover(item: $recordingGrip) { g in
                GripRecorder(grip: g, context: context).environment(model)
            }
            button("Right hand", "hand.point.right", grip: .right)
            button("Left hand", "hand.point.left", grip: .left)
            button("Both hands", "hands.clap", grip: .two)
        } header: {
            HStack { Text("Follow your hand"); ProBadge() }
        } footer: {
            Text("For each grip, hold the phone as you usually do and type a short sentence: Foldboard learns how the phone moves under your thumb. Do it closed and open, in portrait and in landscape if you type that way: Foldboard keeps a calibration for each.")
        }

        .onAppear { reader.start() }
        .onDisappear { reader.stop() }
        .modifier(HingeWatch { hingeClosed = $0 })

        Section {
            ForEach(KBSettings.contexts, id: \.self) { c in
                let n = model.settings.calib[c]?.count ?? 0
                Button {
                    picked = c == detected ? nil : c
                } label: {
                    HStack {
                        Image(systemName: c == context ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(c == context ? Color.accentColor : Color.secondary)
                        Text(contextName(c)).foregroundStyle(.primary)
                        if c == detected { Image(systemName: "location.fill").font(.caption).foregroundStyle(Color.accentColor) }
                        Spacer()
                        Text(n == 0 ? NSLocalizedString("Not calibrated", comment: "") : String(format: NSLocalizedString("%lld of 3", comment: ""), n))
                            .foregroundStyle(n == 3 ? .green : .secondary)
                    }
                }
            }
            if !model.settings.calib.isEmpty || !model.settings.learned.isEmpty {
                Button(role: .destructive) {
                    var s = model.settings
                    s.resetCalibration()
                    model.settings = s
                } label: {
                    Label("Reset calibration", systemImage: "arrow.counterclockwise")
                }
            }
        } header: {
            Text("Calibrations")
        } footer: {
            Text("Tap a situation to calibrate it. The arrow shows the one detected right now. For landscape, turn off the rotation lock.")
        }
    }

    private func contextName(_ c: String) -> String {
        switch c {
        case "open-portrait": return NSLocalizedString("Open · portrait", comment: "")
        case "open-landscape": return NSLocalizedString("Open · landscape", comment: "")
        case "closed-landscape": return NSLocalizedString("Closed · landscape", comment: "")
        default: return NSLocalizedString("Closed · portrait", comment: "")
        }
    }

    private func button(_ title: LocalizedStringKey, _ icon: String, grip: KBGrip) -> some View {
        let n = model.settings.taps[context]?[grip.rawValue]?.count ?? 0
        let done = n >= GripRecorder.needed || (n == 0 && model.settings.calib[context]?[grip.rawValue] != nil)
        return Button {
            recordingGrip = grip
        } label: {
            HStack {
                Label(title, systemImage: icon)
                Spacer()
                if n >= GripRecorder.needed {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                } else if done {
                    Text("Redo").font(.footnote).foregroundStyle(.orange)
                } else {
                    Text("Calibrate").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Suit la charnière du Duo : fermé (true), ouvert (false), inconnue (nil).
struct HingeWatch: ViewModifier {
    let action: (Bool?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                switch context.hinge?.status {
                case .closed?: action(true)
                case .partiallyOpen?, .fullyOpen?: action(false)
                default: action(nil)
                }
            }
        } else {
            content
        }
    }
}

extension KBGrip: Identifiable {
    var id: String { rawValue }
}

/// L'étalonnage par la frappe : on tient le téléphone comme d'habitude et on tape une petite phrase.
/// Chaque appui enregistre comment le téléphone bouge sous le pouce, son inclinaison, la position et la taille du toucher.
struct GripRecorder: View {
    let grip: KBGrip
    let context: String
    @Environment(SettingsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var samples: [[Double]] = []
    @State private var kbWidth: CGFloat = 0
    @State private var swipes: [[Double]] = []
    static let needed = 16
    /// Puis quelques glissements du pouce vers le haut (le geste le plus sûr pour reconnaître la main).
    private var swipesNeeded: Int { grip == .two ? 0 : 5 }
    private var typingDone: Bool { samples.count >= Self.needed }
    private var allDone: Bool { typingDone && swipes.count >= swipesNeeded }

    private var fr: Bool { Locale.current.language.languageCode?.identifier == "fr" }

    private var title: LocalizedStringKey {
        switch grip {
        case .right: return "Right hand"
        case .left: return "Left hand"
        case .two: return "Both hands"
        }
    }

    private var instruction: LocalizedStringKey {
        switch grip {
        case .right: return "Hold the phone in your right hand and type with your right thumb."
        case .left: return "Hold the phone in your left hand and type with your left thumb."
        case .two: return "Hold the phone with both hands and type with both thumbs."
        }
    }

    private var sentence: String {
        fr ? "bonjour, je tape avec mon pouce sur foldboard" : "hello, i am typing with my thumb on foldboard"
    }

    /// Toute la largeur pendant l'enregistrement : des appuis partout, quelle que soit la main.
    private var recordSettings: KBSettings {
        var s = model.settings
        s.mode = .full
        s.autocorrect = false
        return s
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(title).font(.title2.bold())
                    Spacer()
                    Button("Cancel") { dismiss() }
                }
                Text(instruction).foregroundStyle(.secondary)
                if typingDone && swipesNeeded > 0 {
                    Label("Now slide your thumb up across the keys, 5 times, holding the phone the same way.", systemImage: "hand.draw")
                        .font(.title3.weight(.semibold))
                        .padding(.vertical, 4)
                } else {
                    Text(sentence)
                        .font(.title3.weight(.semibold))
                        .padding(.vertical, 4)
                }
                Text(text.isEmpty ? " " : text)
                    .font(.body.monospaced())
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground)))
                ProgressView(value: Double(min(samples.count, Self.needed) + min(swipes.count, swipesNeeded)),
                             total: Double(Self.needed + swipesNeeded))
                Text(allDone ? NSLocalizedString("Done! You can keep typing to improve it, or save.", comment: "")
                     : typingDone ? String(format: NSLocalizedString("%lld of %lld slides", comment: ""), swipes.count, swipesNeeded)
                     : String(format: NSLocalizedString("%lld of %lld taps", comment: ""), samples.count, Self.needed))
                    .font(.footnote).foregroundStyle(.secondary)
                Button {
                    var s = model.settings
                    s.setTaps(samples, grip: grip.rawValue, context: context)
                    if kbWidth > 50 { s.widths[context] = Double(kbWidth) }
                    if !swipes.isEmpty {
                        var c = s.swipes[context] ?? [:]
                        c[grip.rawValue] = Array(swipes.suffix(12))
                        s.swipes[context] = c
                    }
                    model.settings = s
                    dismiss()
                } label: {
                    Text("Save").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!allDone)
            }
            .padding(20)
            Spacer(minLength: 0)
            KeyboardPreview(settings: recordSettings, pro: true, text: $text, record: grip, onSample: { f in
                samples.append(f)
                if samples.count > 30 { samples.removeFirst() }
            }, onSwipe: { f in
                if typingDone { swipes.append(f) }
            })
            .frame(height: KeyboardPreview.height(recordSettings))
            .ignoresSafeArea(.container, edges: .horizontal)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { kbWidth = $0 }
        }
        .interactiveDismissDisabled(!samples.isEmpty && !allDone)
        .fullScreenDuo()
    }
}


/// La dictée Parakeet : télécharger le modèle (une fois), l'utiliser ou non, le supprimer.
struct ParakeetSection: View {
    private let model = ParakeetModel.shared
    @State private var confirmDelete = false

    var body: some View {
        Section {
            switch model.state {
            case .absent:
                Button {
                    model.download()
                } label: {
                    Label("Download Parakeet (\(ParakeetModel.approxMB) MB)", systemImage: "arrow.down.circle")
                }
            case .downloading(let f):
                VStack(alignment: .leading, spacing: 8) {
                    ProgressView(value: f) {
                        Text("Downloading… Keep Foldboard open.")
                    } currentValueLabel: {
                        Text(f, format: .percent.precision(.fractionLength(0)))
                    }
                    Button("Cancel", role: .cancel) { model.cancelDownload() }
                        .font(.footnote)
                }
            case .preparing:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Preparing Parakeet for your iPhone…")
                }
            case .installed:
                Toggle("Use Parakeet", isOn: Binding(get: { model.enabled }, set: { model.enabled = $0 }))
                Button("Delete the model", role: .destructive) { confirmDelete = true }
                    .confirmationDialog("Delete Parakeet?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete the model", role: .destructive) { model.delete() }
                    } message: {
                        Text("Dictation goes back to Apple's. You can download Parakeet again later.")
                    }
            case .failed:
                Text("The download didn't finish. Try again on Wi-Fi.")
                    .foregroundStyle(.secondary)
                Button {
                    model.download()
                } label: {
                    Label("Try again", systemImage: "arrow.clockwise")
                }
            }
        } header: {
            Text("Parakeet dictation")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("More accurate dictation in 25 European languages, with punctuation, still on your iPhone. Download it once on Wi-Fi; until then, Foldboard uses Apple's dictation.")
                Text(verbatim: "Parakeet TDT 0.6B v3 © NVIDIA (CC BY 4.0) · FluidAudio (Apache 2.0)")
                    .font(.caption2)
            }
        }
    }
}


// MARK: - Traduire

/// Les deux langues de la traduction (dictée traduite et bouton 🌐 de la barre), et leur téléchargement : le clavier
/// ne peut pas télécharger de langue lui-même, l'app le fait une fois.
@available(iOS 18.0, *)
struct TranslateSection: View {
    @Environment(SettingsModel.self) private var model
    @State private var config: TranslationSession.Configuration?
    @State private var status = ""

    var body: some View {
        @Bindable var m = model
        Section {
            Toggle("🌐 Translate button", isOn: $m.settings.translateKey)
            Picker("First language", selection: Binding(get: { m.settings.translatePair.first ?? "fr" },
                                                       set: { m.settings.translatePair = [$0, m.settings.translatePair.last ?? "en"] })) {
                ForEach(KBTranslate.languages, id: \.self) { Text(KBTranslate.name($0)).tag($0) }
            }
            Picker("Second language", selection: Binding(get: { m.settings.translatePair.last ?? "en" },
                                                        set: { m.settings.translatePair = [m.settings.translatePair.first ?? "fr", $0] })) {
                ForEach(KBTranslate.languages, id: \.self) { Text(KBTranslate.name($0)).tag($0) }
            }
            Button("Download these languages") {
                let p = m.settings.translatePair
                status = ""
                config = TranslationSession.Configuration(source: Locale.Language(identifier: p[0]), target: Locale.Language(identifier: p[1]))
            }
            if !status.isEmpty { Text(status).font(.footnote).foregroundStyle(.secondary) }
        } header: {
            Text("Translate")
        } footer: {
            Text("Speak in one language, it's written in the other. Or tap 🌐 in the keyboard to translate what you typed (hold it to pick another language). Everything stays on your iPhone.")
        }
        .translationTask(config) { session in
            do {
                try await session.prepareTranslation()
                await MainActor.run { status = String(localized: "Ready: translation works in the keyboard.") }
            } catch {
                await MainActor.run { status = error.localizedDescription }
            }
        }
    }
}
