import SwiftUI
import UIKit

// L'allure de Rosace : couleurs, tailles de texte et petits composants partagés par tous les écrans.

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32) { self.init(UIColor(hex: hex)) }

    /// Une couleur pour le mode clair, une autre pour le mode sombre.
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

enum Theme {
    static let bg = Color.dyn(0xFAFAFA, 0x101114)
    static let card = Color.dyn(0xFFFFFF, 0x1B1C20)
    static let group = Color.dyn(0xF2F2F7, 0x08080A)
    static let ink = Color.dyn(0x1B2130, 0xF2F3F5)
    static let ink2 = Color.dyn(0x62666F, 0xA6AAB3)
    static let ink3 = Color.dyn(0xA3A6AD, 0x6C7079)
    static let line = Color.dyn(0xE6E7EA, 0x2B2C32)
    static let seg = Color.dyn(0xECEDEF, 0x25262B)
    static let segOn = Color.dyn(0xFFFFFF, 0x3D3E46)
    static let accent = Color.dyn(0x3661E3, 0x5F86F7)
    static let accentSoft = Color.dyn(0xDDE4F6, 0x232D4A)
    static let orange = Color.dyn(0xC4812F, 0xE0A050)
    static let orangeSoft = Color.dyn(0xF5E6D5, 0x3A2E1F)
    static let red = Color.dyn(0xD9534F, 0xF07A75)
    static let blue = Color.dyn(0x3F7FC6, 0x6FA8E8)
    static let purple = Color.dyn(0x775C86, 0xA98CB8)
    static let wheel = Color.dyn(0xFFFFFF, 0x2A2B31)

    /// La palette des tags. Le rang 0 est le violet doux par défaut.
    static let tagColors: [Color] = [
        Color.dyn(0x775C86, 0x9A7EAB), Color.dyn(0x9C596A, 0xC27A8B), Color.dyn(0x3661E3, 0x5F86F7),
        Color.dyn(0x3E8C86, 0x58ADA6), Color.dyn(0x5A8F4E, 0x7BB36E), Color.dyn(0xB5852F, 0xD6A64E),
        Color.dyn(0x5D6B82, 0x8795AD), Color.dyn(0xC96A4B, 0xE48B6C), Color.dyn(0xC2453D, 0xE8736B),
        Color.dyn(0xB8508A, 0xDB7BB0), Color.dyn(0x2F7FB0, 0x5CA9D8), Color.dyn(0x8A6244, 0xB58B69),
    ]
    /// Leurs noms, dans le même ordre : pour VoiceOver.
    static var tagColorNames: [String] {
        [L("Violet"), L("Bordeaux"), L("Bleu"), L("Turquoise"), L("Vert"), L("Ocre"),
         L("Gris"), L("Orange"), L("Rouge"), L("Rose"), L("Bleu ciel"), L("Marron")]
    }

    static func tagColor(_ index: Int) -> Color { tagColors[((index % tagColors.count) + tagColors.count) % tagColors.count] }

    /// Agrandissement des textes (réglage « Aa »).
    static var scale: CGFloat = 1

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size * scale, weight: weight)
    }

    static func kindIcon(_ kind: Kind) -> String {
        switch kind {
        case .event: return "calendar"
        case .todo: return "checklist"
        case .memo: return "note.text"
        case .deadline: return "hourglass"
        }
    }

    static func kindName(_ kind: Kind) -> String {
        switch kind {
        case .event: return L("Rendez-vous")
        case .todo: return L("Tâche")
        case .memo: return L("Note")
        case .deadline: return L("Échéance")
        }
    }

    static func kindColor(_ kind: Kind) -> Color {
        switch kind {
        case .event: return accent
        case .todo, .deadline: return orange
        case .memo: return ink2
        }
    }
}

// MARK: - L'écran

/// Ce que l'on sait de l'écran : sa taille, ses marges, et l'appareil photo à contourner sur l'iPhone Duo fermé.
struct ScreenInfo: Equatable {
    var size = CGSize(width: 393, height: 852)
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    /// La marge au pied de l'écran lui-même ; `bottom` est celle de la page, nulle quand le clavier est sorti.
    var foot: CGFloat = 0
    var keyboard = false
    var camera: CGRect?
    var duo = false
    /// La hauteur de la fenêtre entière (celle de `size` diminue quand le clavier est sorti).
    var windowHeight: CGFloat = 852
    /// Mode gaucher : le bouton rond, la rosace et la navigation sont à gauche.
    var lefty = false

    /// Sur l'iPad, le coin de la fenêtre se tire pour la rétrécir : le bouton rond se tient plus haut, sinon glisser depuis lui
    /// vers un secteur rétrécissait la fenêtre.
    static let lift: CGFloat = UIDevice.current.userInterfaceIdiom == .pad && Launch.size == nil ? 64 : 0

    /// Assez large pour deux volets et la colonne de navigation (iPhone Duo ouvert, iPad).
    var wide: Bool { size.width >= 700 && windowHeight >= 480 }
    /// La colonne de navigation : à côté des deux volets, ou d'une seule page quand l'iPhone Duo ouvert est tenu droit.
    var rail: Bool { wide || (size.width >= 600 && windowHeight >= 700) }
    var railWidth: CGFloat { rail ? 84 : 0 }
    /// Où commence la page : après la colonne de navigation quand elle est à gauche.
    var pageX: CGFloat { lefty ? railWidth : 0 }

    /// L'appareil photo, s'il est dans le coin en haut à droite : l'en-tête se glisse à sa gauche.
    var cornerCamera: CGRect? {
        guard let c = camera, c.minY < 90, c.midX > size.width * 0.6, c.minX > 200 else { return nil }
        return c
    }

    /// Marge au-dessus de la première rangée (44 points de haut) d'un écran étroit.
    var headerTop: CGFloat {
        if wide { return duo ? 20 : max(top, 14) }
        if let c = cornerCamera { return max(8, c.midY - 22) }
        return max(top + 2, duo ? 18 : 0)          // sous la petite heure du coin
    }

    /// Place à laisser à droite de cette première rangée.
    var headerTrailing: CGFloat {
        if !wide, let c = cornerCamera { return size.width - c.minX + 6 }
        return 16
    }

    var bottomPad: CGFloat { max(bottom, 12) }

    /// Le centre du bouton rond : dans le coin du pouce, ou au pied de la colonne de navigation.
    var fabCenter: CGPoint {
        let edge = rail ? railWidth / 2 : 34
        let y = rail ? max(size.height, windowHeight) - max(foot - 8, 18) - 25 : size.height - max(bottom, 16) - 25
        return CGPoint(x: lefty ? edge : size.width - edge, y: y - ScreenInfo.lift)
    }

    /// La rosace, à côté du bouton rond. Le dessin et le doigt qui relâche se servent de la même.
    func wheel(outer: Int) -> WheelGeometry {
        WheelGeometry.place(in: size, bottomInset: bottom + ScreenInfo.lift, mirrored: lefty, outerCount: outer)
    }

    /// Marge à garder sous une liste pour que le bouton rond ne cache rien.
    var listBottom: CGFloat { rail ? max(bottom, 16) + 8 : max(bottom, 16) + 76 + ScreenInfo.lift }

    /// Les deux écrans de l'iPhone Duo sont presque carrés ; un iPhone classique est bien plus allongé.
    static func looksLikeDuo(_ size: CGSize) -> Bool {
        let short = min(size.width, size.height), long = max(size.width, size.height)
        guard short > 0, UIDevice.current.userInterfaceIdiom == .phone || Launch.size != nil else { return false }
        return short >= 430 && long / short < 1.75
    }
}

private struct ScreenKey: EnvironmentKey { static let defaultValue = ScreenInfo() }
private struct PadLayerKey: EnvironmentKey { static let defaultValue = 0 }
private struct PadClipKey: EnvironmentKey { static let defaultValue: ClipBox? = nil }

extension EnvironmentValues {
    var screen: ScreenInfo {
        get { self[ScreenKey.self] }
        set { self[ScreenKey.self] = newValue }
    }
    /// L'étage où se trouve une vue : le pavé virtuel touche l'étage le plus haut sous le pointeur.
    var padLayer: Int {
        get { self[PadLayerKey.self] }
        set { self[PadLayerKey.self] = newValue }
    }
    var padClip: ClipBox? {
        get { self[PadClipKey.self] }
        set { self[PadClipKey.self] = newValue }
    }
}

// MARK: - Boutons

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.24, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Le bouton de Rosace : se touche au doigt, et aussi avec le pointeur du pavé virtuel.
struct Tap<Label: View>: View {
    let action: () -> Void
    /// L'appui long du pointeur. Au doigt, c'est le menu de la ligne (Actions.swift).
    var hold: (() -> Void)?
    let label: () -> Label

    init(_ action: @escaping () -> Void, hold: (() -> Void)? = nil, @ViewBuilder label: @escaping () -> Label) {
        self.action = action
        self.hold = hold
        self.label = label
    }

    var body: some View {
        Button { action() } label: {
            label().contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .padTarget(tap: action, hold: hold)
    }
}

enum Haptic {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func bump() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func tick() { UISelectionFeedbackGenerator().selectionChanged() }
    static func done() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

extension Item {
    /// La couleur choisie pour cet élément, si on lui en a donné une.
    var ownTint: Color? { color.map { Theme.tagColor($0) } }
}

extension Store {
    /// La couleur d'un élément : celle qu'on lui a choisie, sinon celle de son premier tag. Nil : celle de son type.
    func tint(_ item: Item) -> Color? { item.ownTint ?? tags(of: item).first.map { Theme.tagColor($0.color) } }
}

/// Un sélecteur à segments : fond gris, segment choisi en blanc.
struct Segmented<T: Hashable>: View {
    /// Les choix : la valeur et son nom.
    let options: [(T, String)]
    let selected: T
    var stretch = false
    let onSelect: (T) -> Void
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let on = option.0 == selected
                Tap({ if !on { Haptic.tick(); onSelect(option.0) } }) {
                    Text(option.1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .font(Theme.font(13.5, on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.ink : Theme.ink2)
                        .padding(.horizontal, stretch ? 3 : 11)
                        .frame(maxWidth: stretch ? .infinity : nil)
                        .frame(height: 27)
                        .background {
                            // La même pastille blanche va d'un choix à l'autre.
                            if on {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Theme.segOn)
                                    .shadow(color: .black.opacity(0.13), radius: 2, y: 1)
                                    .matchedGeometryEffect(id: "choix", in: space)
                            }
                        }
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(calm ? nil : .spring(response: 0.3, dampingFraction: 0.82), value: selected)
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.seg))
    }
}

/// Un interrupteur dessiné ici, pour que le pointeur du pavé puisse le basculer.
struct Switch: View {
    /// Ce que VoiceOver lit.
    let label: String
    let on: Bool
    let toggle: () -> Void

    init(_ label: String, on: Bool, toggle: @escaping () -> Void) {
        self.label = label
        self.on = on
        self.toggle = toggle
    }

    var body: some View {
        Tap({ Haptic.tick(); toggle() }) {
            Capsule()
                .fill(on ? Theme.accent : Theme.ink3.opacity(0.55))
                .frame(width: 50, height: 30)
                .overlay(alignment: on ? .trailing : .leading) {
                    Circle().fill(Color.white).frame(width: 26, height: 26).padding(2)
                        .shadow(color: .black.opacity(0.18), radius: 1.5, y: 1)
                }
                .animation(.easeOut(duration: 0.16), value: on)
        }
        .accessibilityRepresentation { Toggle(label, isOn: Binding(get: { on }, set: { _ in toggle() })) }
    }
}

enum Keyboard {
    static func hide() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    /// On vient d'entrer dans un champ déjà rempli : si le curseur s'est posé tout au début, il va à la fin, là où l'on
    /// veut écrire. Posé ailleurs par le doigt, il ne bouge pas.
    static func caretToEnd() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            guard let field = UIResponder.active as? (UIResponder & UITextInput), field.hasText,
                  let caret = field.selectedTextRange, caret.isEmpty,
                  field.compare(caret.start, to: field.beginningOfDocument) == .orderedSame else { return }
            field.selectedTextRange = field.textRange(from: field.endOfDocument, to: field.endOfDocument)
        }
    }

    /// Garde la ligne que l'on écrit au-dessus du clavier. iOS amène un champ à l'écran quand on y entre, mais la page ne
    /// suit plus quand le texte passe à la ligne : au bout de quelques lignes, on écrirait sans voir.
    static func showCaret(after delay: TimeInterval = 0.05) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard let field = UIResponder.active as? (UIView & UITextInput), let caret = field.selectedTextRange?.end else { return }
            var parent = field.superview
            while let view = parent, !(view is UIScrollView) { parent = view.superview }
            guard let page = parent as? UIScrollView else { return }
            let line = field.caretRect(for: caret)
            guard !line.isNull, !line.isInfinite, line.height > 0 else { return }
            page.scrollRectToVisible(field.convert(line, to: page).insetBy(dx: 0, dy: -18), animated: true)
        }
    }
}

extension UIResponder {
    private static weak var answered: UIResponder?

    /// Ce qui reçoit les touches du clavier en ce moment.
    static var active: UIResponder? {
        answered = nil
        UIApplication.shared.sendAction(#selector(UIResponder.rosaceAnswer), to: nil, from: nil, for: nil)
        return answered
    }

    @objc private func rosaceAnswer() { UIResponder.answered = self }
}

/// Le rond à cocher d'une tâche.
struct CheckCircle: View {
    let done: Bool
    var color: Color = Theme.orange
    var size: CGFloat = 22
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            Circle().strokeBorder(color, lineWidth: 1.8)
            Circle().fill(color)
                .scaleEffect(done ? 1 : 0.2)
                .opacity(done ? 1 : 0)
                .animation(calm ? nil : .spring(response: 0.3, dampingFraction: 0.55), value: done)
            Tick()
                .trim(from: 0, to: done ? 1 : 0)
                .stroke(Color.white, style: StrokeStyle(lineWidth: max(1.6, size * 0.11), lineCap: .round, lineJoin: .round))
                .frame(width: size * 0.44, height: size * 0.33)
                .opacity(done ? 1 : 0)
                .animation(calm ? nil : .easeOut(duration: 0.22).delay(done ? 0.08 : 0), value: done)
        }
        .frame(width: size, height: size)
    }
}

/// Une pastille : icône et texte sur un fond doux.
struct Pill: View {
    let text: String
    var icon: String?
    var color: Color = Theme.accent
    var filled = false
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(Theme.font(size - 1.5, .semibold)) }
            Text(text).font(Theme.font(size, .semibold)).lineLimit(1)
        }
        .foregroundStyle(filled ? Color.white : color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(filled ? color : color.opacity(0.16)))
    }
}

struct TagPill: View {
    let tag: Tag

    var body: some View {
        Pill(text: tag.name, icon: "tag.fill", color: Theme.tagColor(tag.color))
    }
}

extension View {
    /// Une carte : fond blanc, coins ronds, filet fin.
    func card(radius: CGFloat = 14, border: Color = Theme.line) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(border, lineWidth: 1))
    }
}

/// Le titre gris d'une section.
struct SectionTitle: View {
    let text: String
    var icon: String?
    var color: Color = Theme.ink3

    var body: some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).font(Theme.font(13, .semibold)) }
            Text(text).font(Theme.font(12.5, .semibold))
        }
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Une liste qui défile, et que le pavé virtuel sait reconnaître sous son pointeur.
struct Scroller<Content: View>: View {
    var bottom: CGFloat = 0
    let content: () -> Content
    @State private var clip = ClipBox()

    init(bottom: CGFloat = 0, @ViewBuilder content: @escaping () -> Content) {
        self.bottom = bottom
        self.content = content
    }

    var body: some View {
        ScrollView(.vertical) {
            content().padding(.bottom, bottom)
        }
        .environment(\.padClip, clip)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { clip.rect = $0 }
    }
}

/// Le message quand une liste est vide.
struct EmptyNote: View {
    let icon: String
    let title: String
    var text: String = ""

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 30, weight: .light)).foregroundStyle(Theme.ink3)
            Text(title).font(Theme.font(15, .semibold)).foregroundStyle(Theme.ink2)
            if !text.isEmpty {
                Text(text).font(Theme.font(13)).foregroundStyle(Theme.ink3).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 36)
        .frame(maxWidth: .infinity)
    }
}
