import SwiftUI

// La rosace : un appui sur le bouton rond ouvre deux anneaux de fonctions sous le pouce. L'anneau du centre crée
// (rendez-vous, tâche, note, scan, saisie) ; l'anneau extérieur mène aux écrans. On touche un secteur, ou l'on
// glisse depuis le bouton et l'on relâche dessus. Un second appui sur le bouton passe au pavé virtuel.

struct WheelItem: Equatable {
    let action: WheelAction
    let icon: String
    let label: String
}

enum WheelMenu {
    /// L'anneau du centre, à partir du haut, dans le sens des aiguilles d'une montre.
    static var inner: [WheelItem] {
        [
            WheelItem(action: .newEvent, icon: "calendar.badge.plus", label: L("Rendez-vous")),
            WheelItem(action: .newTodo, icon: "checklist", label: L("Tâche")),
            WheelItem(action: .newMemo, icon: "note.text.badge.plus", label: L("Note")),
            WheelItem(action: .scan, icon: "doc.viewfinder", label: L("Scan")),
            WheelItem(action: .input, icon: "text.bubble", label: L("Saisie")),
            WheelItem(action: .today, icon: "calendar.day.timeline.left", label: L("Aujourd’hui|aller")),
        ]
    }

    /// L'anneau extérieur, à partir du côté du bouton : les vues du calendrier, puis les écrans.
    /// La vue et l'écran où l'on se trouve déjà n'y figurent pas.
    static func outer(screen: Screen, mode: CalMode) -> [WheelItem] {
        var items: [WheelItem] = []
        let onCalendar = screen == .calendar
        if !(onCalendar && mode == .list) { items.append(WheelItem(action: .list, icon: "list.bullet", label: L("Liste"))) }
        if !(onCalendar && mode == .week) { items.append(WheelItem(action: .week, icon: "rectangle.split.3x1", label: L("Semaine"))) }
        if !(onCalendar && mode == .month) { items.append(WheelItem(action: .month, icon: "calendar", label: L("Mois"))) }
        if !(onCalendar && mode == .tags) { items.append(WheelItem(action: .byTag, icon: "tag", label: L("Par tag"))) }
        if screen != .home { items.append(WheelItem(action: .home, icon: "house", label: L("Accueil"))) }
        if screen != .inbox { items.append(WheelItem(action: .inbox, icon: "tray", label: L("Boîte"))) }
        if screen != .notes { items.append(WheelItem(action: .notes, icon: "checklist", label: L("Tâches et notes"))) }
        if screen != .deadlines { items.append(WheelItem(action: .deadlines, icon: "square.grid.2x2", label: L("Échéances"))) }
        items.append(WheelItem(action: .datePad, icon: "dpad", label: L("Dates|rosace")))
        if screen != .settings { items.append(WheelItem(action: .settings, icon: "gearshape", label: L("Réglages"))) }
        return Array(items.prefix(9))
    }
}

struct SectorShape: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path
    }
}

struct WheelLayer: View {
    @Environment(UI.self) private var ui
    @Environment(\.screen) private var screen

    var body: some View {
        let inner = WheelMenu.inner
        let outer = WheelMenu.outer(screen: ui.screen, mode: ui.calMode)
        let geo = WheelGeometry.place(in: screen.size, bottomInset: screen.bottom, mirrored: screen.lefty,
                                      outerCount: outer.count)
        let hot: WheelHit = ui.wheelDrag.map { geo.hit($0, loose: true) } ?? WheelHit.outside
        let fab = screen.fabCenter
        let anchor = UnitPoint(x: fab.x / max(1, screen.size.width), y: fab.y / max(1, screen.size.height))

        ZStack(alignment: .topLeading) {
          if ui.wheel {
            Color.black.opacity(0.3)
                .contentShape(Rectangle())
                .onTapGesture { ui.closeWheel() }
                .transition(.opacity)
            WheelPetals(inner: inner, outer: outer, geo: geo, hot: hot)
                .transition(.asymmetric(insertion: .opacity, removal: .scale(scale: 0.35, anchor: anchor).combined(with: .opacity)))
          }
        }
        .frame(width: screen.size.width, height: screen.size.height, alignment: .topLeading)
        // Le doigt passe sur un autre secteur : on le sent et on l'entend, sans avoir à regarder.
        .onChange(of: hot) { _, new in
            guard ui.wheelDrag != nil else { return }
            switch new {
            case .inner(let i) where i < inner.count: brush(i)
            case .outer(let j) where j < outer.count: brush(j)
            default: break
            }
        }
    }

    private func brush(_ rank: Int) {
        Haptic.tick()
        Sound.sector(rank).play()
    }
}

/// Les secteurs, leurs icônes et le mot d'aide. À l'ouverture, ils éclosent l'un après l'autre depuis le moyeu.
private struct WheelPetals: View {
    let inner: [WheelItem]
    let outer: [WheelItem]
    let geo: WheelGeometry
    let hot: WheelHit
    @Environment(UI.self) private var ui
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var bloomed = false

    /// Le retard de chaque pétale : l'anneau du centre d'abord, puis l'autre, dans le sens de la montre.
    private func spring(_ rank: Int, inner: Bool) -> Animation? {
        calm ? nil : .spring(response: 0.38, dampingFraction: 0.74).delay(Double(rank) * 0.014 + (inner ? 0 : 0.05))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Les secteurs
            ZStack(alignment: .topLeading) {
                ForEach(inner.indices, id: \.self) { i in petal(inner[i], .inner(i), i, inner: true) }
                ForEach(outer.indices, id: \.self) { j in petal(outer[j], .outer(j), j, inner: false) }
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.18), radius: 10, y: 3)

            // Les icônes et les noms
            ForEach(inner.indices, id: \.self) { i in
                label(inner[i], width: 62 * geo.scale, on: hot == .inner(i), scale: geo.scale)
                    .scaleEffect(bloomed ? 1 : 0.5)
                    .opacity(bloomed ? 1 : 0)
                    .animation(spring(i + 4, inner: true), value: bloomed)
                    .position(geo.innerLabel(i))
            }
            ForEach(outer.indices, id: \.self) { j in
                label(outer[j], width: 58 * geo.scale, on: hot == .outer(j), scale: geo.scale)
                    .scaleEffect(bloomed ? 1 : 0.5)
                    .opacity(bloomed ? 1 : 0)
                    .animation(spring(j + 4, inner: false), value: bloomed)
                    .position(geo.outerLabel(j))
            }

            // Le moyeu : fermer
            Button { ui.closeWheel() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15 * geo.scale, weight: .semibold))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 34 * geo.scale, height: 34 * geo.scale)
                    .background(Circle().fill(Theme.wheel))
                    .frame(width: 2 * geo.hub, height: 2 * geo.hub)
                    .contentShape(Circle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(L("Fermer"))
            .position(geo.center)

            // Le mot d'aide, au-dessus
            Text(hint(hot, inner: inner, outer: outer))
                .font(Theme.font(13, .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(Theme.wheel).shadow(color: .black.opacity(0.15), radius: 6, y: 2))
                .position(x: geo.center.x, y: max(24, geo.center.y - geo.r4 - 26))
                .allowsHitTesting(false)
        }
        .onAppear { bloomed = true }
    }

    private func petal(_ item: WheelItem, _ place: WheelHit, _ rank: Int, inner: Bool) -> some View {
        let shape = PetalShape(geo: geo, inner: inner, index: rank, bloom: bloomed ? 1 : 0)
        return shape
            .fill(hot == place ? Theme.accentSoft : Theme.wheel)
            .contentShape(PetalShape(geo: geo, inner: inner, index: rank, bloom: 1))
            .onTapGesture { ui.perform(item.action) }
            .opacity(bloomed ? 1 : 0)
            .animation(spring(rank, inner: inner), value: bloomed)
            .accessibilityHidden(true)
    }

    private func hint(_ hot: WheelHit, inner: [WheelItem], outer: [WheelItem]) -> String {
        switch hot {
        case .inner(let i) where i < inner.count: return inner[i].label
        case .outer(let j) where j < outer.count: return outer[j].label
        default: return ui.wheelDrag == nil ? L("Touchez pour lancer") : L("Relâchez sur un secteur")
        }
    }

    /// L'icône et le nom d'un secteur. C'est ce que lit VoiceOver : son cadre tombe toujours au milieu du secteur.
    private func label(_ item: WheelItem, width: CGFloat, on: Bool, scale: CGFloat) -> some View {
        VStack(spacing: 3 * scale) {
            Image(systemName: item.icon)
                .font(.system(size: 19 * scale, weight: .medium))
                .frame(height: 22 * scale)
            Text(item.label)
                .font(.system(size: 10.5 * scale, weight: .semibold))
                .multilineTextAlignment(.center)
                .lineLimit(item.label.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(on ? Theme.accent : Theme.ink)
        .frame(width: width)
        .contentShape(.interaction, Circle())
        .onTapGesture { ui.perform(item.action) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { ui.perform(item.action) }
    }
}

/// Le bouton rond. Un appui : la rosace. Un second appui : le pavé virtuel. Glisser : choisir sans lever le doigt.
struct FloatingButton: View {
    @Environment(UI.self) private var ui
    @Environment(\.screen) private var screen
    @State private var pressed = false
    @GestureState private var touching = false

    var body: some View {
        let center = screen.fabCenter
        Circle()
            .fill(Theme.accent)
            .overlay(Circle().fill(Color.black.opacity(ui.wheel ? 0.22 : 0)))
            .overlay(
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.white)
            )
            .frame(width: 50, height: 50)
            .shadow(color: Theme.accent.opacity(0.4), radius: 8, y: 4)
            .scaleEffect(pressed ? 0.92 : 1)
            .contentShape(Circle().inset(by: -6))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .updating($touching) { _, state, _ in state = true }
                    .onChanged { value in
                        pressed = true
                        let dx = value.translation.width, dy = value.translation.height
                        if ui.wheelDrag != nil || (dx * dx + dy * dy).squareRoot() > 14 {
                            if !ui.wheel { ui.openWheel() }
                            ui.wheelDrag = value.location
                        }
                    }
                    .onEnded { value in
                        pressed = false
                        if ui.wheelDrag != nil {
                            release(at: value.location)
                        } else if ui.wheel {
                            ui.openPad(in: screen.size)
                        } else {
                            ui.openWheel()
                        }
                    }
            )
            .onChange(of: touching) { _, now in
                // iOS a repris le doigt (retour à l'écran d'accueil) : le bouton se relâche sans rien lancer.
                guard !now else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    guard pressed else { return }
                    pressed = false
                    ui.wheelDrag = nil
                }
            }
            .accessibilityElement()
            .accessibilityLabel(ui.wheel ? L("Pavé virtuel") : L("Ouvrir la rosace"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { ui.wheel ? ui.openPad(in: screen.size) : ui.openWheel() }
            .position(center)
    }

    /// Fin d'un geste glissé : le secteur sous le doigt est lancé ; ailleurs, la rosace reste ouverte.
    private func release(at point: CGPoint) {
        let outer = WheelMenu.outer(screen: ui.screen, mode: ui.calMode)
        let geo = WheelGeometry.place(in: screen.size, bottomInset: screen.bottom, mirrored: screen.lefty,
                                      outerCount: outer.count)
        let hit = geo.hit(point, loose: true)
        ui.wheelDrag = nil
        switch hit {
        case .inner(let i): ui.perform(WheelMenu.inner[i].action)
        case .outer(let j) where j < outer.count: ui.perform(outer[j].action)
        default: break
        }
    }
}
