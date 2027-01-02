import SwiftUI
import UIKit

// La mise en page. Écran étroit (iPhone Duo fermé, iPhone) : une page à la fois, le bouton rond dans le coin du
// pouce. Écran large (iPhone Duo ouvert, iPad) : la page à gauche, le détail à droite, la navigation en colonne,
// au bord droit, ou au bord gauche pour un gaucher. Entre les deux (iPhone Duo ouvert tenu droit) : une page et la colonne.
// On plie et on déplie pendant que l'appli tourne : c'est donc la même page qui s'élargit ou se resserre (Pages),
// jamais deux mises en page que l'on échange. Sinon l'ancienne peut rester affichée, et ce que l'on saisissait se perd.

enum Duo {
    /// L'appareil photo qui mord sur l'écran (iPhone Duo fermé), dans les coordonnées de la vue.
    static func camera(_ geo: GeometryProxy) -> CGRect? {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            let frames = geo.reservedRegions(kind: .occlusion).filter(\.isActive).map(\.frame)
            return frames.first { $0.width > 4 && $0.height > 4 }
        }
        #endif
        return nil
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(UI.self) private var ui
    @State private var hideStatusBar = false

    var body: some View {
        GeometryReader { geo in
            let info = RootView.measure(geo, lefty: store.settings.fabLeft)
            ZStack(alignment: .topLeading) {
                Theme.bg
                Pages()
                if info.duo { DuoClock() }
                Overlays()
                IntroLayer()
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .environment(\.screen, info)
            .onChange(of: info, initial: true) { _, new in
                hideStatusBar = new.duo
                ui.keepOnScreen(new.size)
                ui.onePage = !new.wide
                Launch.probe(new, safeArea: geo.safeAreaInsets)
            }
        }
        .ignoresSafeArea(.container)
        .statusBarHidden(hideStatusBar)
        .tint(Theme.accent)
        .id(ui.lookToken)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            ui.finishNow()
            store.flush()
            if ui.awaySince == nil { ui.awaySince = Date() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in ui.wake(store) }
        // Un tag disparu ne doit plus filtrer : sinon toutes les listes seraient vides, sans rien qui l'explique.
        .onChange(of: store.tags.map(\.id)) { _, known in ui.tagFilter.formIntersection(known) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in ui.wake(store) }
    }

    static func measure(_ geo: GeometryProxy, lefty: Bool) -> ScreenInfo {
        var info = ScreenInfo()
        info.lefty = lefty
        info.size = geo.size
        let window = PadScroll.window
        info.windowHeight = Launch.size?.height ?? max(geo.size.height, window?.bounds.height ?? 0)
        let seen = geo.safeAreaInsets, insets = window?.safeAreaInsets ?? .zero
        info.top = max(seen.top, insets.top)
        // Clavier sorti, la page s'arrête déjà au-dessus de lui : la marge que le système annonce alors est la hauteur du
        // clavier, et il n'y a rien à ajouter sous la page.
        info.keyboard = seen.bottom > 100
        info.foot = max(info.keyboard ? 0 : seen.bottom, insets.bottom)
        info.bottom = info.keyboard ? 0 : info.foot
        info.duo = ScreenInfo.looksLikeDuo(CGSize(width: geo.size.width, height: info.windowHeight))
        info.camera = Duo.camera(geo)
        // iPhone Duo fermé, tenu droit : si le système ne dit rien, l'appareil photo est dans le coin en haut à droite.
        // Ouvert et tourné (669 points de large), rien ne mord sur l'écran.
        if info.duo, info.camera == nil, geo.size.width < 560, info.windowHeight > geo.size.width {
            info.camera = CGRect(x: geo.size.width - 64, y: 28, width: 38, height: 38)
        }
        return info
    }
}

/// La présentation, quand on la montre. Elle a sa propre vue : posée directement dans la mesure de l'écran, elle n'y était pas
/// ajoutée après coup, et « Revoir la présentation » ne montrait rien sur iPhone et iPad.
private struct IntroLayer: View {
    @Environment(UI.self) private var ui
    @Environment(\.screen) private var screen

    var body: some View {
        ZStack(alignment: .topLeading) {
            if ui.intro { IntroView().environment(\.padLayer, 40) }
        }
        .frame(width: screen.size.width, height: screen.size.height, alignment: .topLeading)
    }
}

/// L'heure, en petit dans le coin : sur l'iPhone Duo l'appli prend tout l'écran, barre d'état comprise.
private struct DuoClock: View {
    var body: some View {
        TimelineView(.periodic(from: Date(), by: 20)) { _ in
            Text(Launch.shot != nil ? "9:41" : Fmt.looseTime(Cal.minutes(Date())))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.leading, 38)
                .padding(.top, 3)
        }
        .allowsHitTesting(false)
    }
}

/// La page, et selon la largeur ce qui l'entoure.
struct Pages: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    /// La largeur de la liste : celle choisie en glissant la poignée, sinon un peu plus de la moitié. Chaque volet garde de
    /// quoi rester lisible.
    static func split(_ usable: CGFloat, share: Double) -> CGFloat {
        let least = min(320, usable * 0.39)
        let wanted = usable * (share > 0 ? share : 0.606)
        return min(max(wanted, least), usable - 1 - least).rounded()
    }

    var body: some View {
        let wide = screen.wide
        let usable = screen.size.width - screen.railWidth
        let left = wide ? Pages.split(usable, share: ui.paneShare ?? store.settings.paneShare) : usable
        let right = wide ? max(0, usable - left - 1) : usable          // une seule page : le détail la couvre, la colonne reste
        // VoiceOver ne doit plus rien trouver derrière une fenêtre, une image en grand ou la rosace. La consigne est donnée
        // une seule fois à chaque partie : un « pas caché » posé à l'intérieur l'emporterait sur un « caché » posé autour.
        let covered = ui.popup != nil || ui.viewer != nil || ui.wheel
        ZStack(alignment: .topLeading) {
            // Écran étroit : le détail couvre la page.
            ScreenHost().frame(width: left).offset(x: screen.pageX)
                .accessibilityHidden(covered || (!wide && ui.draft != nil))
            if wide {
                Aside(left: left, right: right).accessibilityHidden(covered).transition(.identity)
            }
            if screen.rail {
                RailColumn().accessibilityHidden(covered).transition(.identity)
            }
            // Le détail ouvert : dans le volet de droite, ou par-dessus la page. C'est la même vue dans les deux cas,
            // pour que plier le téléphone n'efface pas ce que l'on est en train d'écrire.
            if let draft = ui.draft {
                EditorView(draft: ui.working ?? draft, isNew: ui.draftIsNew)
                    .id(ui.draftToken)
                    .background(Theme.group.padTarget(tap: {}))
                    .environment(\.padLayer, wide ? 0 : 10)
                    .frame(width: right)
                    .offset(x: wide ? screen.pageX + left + 1 : screen.pageX)
                    .accessibilityHidden(covered)
                    .transition(wide ? .identity : .move(edge: .bottom))
                    .zIndex(1)
            }
            if wide {
                PaneGrip(left: left, usable: usable).accessibilityHidden(covered).transition(.identity).zIndex(2)
            }
        }
        .animation(.easeOut(duration: 0.22), value: ui.draft != nil)
        .transaction(value: [wide, screen.rail]) { $0.animation = nil }      // plier n'est pas une animation de l'appli : tout de suite en place
    }
}

/// Ce que l'écran large ajoute à droite de la page : un filet et le volet du détail.
struct Aside: View {
    let left: CGFloat
    let right: CGFloat
    @Environment(\.screen) private var screen

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle().fill(Theme.line).frame(width: 1)
            DetailPane().frame(width: right)
        }
        .frame(height: screen.size.height, alignment: .top)
        // Si le système tarde à retirer cette partie quand on referme, elle est déjà hors de l'écran.
        .offset(x: screen.wide ? screen.pageX + left : 10_000)
    }
}

/// La poignée entre les deux volets : on la glisse pour choisir leur largeur ; deux touchers remettent celle d'origine.
struct PaneGrip: View {
    let left: CGFloat
    let usable: CGFloat
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen
    /// La largeur de la liste au début du geste.
    @State private var start: CGFloat?
    @GestureState private var touching = false

    var body: some View {
        Capsule()
            .fill(start == nil ? Theme.ink3.opacity(0.55) : Theme.accent)
            .frame(width: 5, height: 46)
            .background(Capsule().fill(Theme.bg).padding(-2))
            .frame(width: 24, height: screen.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .global)
                    .updating($touching) { _, state, _ in state = true }
                    .onChanged { value in
                        if start == nil {
                            start = left
                            Haptic.tap()
                        }
                        ui.paneShare = share((start ?? left) + value.translation.width)
                    }
            )
            // À la fin du geste, ou si iOS reprend le doigt : la largeur est gardée.
            .onChange(of: touching) { _, now in
                guard !now, let share = ui.paneShare else { return }
                keep(share)
                start = nil
            }
            .onTapGesture(count: 2) {
                Haptic.tap()
                withAnimation(.easeOut(duration: 0.25)) { keep(0) }
            }
            .accessibilityElement()
            .accessibilityLabel(L("Largeur des volets"))
            .accessibilityValue("\(Int((left / max(1, usable) * 100).rounded())) %")
            .accessibilityAdjustableAction { direction in
                keep(share(left + (direction == .increment ? 40 : -40)))
            }
            .offset(x: screen.wide ? screen.pageX + left + 0.5 - 12 : 10_000)
    }

    /// La part que donne cette largeur, dans les limites des deux volets.
    private func share(_ width: CGFloat) -> Double {
        Double(Pages.split(usable, share: Double(max(1, width) / max(1, usable))) / max(1, usable))
    }

    private func keep(_ share: Double) {
        store.settings.paneShare = share
        ui.paneShare = nil
        store.touch()
    }
}

/// La navigation, au bord de l'écran, du côté du pouce.
struct RailColumn: View {
    @Environment(\.screen) private var screen

    var body: some View {
        // Le clavier passe devant la colonne ; elle ne se tasse pas au-dessus de lui.
        Rail()
            .frame(width: 84, height: screen.windowHeight, alignment: .top)
            // Là où elle touche la page, qui a le même fond, un filet les sépare.
            .overlay(alignment: screen.lefty ? .trailing : .leading) {
                Rectangle().fill(Theme.line).frame(width: screen.lefty || !screen.wide ? 1 : 0)
            }
            .frame(height: screen.size.height, alignment: .top)
            .offset(x: screen.rail ? (screen.lefty ? 0 : screen.size.width - 84) : 10_000)
    }
}

struct ScreenHost: View {
    @Environment(UI.self) private var ui

    var body: some View {
        Group {
            switch ui.screen {
            case .home: HomeScreen()
            case .inbox: InboxScreen()
            case .calendar: CalendarScreen()
            case .notes: NotesScreen()
            case .scan: ScanScreen()
            case .deadlines: DeadlinesScreen()
            case .settings: SettingsScreen()
            case .input: InputScreen()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Le volet de droite de l'écran large : le détail de l'élément ouvert, ou la journée choisie.
struct DetailPane: View {
    @Environment(UI.self) private var ui

    var body: some View {
        ZStack {
            Theme.group
            if ui.draft != nil {
                Color.clear                            // le détail est posé par-dessus (Pages)
            } else if let day = ui.paneDay {
                DayPane(day: day)
            } else {
                EmptyNote(icon: "rectangle.righthalf.inset.filled", title: L("Rien d’ouvert"),
                          text: L("Touchez un élément : son détail s’affiche ici."))
            }
        }
    }
}

/// Ce que contient la colonne de navigation.
struct Rail: View {
    @Environment(UI.self) private var ui
    @Environment(Store.self) private var store
    @Environment(\.screen) private var screen

    private var head: CGFloat { screen.duo ? 48 : max(screen.top, 16) + 8 }
    private var base: CGFloat { max(screen.foot - 8, 18) + 58 + ScreenInfo.lift }
    /// Fenêtre d'iPad très basse : les icônes seules, plutôt que des lignes qui passent sous le bouton rond.
    private var tight: Bool { screen.windowHeight - head - base < 440 }

    var body: some View {
        VStack(spacing: 3) {
            item("house.fill", L("Accueil"), on: ui.screen == .home) { ui.go(.home) }
            item("tray.full", L("Boîte"), on: ui.screen == .inbox, badge: store.inbox.count) { ui.go(.inbox) }
            item("calendar", L("Calendrier"), on: ui.screen == .calendar) { ui.go(.calendar) }
            item("checklist", L("Tâches"), on: ui.screen == .notes && ui.notesTab == .todo) {
                ui.notesTab = .todo
                ui.go(.notes)
            }
            item("note.text", L("Notes"), on: ui.screen == .notes && ui.notesTab == .memo) {
                ui.notesTab = .memo
                ui.go(.notes)
            }
            item("doc.viewfinder", L("Scan"), on: ui.screen == .scan) { ui.go(.scan) }
            item("rectangle.3.group.fill", L("Échéances"), on: ui.screen == .deadlines) { ui.go(.deadlines) }
            Spacer(minLength: 0)
            item("gearshape", L("Réglages"), on: ui.screen == .settings) { ui.go(.settings) }
            item("magnifyingglass", L("Saisie"), on: ui.screen == .input) { ui.go(.input) }
            Color.clear.frame(height: base)
        }
        .padding(.top, head)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }

    private func item(_ icon: String, _ label: String, on: Bool, badge: Int = 0, _ action: @escaping () -> Void) -> some View {
        Tap(action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .regular))
                    .frame(height: 24)
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text(String(badge))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .frame(minWidth: 14, minHeight: 14)
                                .background(Capsule().fill(Theme.orange))
                                .offset(x: 9, y: -4)
                        }
                    }
                if !tight {
                    Text(label)
                        .font(Theme.font(9.5, on ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(on ? Theme.accent : Theme.ink3)
            .frame(maxWidth: .infinity)
            .frame(height: tight ? 32 : 45)
        }
        .accessibilityLabel(badge > 0 ? "\(label), \(badge)" : label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Ce qui passe au-dessus des pages : fenêtres du bas, images en grand, rosace, bouton rond, pavé, message.
struct Overlays: View {
    @Environment(UI.self) private var ui
    @Environment(\.screen) private var screen

    private var showsButton: Bool {
        if ui.pad || ui.viewer != nil || ui.popup != nil { return false }
        return screen.rail || ui.draft == nil
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            PopupLayer().accessibilityHidden(ui.viewer != nil)
            if let viewer = ui.viewer {
                ImageViewer(viewer: viewer)
                    .environment(\.padLayer, 26)
                    .transition(.opacity)
            }
            WheelLayer()
            if showsButton { FloatingButton() }
            if ui.pad {
                PadPanel()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                CursorView()
            }
            if let toast = ui.toast {
                Text(toast)
                    .font(Theme.font(13.5, .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.82)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, max(screen.bottom, 16) + 84)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: screen.size.width, height: screen.size.height, alignment: .topLeading)
        .animation(.easeOut(duration: 0.2), value: ui.toast)
        .animation(.easeOut(duration: 0.2), value: ui.viewer)
    }
}

/// L'en-tête des pages : le titre à gauche, le bouton à droite, à côté de l'appareil photo s'il y en a un.
/// Pour un gaucher, le bouton passe tout à gauche, devant le titre.
struct ScreenHeader<Trailing: View>: View {
    let title: String
    let trailing: () -> Trailing
    @Environment(\.screen) private var screen

    init(_ title: String, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        let first = screen.lefty && Trailing.self != EmptyView.self
        HStack(spacing: first ? 6 : 10) {
            if first { trailing() }
            Text(title)
                .font(Theme.font(22, .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            if !first { trailing() }
        }
        .frame(height: 44)
        .padding(.leading, first ? 11 : 18)
        .padding(.trailing, screen.headerTrailing)
        .padding(.top, screen.headerTop)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title) { EmptyView() }
    }
}

/// Un bouton rond de l'en-tête.
struct HeaderButton: View {
    let icon: String
    let label: String
    var filled = false
    let action: () -> Void

    var body: some View {
        Tap(action) {
            Image(systemName: icon)
                .font(.system(size: filled ? 12 : 17, weight: .bold))
                .foregroundStyle(filled ? Color.white : Theme.ink2)
                .frame(width: filled ? 23 : 34, height: filled ? 23 : 34)
                .background(Circle().fill(filled ? Theme.accent : Color.clear))
                .frame(width: 36, height: 40)
        }
        .accessibilityLabel(label)
    }
}

// MARK: - Les images en grand

struct ImageViewer: View {
    let viewer: Viewer
    @Environment(UI.self) private var ui
    @Environment(\.screen) private var screen
    @State private var index = 0

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.padTarget(tap: {})
            // Une image à la fois, cadrée entre la barre du haut et les flèches du bas ; on passe à la suivante en
            // glissant ou avec les flèches.
            let top = screen.headerTop + 48
            let bottom = screen.bottomPad + (viewer.images.count > 1 ? 58 : 12)
            Group {
                if index < viewer.images.count, let image = ImageStore.image(viewer.images[index]) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    Image(systemName: "photo").font(.system(size: 40)).foregroundStyle(.white.opacity(0.5))
                }
            }
            .frame(width: max(60, screen.size.width - 24), height: max(60, screen.size.height - top - bottom))
            .padding(.top, top)
            .id(index)
            .transition(.opacity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { value in
                        guard abs(value.translation.width) > 40 else { return }
                        let next = index + (value.translation.width < 0 ? 1 : -1)
                        if next >= 0 && next < viewer.images.count { withAnimation(.easeOut(duration: 0.18)) { index = next } }
                    }
            )
            HStack {
                Text("\(index + 1) / \(viewer.images.count)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Tap({ ui.viewer = nil }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.22)))
                }
                .accessibilityLabel(L("Fermer"))
            }
            .padding(.leading, 20)
            .padding(.trailing, screen.headerTrailing)
            .padding(.top, screen.headerTop + 4)
            HStack(spacing: 30) {
                Tap({ if index > 0 { withAnimation { index -= 1 } } }) {
                    Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 56, height: 44)
                }
                .opacity(index > 0 ? 1 : 0.25)
                .accessibilityLabel(L("Image précédente"))
                Tap({ if index < viewer.images.count - 1 { withAnimation { index += 1 } } }) {
                    Image(systemName: "chevron.right").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 56, height: 44)
                }
                .opacity(index < viewer.images.count - 1 ? 1 : 0.25)
                .accessibilityLabel(L("Image suivante"))
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, screen.bottomPad + 8)
            .opacity(viewer.images.count > 1 ? 1 : 0)
        }
        .frame(width: screen.size.width, height: screen.size.height)
        .onAppear { index = min(max(0, viewer.index), max(0, viewer.images.count - 1)) }
    }
}
