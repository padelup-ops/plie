import AVFoundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - L'écran principal

/// Fold Holo ne montre sa scène que sur l'iPhone Duo plié en équerre : l'objet tient debout dans le coin, à cheval
/// sur le pli. Dans toute autre posture une consigne dit quoi faire. Au lancement, seul un anneau de lumière
/// attend : on le touche, et l'objet apparaît. Les commandes n'apparaissent qu'au toucher et s'effacent seules :
/// le moindre bouton posé sur l'image rappelle que c'est un écran, et l'illusion tombe.
struct RootView: View {
    @EnvironmentObject private var settings: Settings
    @EnvironmentObject private var shop: Shop
    @ObservedObject var show: Showcase
    @Environment(\.scenePhase) private var phase
    @Environment(\.layoutDirection) private var direction

    @State private var controls = true
    @State private var pinned = false
    @State private var sheet: Sheet?
    @State private var calibrating = false
    /// Le réglage en cours est l'examen guidé (« 1 ou 2 ? »), et non le panneau de curseurs.
    @State private var examining = false
    @State private var importing = false
    @State private var importFailed = false
    @State private var hideTask: Task<Void, Never>?
    @State private var lastDrag = CGSize.zero
    /// Le doigt est-il parti de la moitié à plat ? `nil` : aucun glissement en cours.
    @State private var sweeping: Bool?
    @State private var sweepSpot = CGPoint.zero
    @State private var sizeFrom: Float?
    /// Ce qui empêche de montrer la scène en ce moment. Tant qu'on ne sait rien, elle n'est pas montrée.
    @State private var gate = FoldGate.fold
    /// Au lancement, le système n'a pas encore dit si l'appareil a une charnière : on attend sa réponse, ou une
    /// demi-seconde, avant d'annoncer qu'il n'en a pas.
    @State private var hingeKnown = false
    /// Pendant les fêtes de fin d'année, le premier toucher après l'ouverture de l'app projette le sapin, avec des
    /// vœux, à la place de l'objet habituel. Une fois par ouverture.
    @State private var surprise = RootView.festiveLaunch
    /// Les vœux sont-ils affichés au-dessus du sapin ?
    @State private var greeting = false
    /// Une main est vue devant l'écran : un petit signe le montre, pour savoir que le geste sera compris.
    @State private var handPresence = HandPresence.away
    /// Le nom de l'objet que la main vient de montrer, affiché un instant.
    @State private var handShown: String?
    @State private var handShownTask: Task<Void, Never>?
    @State private var greetingTask: Task<Void, Never>?

    private static var festiveLaunch: Bool {
        #if DEBUG
        // « -festive 1 » rejoue la surprise hors saison ; une capture d'écran ne la déclenche jamais d'elle-même.
        if let forced = UserDefaults.standard.string(forKey: "festive") { return forced == "1" }
        if UserDefaults.standard.string(forKey: "shot") != nil { return false }
        #endif
        return Festive.inSeason()
    }

    init(show: Showcase) {
        self.show = show
    }

    enum Sheet: String, Identifiable {
        case settings, guide, pro, tutorial
        var id: String { rawValue }
    }

    var body: some View {
        // La mise en page part de la fenêtre réelle : sa taille, ses marges et les zones que le système réserve
        // (le pli). Aucune taille d'écran n'est écrite en dur.
        GeometryReader { proxy in
            let surface = FoldSurfaceReader.surface(proxy, rightToLeft: direction == .rightToLeft)
            let plan = SpatialLayoutEngine.plan(surface: surface, state: show.foldState(for: surface))
            studio(plan)
                .onAppear {
                    show.setSurface(surface)
                    admit(plan.gate)
                }
                .onChange(of: surface) { _, new in show.setSurface(new) }
                .onChange(of: plan.gate) { _, new in admit(new) }
        }
        .ignoresSafeArea()
        .onHinge {
            show.setHinge($0)
            hingeKnown = true
        }
        .onAppear { appear() }
        .onChange(of: settings.tuning) { old, new in
            show.apply(new)
            if old.exhibit != new.exhibit, !calibrating, show.showing != new.exhibit { show.show(new.exhibit) }
            // Les vœux accompagnent le sapin : ils s'en vont avec lui.
            if new.exhibit != Gallery.festive, greeting { endGreeting(showControls: false) }
        }
        .onChange(of: phase) { _, _ in run() }
        .onChange(of: shop.owned) { _, _ in keepToWhatIsOpen() }
        .sheet(item: $sheet) { which in
            switch which {
            case .settings:
                SettingsView(calibrate: {
                    sheet = nil
                    beginCalibration()
                }, exam: {
                    sheet = nil
                    beginExam()
                }, pro: { sheet = .pro }, tutorial: { sheet = .tutorial }, handMeasure: { show.handMeasure })
            case .guide:
                NavigationStack { GuideView(done: { sheet = nil }) }
            case .pro:
                ProView(unsupported: gate == .noHinge)
            case .tutorial:
                TutorialView { sheet = nil }
                    .onDisappear { settings.tuning.tutored = true }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: ModelLoader.types) { result in
            guard shop.owned, case .success(let url) = result else { return }
            if show.importModel(from: url) {
                if settings.tuning.exhibit == Gallery.imported {
                    show.show(Gallery.imported)
                } else {
                    settings.tuning.exhibit = Gallery.imported
                }
            } else {
                importFailed = true
            }
        }
        .alert(T("Ce fichier n'a pas pu être ouvert.", "This file could not be opened."), isPresented: $importFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: La scène, ou la consigne

    /// La vue 3D garde la même place dans la hiérarchie quelle que soit la posture : ouvrir, plier ou fermer
    /// l'appareil la cache ou la montre, sans jamais la recréer.
    private func studio(_ plan: SpatialPlan) -> some View {
        ZStack(alignment: .topLeading) {
            Color.black
            StageHost(show: show)
                .placed(in: plan.stage)
            if plan.gate == .noHinge && !hingeKnown {
                Color.black
            } else if plan.gate == .noHinge || plan.gate == .closed {
                // Pas un iPhone Duo, ou l'écran extérieur : il n'y a rien d'autre à dire.
                Color.black
                DotField().opacity(DotField.dimmed)
                GateView(gate: plan.gate, pro: { sheet = .pro })
                    .placed(in: plan.notice)
            } else if !settings.tuning.welcomed {
                // Le premier lancement, sur l'écran intérieur, plié ou non.
                Color.black
                DotField().opacity(DotField.dimmed)
                OnboardingView { begin() }
                    .placed(in: plan.gate == .none ? plan.controls : plan.notice)
            } else if plan.gate != .none {
                Color.black
                DotField().opacity(DotField.dimmed)
                GateView(gate: plan.gate, pro: { sheet = .pro })
                    .placed(in: plan.notice)
            } else {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(drag)
                    .simultaneousGesture(pinch)
                    .onTapGesture { point in tap(at: point) }
                    .placed(in: plan.stage)
                if calibrating, examining {
                    // Sur la moitié à plat, sous le cube : il doit rester visible pendant qu'on répond.
                    ExamPanel { endCalibration() }
                        .placed(in: plan.deck)
                } else if calibrating {
                    CalibrationPanel(show: show) { endCalibration() }
                        .placed(in: plan.controls)
                } else if !show.summoned {
                    // Rien que l'anneau, et de quoi savoir quoi faire.
                    SummonHint(show: show, name: exhibitName, surprise: surprise) { summon(true) }
                        .placed(in: plan.deck)
                        .transition(.opacity)
                } else if controls {
                    // Tout ce qui se touche est en bas de la moitié à plat, jamais sur le pli : la main y arrive
                    // sans faire basculer l'appareil.
                    ControlsView(show: show, readout: show.readout, open: { sheet = $0 },
                                 importModel: { if shop.owned { importing = true } else { sheet = .pro } },
                                 dismiss: { summon(false) },
                                 touched: { scheduleHide() })
                        .placed(in: plan.deck)
                        .transition(.opacity)
                }
                if show.summoned && !calibrating && (handPresence != .away || handShown != nil) {
                    HandBadge(presence: handPresence, name: handShown)
                        .placed(in: plan.stage)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
                if morphing && !controls {
                    // Les monuments dorés : le curseur reste là quand la barre se cache.
                    VStack {
                        Spacer(minLength: 0)
                        MonumentSlider(touched: {})
                            .padding(.bottom, 16)
                    }
                    .placed(in: plan.deck)
                    .transition(.opacity)
                }
                if packing && !controls {
                    // La pochette surprise : son bouton reste là quand la barre se cache.
                    VStack {
                        Spacer(minLength: 0)
                        PackBar(touched: {})
                            .padding(.bottom, 16)
                    }
                    .placed(in: plan.deck)
                    .transition(.opacity)
                }
                if twisting && !controls {
                    // Le cube casse-tête : son pavé reste là quand la barre se cache.
                    VStack {
                        Spacer(minLength: 0)
                        TwistPad(touched: {})
                            .padding(.bottom, 16)
                    }
                    .placed(in: plan.deck)
                    .transition(.opacity)
                }
                if playing {
                    SpaceHUD(board: SpaceRun.board)
                        .placed(in: plan.controls)
                        .transition(.opacity)
                }
                if greeting, !calibrating {
                    // Les vœux, sur la moitié relevée, au-dessus du sapin.
                    FestiveGreeting()
                        .placed(in: plan.controls)
                        .transition(.opacity)
                }
                if let note = sceneNote {
                    // Ce qu'il faut savoir de l'objet montré (des cours inventés, par exemple), en haut de la moitié relevée.
                    SceneNote(text: note)
                        .placed(in: plan.controls)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
        }
    }

    /// La posture a changé : la scène est montrée ou cachée, et la caméra suit.
    private func admit(_ new: FoldGate) {
        gate = new
        run()
        // Le tutoriel attend que le téléphone soit plié en équerre : c'est là que les gestes se font.
        if new == .none, settings.tuning.welcomed { offerTutorial(after: 1.5) }
    }

    /// La scène n'est dessinée, et le regard n'est suivi, que lorsqu'elle est montrée : accueil passé, appareil
    /// plié en équerre, app au premier plan. Dans tous les autres cas la caméra est éteinte.
    private func run() {
        let shown = gate == .none && settings.tuning.welcomed
        show.present(shown)
        if phase == .active, shown {
            show.start()
        } else {
            show.stop()
        }
    }

    // MARK: Gestes

    /// La bataille spatiale est en cours : elle est choisie et appelée sur le plateau.
    private var playing: Bool {
        settings.tuning.exhibit == SpaceRun.id && show.summoned && !calibrating
    }

    /// Ce qu'il faut dire de l'objet montré, s'il y a quelque chose à en dire.
    private var sceneNote: String? {
        guard show.summoned, !calibrating, !greeting else { return nil }
        switch settings.tuning.exhibit {
        case Chart.id:
            return T("Données fictives : ces cours et ces noms sont inventés.", "Fictitious data: these prices and names are made up.")
        case Mirror.id:
            return T("Regardez l'écran : le buste reprend votre tête et vos expressions. Rien n'est enregistré.",
                     "Look at the screen: the bust copies your head and your expressions. Nothing is recorded.")
        case TestCube.id:
            return T("La tige dorée doit rester droite au pli, et la règle mesurer 5 cm.",
                     "The golden rod must stay straight across the fold, and the ruler must measure 5 cm.")
        case let id where SimReady.isOne(id):
            // La licence de ces modèles demande que leur auteur soit cité là où ils sont montrés.
            return TF("Modèle 3D : %@", "3D model: %@", SimReady.credit)
        default:
            return nil
        }
    }

    /// Le cube casse-tête est appelé sur le plateau : son pavé est montré.
    private var twisting: Bool {
        settings.tuning.exhibit == Twist.id && show.summoned && !calibrating
    }

    /// La pochette surprise est appelée sur le plateau : son bouton est montré.
    private var packing: Bool {
        settings.tuning.exhibit == CardPack.id && show.summoned && !calibrating
    }

    /// Les monuments dorés sont appelés sur le plateau : leur curseur est montré.
    private var morphing: Bool {
        settings.tuning.exhibit == Monuments.id && show.summoned && !calibrating
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                // La bataille spatiale : le doigt pilote le vaisseau, où qu'il soit.
                if playing {
                    show.steer(value.location)
                    return
                }
                // Un glissement parti de la moitié à plat tient l'objet : il tourne avec le doigt, et la rotation
                // automatique s'arrête, l'objet reste comme on l'a mis. Sur la moitié relevée, le glissement lui
                // donne de l'élan.
                if sweeping == nil {
                    sweeping = show.floorGrabs(value.startLocation)
                    sweepSpot = value.startLocation
                }
                if sweeping == true {
                    show.sweep(from: sweepSpot, to: value.location)
                    sweepSpot = value.location
                    if settings.tuning.autoSpin { settings.tuning.autoSpin = false }
                    return
                }
                let dx = Float(value.translation.width - lastDrag.width)
                lastDrag = value.translation
                show.drag(dx: dx)
            }
            .onEnded { _ in
                lastDrag = .zero
                sweeping = nil
            }
    }

    /// Un geste de la main devant l'écran, sans le toucher. Un balayage vers la gauche montre l'objet suivant de
    /// la galerie, vers la droite le précédent. La main qui pince tient l'objet : de côté elle le tourne (la
    /// rotation automatique s'arrête, comme quand le doigt le tient), vers le haut ou le bas elle le grossit ou
    /// le réduit. Des ronds de l'index le tournent aussi.
    private func hand(_ gesture: HandGesture) {
        guard show.summoned, !calibrating, !greeting, sheet == nil else { return }
        switch gesture {
        case .swipe(let direction):
            let next = Gallery.step(from: settings.tuning.exhibit, by: -direction) { id in
                shop.allows(id) && (id != Gallery.imported || Gallery.hasModel)
            }
            guard next != settings.tuning.exhibit else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            show.wake()
            settings.tuning.exhibit = next
            // Le nom du nouvel objet, un instant, près du signe de la main.
            let name = Gallery.all.first { $0.id == next }?.name ?? T("Mon modèle", "My model")
            handShownTask?.cancel()
            withAnimation(.easeInOut(duration: 0.2)) { handShown = (direction < 0 ? "‹ " : "") + name + (direction > 0 ? " ›" : "") }
            handShownTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.4)) { handShown = nil }
            }
        case .turn(let angle):
            // La bataille spatiale se pilote du doigt : la main n'y fait que changer d'objet.
            guard !playing else { return }
            show.turnByHand(angle)
            if settings.tuning.autoSpin { settings.tuning.autoSpin = false }
        case .zoom(let factor):
            guard !playing, factor.isFinite, factor > 0 else { return }
            let range = Layout.cornerZoom
            settings.tuning.cornerZoom = max(range.lowerBound, min(range.upperBound, settings.tuning.cornerZoom * factor))
            show.wake()
        case .grab(let on):
            // La prise se sent : un petit choc quand la main attrape l'objet.
            if on { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
            show.wake()
        }
    }

    /// Écarter les doigts grossit l'objet.
    private var pinch: some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                let from = sizeFrom ?? settings.tuning.cornerZoom
                sizeFrom = from
                let range = Layout.cornerZoom
                settings.tuning.cornerZoom = max(range.lowerBound, min(range.upperBound, from * Float(max(0.2, scale))))
                show.wake()
            }
            .onEnded { _ in sizeFrom = nil }
    }

    /// Un toucher. Tant que l'anneau attend, il appelle l'objet, où que le doigt se pose. Ensuite, sur l'anneau,
    /// il le renvoie ; ailleurs, il montre ou cache les commandes.
    private func tap(at point: CGPoint) {
        show.wake()
        guard !calibrating else { return }
        if !show.summoned {
            summon(true)
        } else if show.haloGrabs(point) {
            summon(false)
        } else {
            toggleControls()
        }
    }

    /// Appelle l'objet (les commandes se montrent un instant avec lui), ou le renvoie.
    private func summon(_ on: Bool) {
        guard on != show.summoned else { return }
        UIImpactFeedbackGenerator(style: on ? .medium : .light).impactOccurred()
        // La surprise des fêtes : le premier toucher projette le sapin, quel que soit l'objet qui attendait.
        let wish = on && surprise && !calibrating
        if wish {
            surprise = false
            if show.showing != Gallery.festive { show.show(Gallery.festive) }
            if settings.tuning.exhibit != Gallery.festive { settings.tuning.exhibit = Gallery.festive }
        }
        greetingTask?.cancel()
        withAnimation(.easeInOut(duration: 0.3)) {
            show.summon(on)
            // Pendant les vœux, rien d'autre à l'écran que le sapin : les commandes reviennent ensuite.
            if on { controls = !wish }
            greeting = wish
        }
        if wish {
            SoundBoard.shared.play(.festive, volume: 0.9)
            greetingTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 9_000_000_000)
                guard !Task.isCancelled else { return }
                endGreeting(showControls: true)
            }
        } else if on {
            scheduleHide()
        }
    }

    /// Les vœux s'effacent ; les commandes se montrent un instant à leur place si l'objet est toujours là.
    private func endGreeting(showControls: Bool) {
        greetingTask?.cancel()
        greetingTask = nil
        guard greeting else { return }
        withAnimation(.easeInOut(duration: 0.8)) {
            greeting = false
            if showControls, show.summoned { controls = true }
        }
        if showControls, show.summoned { scheduleHide() }
    }

    /// Le nom de l'objet qui attend, ou qui est exposé.
    private var exhibitName: String {
        if settings.tuning.exhibit == Gallery.imported { return T("Mon modèle", "My model") }
        return Gallery.all.first { $0.id == settings.tuning.exhibit }?.name ?? ""
    }

    private func toggleControls() {
        show.wake()
        withAnimation(.easeInOut(duration: 0.25)) { controls.toggle() }
        if controls { scheduleHide() }
    }

    /// Les commandes s'effacent au bout de quelques secondes sans toucher.
    private func scheduleHide() {
        hideTask?.cancel()
        guard !pinned else { return }
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard !Task.isCancelled, sheet == nil else { return }
            withAnimation(.easeInOut(duration: 0.6)) { controls = false }
        }
    }

    // MARK: Démarrage

    private func appear() {
        #if DEBUG
        stageShot()
        #endif
        // Chaque écran a sa calibration : quand l'app change d'écran, les réglages passent à celle de cet écran.
        let store = settings
        show.adoptCalibration = { role in
            let next = MultiDisplayCalibrationEngine.switched(store.tuning, to: role)
            guard next != store.tuning else { return nil }
            store.tuning = next
            return next
        }
        _ = show.adoptCalibration?(show.fold.role)
        show.onHand = { gesture in hand(gesture) }
        show.onHandNear = { presence in
            withAnimation(.easeInOut(duration: 0.2)) { handPresence = presence }
        }
        show.apply(settings.tuning)
        let known = Gallery.all.contains { $0.id == settings.tuning.exhibit }
        if settings.tuning.exhibit == Gallery.imported ? !Gallery.hasModel : !known { settings.tuning.exhibit = Gallery.first }
        keepToWhatIsOpen()
        if !calibrating { show.show(settings.tuning.exhibit) }
        run()
        scheduleHide()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { hingeKnown = true }
    }

    /// Sans Fold Holo Pro, seuls les objets offerts sont exposés : si l'objet en cours n'en est pas un (achat
    /// remboursé, réglages d'un autre appareil), on revient au premier.
    private func keepToWhatIsOpen() {
        if !shop.allows(settings.tuning.exhibit) { settings.tuning.exhibit = Gallery.first }
    }

    /// L'accueil est passé. L'objet est exposé de nouveau : il se matérialise au moment où l'accueil se lève.
    private func begin() {
        withAnimation(.easeInOut(duration: 0.5)) { settings.tuning.welcomed = true }
        show.show(settings.tuning.exhibit)
        run()
        scheduleHide()
        offerTutorial(after: 1)
    }

    /// Le tutoriel des gestes s'ouvre de lui-même une fois : après l'accueil, ou à la première ouverture après la
    /// mise à jour qui l'apporte. Ensuite, il attend dans le menu « … » et dans les réglages.
    private func offerTutorial(after delay: TimeInterval) {
        guard !settings.tuning.tutored, UserDefaults.standard.string(forKey: "shot") == nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard !settings.tuning.tutored, settings.tuning.welcomed, gate == .none, sheet == nil, !calibrating,
                  !greeting else { return }
            sheet = .tutorial
        }
    }

    private func beginCalibration() {
        calibrating = true
        // La mire se règle à vue : elle est là d'emblée.
        show.summon(true)
        show.show(Gallery.grid)
    }

    /// Le réglage guidé : le cube de test est montré, et le panneau pose ses questions.
    private func beginExam() {
        calibrating = true
        examining = true
        show.summon(true)
        show.show(TestCube.id)
    }

    private func endCalibration() {
        calibrating = false
        examining = false
        show.show(settings.tuning.exhibit)
        scheduleHide()
    }

    #if DEBUG
    /// Demande au système de tourner l'interface dans le sens voulu par la capture. Le pli n'est parfois connu
    /// qu'après quelques secondes sur une machine lente : la demande est refaite tant qu'il n'est pas dans ce sens.
    private func turnInterface(_ wanted: String, tries: Int) {
        guard tries > 0 else { return }
        let show = show
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                let mask: UIInterfaceOrientationMask
                switch wanted {
                case "landscape": mask = .landscape
                case "portrait": mask = .portrait
                default:
                    let target: FoldAxis = wanted == "laptop" ? .horizontal : .vertical
                    guard let axis = show.fold.fold?.axis, axis != target else { continue }
                    mask = scene.effectiveGeometry.interfaceOrientation.isPortrait ? .landscape : .portrait
                }
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
            }
            turnInterface(wanted, tries: tries - 1)
        }
    }

    /// Pour les captures d'écran : « -shot earth », « -shot settings », « -shot welcome » (avec « -page 2 »)…
    private func stageShot() {
        guard let route = UserDefaults.standard.string(forKey: "shot") else { return }
        // « -orient laptop » (ou book) demande au système de tourner l'interface pour que le pli soit horizontal
        // (ou vertical) ; « landscape » et « portrait » nomment l'orientation. C'est l'API publique
        // `requestGeometryUpdate` : sur un simulateur, la seule façon de tenir l'appareil dans l'autre sens.
        if let wanted = UserDefaults.standard.string(forKey: "orient") {
            turnInterface(wanted, tries: 6)
        }
        if route == "welcome" {
            settings.tuning.welcomed = false
            return
        }
        settings.tuning.welcomed = true
        pinned = true
        controls = false
        // « -shot festive -festive 1 » : le sapin, avec les vœux au-dessus de lui.
        if route == Gallery.festive, UserDefaults.standard.string(forKey: "festive") == "1" {
            surprise = false
            greeting = true
        }
        // Une feuille ouverte avant que l'interface ait tourné (« -orient ») la retient dans l'ancien sens : elle
        // attend donc la fin de la rotation.
        let wait: TimeInterval = UserDefaults.standard.string(forKey: "orient") == nil ? 0 : 3.5
        func open(_ wanted: Sheet) {
            if wait == 0 { sheet = wanted } else { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { sheet = wanted } }
        }
        switch route {
        case "controls": controls = true
        case "settings": open(.settings)
        case "guide": open(.guide)
        case "tutorial": open(.tutorial)
        case "pro": open(.pro)
        case "calib":
            calibrating = true
            show.summon(true)
            show.show(Gallery.grid)
        case "exam":
            beginExam()
        default:
            if Gallery.all.contains(where: { $0.id == route }) { settings.tuning.exhibit = route }
        }
        // « -controls 1 » : les commandes restent affichées par-dessus l'objet exposé.
        if UserDefaults.standard.string(forKey: "controls") == "1" { controls = true }
    }
    #endif
}

// MARK: - La consigne

/// Ce qui remplace la scène tant que l'appareil n'est pas plié en équerre : le logo, et quoi faire.
private struct GateView: View {
    let gate: FoldGate
    /// Ouvre la carte Fold Holo Pro : l'achat et sa restauration restent accessibles quand la scène ne l'est pas.
    let pro: () -> Void

    private var title: String {
        switch gate {
        case .noHinge: return T("Fold Holo fonctionne sur iPhone Duo", "Fold Holo works on iPhone Duo")
        case .closed: return T("Ouvrez le téléphone pour utiliser l'application", "Open your phone to use the app")
        case .turn: return T("Tournez le téléphone", "Turn your phone")
        default: return T("Pliez le téléphone à angle droit", "Fold your phone at a right angle")
        }
    }

    private var text: String {
        switch gate {
        case .noHinge:
            return T("Cette app a besoin d'un écran qui se plie : l'objet tient debout dans le coin de l'écran plié, comme un hologramme.",
                     "This app needs a screen that folds: the object stands in the corner of the folded screen, like a hologram.")
        case .closed:
            return T("Puis pliez-le à angle droit et posez-le, une moitié à plat sur la table.",
                     "Then fold it at a right angle and set it down, one half flat on the table.")
        case .turn:
            return T("Le pli doit être à l'horizontale : une moitié à plat sur la table, l'autre relevée face à vous.",
                     "The fold must be horizontal: one half flat on the table, the other raised, facing you.")
        default:
            return T("Posez-le comme un petit ordinateur portable : une moitié à plat sur la table, l'autre relevée face à vous.",
                     "Set it down like a tiny laptop: one half flat on the table, the other raised, facing you.")
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            LogoMark(size: 104)
            Text("Fold Holo")
                .font(.system(size: 30, weight: .bold, design: .rounded))
            Text(title)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
            Button(action: pro) {
                Label("Fold Holo Pro", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            .padding(.top, 8)
            .accessibilityIdentifier("gate.pro")
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

/// Le logo de l'app : le téléphone plié en équerre et l'hologramme qui se dresse dans son coin.
struct LogoMark: View {
    let size: CGFloat

    var body: some View {
        Image("Logo")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - L'anneau qui attend

/// Tant que l'objet n'est pas appelé, il n'y a sur la scène que l'anneau de lumière, et cette ligne en bas de la
/// moitié à plat : toucher l'écran (ou la ligne elle-même) fait apparaître l'objet.
/// Les vœux de fin d'année, sur la moitié relevée : ils arrivent quand le sapin est presque entier, et restent
/// dans le plan de l'écran, comme le semis de points.
private struct FestiveGreeting: View {
    @State private var shown = false

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.title2)
                .foregroundStyle(Color(hex: 0xFFD86B))
            Text(T("Joyeuses fêtes de fin d'année !", "Happy holidays!"))
                .font(.system(size: 30, weight: .semibold, design: .serif))
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFF3C4), Color(hex: 0xFFC94A)],
                                                startPoint: .top, endPoint: .bottom))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            Text(T("Un petit cadeau de lumière, rien que pour vous.", "A little gift of light, just for you."))
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.82))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .padding(.top, 30)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .shadow(color: Color(hex: 0xFFC94A, opacity: 0.45), radius: 12)
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 14)
        .scaleEffect(shown ? 1 : 0.94)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 0.9).delay(1.0)) { shown = true }
        }
    }
}

private struct SummonHint: View {
    @ObservedObject var show: Showcase
    let name: String
    /// Vrai : ce qui attend est la surprise des fêtes, et la ligne ne dit pas ce que c'est.
    var surprise = false
    let act: () -> Void

    @State private var lit = false

    var body: some View {
        VStack(spacing: 2) {
            Spacer(minLength: 0)
            Button(action: act) {
                Label(surprise ? T("Touchez pour ouvrir votre surprise", "Tap to open your surprise")
                               : TF("Touchez pour faire apparaître : %@", "Tap to bring up: %@", name),
                      systemImage: surprise ? "gift.fill" : "hand.tap.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(hex: Room.haloTint))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .shadow(color: Color(hex: Room.haloTint, opacity: 0.55), radius: 8)
            // La ligne respire, comme l'anneau.
            .opacity(lit ? 1 : 0.55)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { lit = true }
            }
            // C'est le moment où l'on installe le téléphone : la bonne position est dite ici aussi.
            PoseLine(show: show, readout: show.readout, pose: show.pose)
                .shadow(color: .black.opacity(0.5), radius: 3)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 22)
    }
}

// MARK: - La bonne position

/// La position de l'écran et du spectateur, en une ligne : l'ouverture de la charnière sur un petit cadran, puis
/// ce qu'il faut corriger pour que l'illusion soit la meilleure, ou ce que fait le suivi quand il n'y a rien à
/// corriger.
private struct PoseLine: View {
    @EnvironmentObject private var settings: Settings
    @ObservedObject var show: Showcase
    @ObservedObject var readout: CornerReadout
    @ObservedObject var pose: PoseReadout

    private enum Mood {
        case good, fix, plain
    }

    var body: some View {
        // Accès à la caméra refusé : la ligne devient un bouton vers les réglages de l'app, seul endroit où on
        // peut le rendre. Sans caméra, le point de vue ne suit plus les yeux.
        if refused {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                row
            }
            .buttonStyle(.plain)
            .accessibilityHint(T("Ouvre les réglages de l'app", "Opens the app's settings"))
        } else {
            row
        }
    }

    /// Le suivi se rabat sur l'inclinaison parce que l'accès à la caméra a été refusé (ou interdit par un contrôle
    /// parental), et non parce que l'appareil n'a pas de caméra utilisable.
    private var refused: Bool {
        guard show.mode == .tilt else { return false }
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        return status == .denied || status == .restricted
    }

    private var row: some View {
        let (words, mood) = verdict
        return HStack(spacing: 7) {
            if let degrees = readout.degrees {
                HingeGauge(degrees: degrees)
                    .stroke(tint(mood), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 20, height: 13)
            } else {
                Circle().fill(tint(mood)).frame(width: 7, height: 7)
            }
            Text(line(words))
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.66))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line(words))
    }

    private func line(_ words: String?) -> String {
        var parts: [String] = []
        if let degrees = readout.degrees { parts.append("\(degrees)°") }
        if let words { parts.append(words) }
        return parts.joined(separator: " · ")
    }

    /// Vert : rien à corriger. Orange : quelque chose à corriger, ou un visage que la caméra cherche. Gris : le
    /// suivi ne passe pas par la caméra.
    private func tint(_ mood: Mood) -> Color {
        switch mood {
        case .good: return Color(hex: 0x4CD964)
        case .fix: return Color(hex: 0xFF9F0A)
        case .plain: return Color.white.opacity(0.4)
        }
    }

    /// Ce qu'il y a à dire, dans l'ordre : la caméra refusée, l'écran ou le spectateur mal placé, le visage que la
    /// caméra ne trouve pas, puis ce que fait le suivi.
    private var verdict: (String?, Mood) {
        // Sans accès à la caméra rien ne suit les yeux : c'est la première chose à dire, et la ligne mène aux réglages.
        if refused { return (T("Caméra refusée : touchez ici pour l'autoriser", "Camera access denied: tap here to allow it"), .fix) }
        if let advice = pose.advice, advice != .ideal { return (advice.text, .fix) }
        switch show.mode {
        case .face, .camera:
            if !show.seen { return (T("Placez votre visage face à l'écran", "Bring your face in front of the screen"), .fix) }
            return (pose.advice == .ideal ? PoseAdvice.ideal.text : T("Votre regard est suivi", "Following your eyes"), .good)
        case .tilt:
            return (T("Sans caméra : inclinez l'appareil", "No camera: tilt the device"), .plain)
        case .simulated:
            return (T("Visage simulé", "Simulated face"), .plain)
        case .none:
            return (settings.tuning.tracking ? nil : T("Suivi du visage coupé", "Face tracking off"), .plain)
        }
    }
}

/// L'écran plié vu de profil : la moitié posée, à plat, et la moitié relevée, ouverte de `degrees`.
struct HingeGauge: SwiftUI.Shape {
    var degrees: Int

    /// Où est le bout de la moitié relevée, pour une charnière en `pivot` et une moitié longue de `length` : à
    /// 90° elle est debout, au-delà elle part en arrière (vers la gauche).
    static func tip(degrees: Int, pivot: CGPoint, length: CGFloat) -> CGPoint {
        let angle = CGFloat(max(0, min(180, degrees))) * .pi / 180
        return CGPoint(x: pivot.x + length * cos(angle), y: pivot.y - length * sin(angle))
    }

    func path(in rect: CGRect) -> Path {
        let length = min(rect.height - 2, rect.width / 2 - 1)
        let pivot = CGPoint(x: rect.midX, y: rect.maxY - 1)
        var path = Path()
        path.move(to: HingeGauge.tip(degrees: degrees, pivot: pivot, length: length))
        path.addLine(to: pivot)
        path.addLine(to: CGPoint(x: pivot.x + length, y: pivot.y))
        return path
    }
}

// MARK: - Les commandes

/// Sur la moitié à plat, tout en bas : l'état du suivi, puis une pastille flottante. Elle porte la vignette et le
/// nom de l'objet (les toucher déplie la galerie, rangée par onglets), la taille, et un menu pour tout le reste.
/// Le haut de cette moitié reste libre : le doigt y tourne l'objet.
private struct ControlsView: View {
    @EnvironmentObject private var settings: Settings
    @EnvironmentObject private var shop: Shop
    @ObservedObject var show: Showcase
    @ObservedObject var readout: CornerReadout
    let open: (RootView.Sheet) -> Void
    let importModel: () -> Void
    /// Renvoie l'objet : il ne reste que l'anneau.
    let dismiss: () -> Void
    let touched: () -> Void

    /// Ce qui est déplié au-dessus de la pastille : la galerie ou le curseur de taille.
    enum Tray {
        case objects, size
    }

    @State private var tray: Tray?
    /// L'onglet ouvert de la galerie.
    @State private var shelf = Shelf.featured

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            if tray == .objects {
                objects
            } else if tray == .size {
                SizeSlider(value: $settings.tuning.cornerZoom, range: Layout.cornerZoom, touched: touched)
            } else {
                if settings.tuning.exhibit == Monuments.id {
                    MonumentSlider(touched: touched)
                } else if settings.tuning.exhibit == CardPack.id {
                    PackBar(touched: touched)
                } else if settings.tuning.exhibit == Twist.id {
                    TwistPad(touched: touched)
                }
                caption
            }
            bar
        }
        .padding(.bottom, 16)
        .onAppear {
            #if DEBUG
            // Pour les captures : « -tray objects » ou « -tray size » déplie d'avance.
            switch UserDefaults.standard.string(forKey: "tray") {
            case "objects": tray = .objects
            case "size": tray = .size
            default: break
            }
            // « -shelf objects » ouvre la galerie sur cet onglet.
            if let wanted = UserDefaults.standard.string(forKey: "shelf").flatMap(Shelf.init(rawValue:)) { shelf = wanted }
            #endif
        }
    }

    // MARK: Le nom de l'objet et la position

    private var caption: some View {
        PoseLine(show: show, readout: readout, pose: show.pose)
            .padding(.horizontal, 28)
            .shadow(color: .black.opacity(0.5), radius: 3)
    }

    private var title: String {
        if settings.tuning.exhibit == Gallery.imported { return T("Mon modèle", "My model") }
        return Gallery.all.first { $0.id == settings.tuning.exhibit }?.name ?? ""
    }

    private var symbol: String {
        if settings.tuning.exhibit == Gallery.imported { return "cube.fill" }
        return Gallery.all.first { $0.id == settings.tuning.exhibit }?.symbol ?? "sparkles"
    }

    /// La couleur du modèle importé par le spectateur, qui n'a pas de carte.
    private static let ownTint: UInt32 = 0x8E9AAF

    private var tint: UInt32 {
        settings.tuning.exhibit == Gallery.imported ? ControlsView.ownTint : Cards.tint(of: settings.tuning.exhibit)
    }

    // MARK: La barre

    private var bar: some View {
        HStack(spacing: 2) {
            Button {
                unfold(.objects)
                touched()
            } label: {
                HStack(spacing: 10) {
                    Thumb(symbol: symbol, tint: tint, picture: Vignette.image(settings.tuning.exhibit), size: 40)
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Image(systemName: tray == .objects ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.white.opacity(0.5))
                }
                .padding(.leading, 2)
                .padding(.trailing, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(T("Choisir l'objet", "Choose the object"))
            .accessibilityValue(title)
            key("arrow.up.left.and.arrow.down.right", T("Taille de l'objet", "Object size"), on: tray == .size) { unfold(.size) }
            Menu {
                Toggle(isOn: $settings.tuning.autoSpin) {
                    Label(T("Rotation automatique", "Automatic rotation"), systemImage: "arrow.triangle.2.circlepath")
                }
                Toggle(isOn: $settings.tuning.sound) {
                    Label(T("Sons", "Sounds"), systemImage: "speaker.wave.2.fill")
                }
                Button {
                    show.recenter()
                } label: {
                    Label(T("Recentrer", "Recentre"), systemImage: "scope")
                }
                Divider()
                Button {
                    open(.settings)
                } label: {
                    Label(T("Réglages", "Settings"), systemImage: "slider.horizontal.3")
                }
                Button {
                    dismiss()
                } label: {
                    Label(T("Ranger l'objet", "Hide the object"), systemImage: "arrow.down.to.line")
                }
                Button {
                    importModel()
                } label: {
                    Label(T("Importer un modèle", "Import a model"), systemImage: shop.owned ? "square.and.arrow.down" : "lock.fill")
                }
                Button {
                    open(.pro)
                } label: {
                    Label("Fold Holo Pro", systemImage: shop.owned ? "checkmark.seal.fill" : "sparkles")
                }
                Button {
                    open(.tutorial)
                } label: {
                    Label(T("Tutoriel des gestes", "Gesture tutorial"), systemImage: "hand.raised.fill")
                }
                Button {
                    open(.guide)
                } label: {
                    Label(T("Guide d'installation", "Setup guide"), systemImage: "questionmark.circle")
                }
            } label: {
                glyph("ellipsis", on: false)
            }
            .accessibilityLabel(T("Plus", "More"))
            .simultaneousGesture(TapGesture().onEnded { touched() })
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(Color(hex: 0x14161C, opacity: 0.86), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .padding(.horizontal, 16)
    }

    private func unfold(_ wanted: Tray) {
        withAnimation(.easeInOut(duration: 0.2)) { tray = tray == wanted ? nil : wanted }
    }

    private func key(_ symbol: String, _ label: String, value: String? = nil, on: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button {
            run()
            touched()
        } label: {
            glyph(symbol, on: on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(value ?? "")
    }

    private func glyph(_ symbol: String, on: Bool) -> some View {
        Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(on ? Color.black : Color.white)
            .frame(width: 44, height: 44)
            .background(on ? Color.white : Color.clear, in: Circle())
            .contentShape(Circle())
    }

    // MARK: Les objets

    /// La galerie : des onglets, et sous eux une grille de vignettes rondes. Le modèle du spectateur, s'il en a
    /// importé un, et l'importation sont rangés avec les objets. Sans Fold Holo Pro, ce qui n'est pas offert porte
    /// un cadenas et ouvre la carte d'achat.
    private var objects: some View {
        VStack(spacing: 12) {
            tabs
            ScrollView(.vertical, showsIndicators: false) {
                grid.padding(.vertical, 2)
            }
            .frame(height: 192)
        }
        .padding(12)
        .background(ControlsView.panel, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        .frame(maxWidth: 460)
        .padding(.horizontal, 12)
    }

    /// Le fond du panneau de la galerie.
    private static let panel = Color(hex: 0x14161C, opacity: 0.92)

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(Shelf.allCases) { one in
                tab(one)
            }
        }
        .padding(3)
        .background(Color.white.opacity(0.07), in: Capsule())
    }

    private func tab(_ one: Shelf) -> some View {
        let chosen = shelf == one
        let ink: Color = chosen ? Color.white : Color.white.opacity(0.6)
        let ground: Color = chosen ? Color.white.opacity(0.18) : Color.clear
        let traits: AccessibilityTraits = chosen ? .isSelected : []
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { shelf = one }
            touched()
        } label: {
            Text(one.name)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(ink)
                .padding(.vertical, 8)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .background(ground, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(traits)
    }

    private var grid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 5)
        return LazyVGrid(columns: columns, spacing: 10) {
            ForEach(Gallery.items(on: shelf)) { item in
                entry(item)
            }
            if shelf == .objects {
                if Gallery.hasModel, shop.owned {
                    cell(T("Mon modèle", "My model"), symbol: "cube.fill", tint: ControlsView.ownTint, picture: nil,
                         on: settings.tuning.exhibit == Gallery.imported, locked: false) {
                        pick(Gallery.imported)
                    }
                }
                cell(T("Importer", "Import"), symbol: "square.and.arrow.down", tint: 0x3A4152, picture: nil, on: false,
                     locked: !shop.owned) {
                    importModel()
                }
            }
        }
    }

    private func entry(_ item: ExhibitInfo) -> some View {
        let id = item.id
        return cell(item.name, symbol: item.symbol, tint: Cards.tint(of: id), picture: Vignette.image(id),
                    on: settings.tuning.exhibit == id, locked: !shop.allows(id)) {
            pick(id)
        }
    }

    private func cell(_ title: String, symbol: String, tint: UInt32, picture: UIImage?, on: Bool, locked: Bool,
                      _ run: @escaping () -> Void) -> some View {
        let ink: Color = on ? Color.white : Color.white.opacity(0.72)
        let traits: AccessibilityTraits = on ? .isSelected : []
        return Button {
            run()
            touched()
        } label: {
            VStack(spacing: 5) {
                Thumb(symbol: symbol, tint: tint, picture: picture, size: 52, on: on, locked: locked)
                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 26, alignment: .top)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(Text(verbatim: locked ? "Fold Holo Pro" : ""))
        .accessibilityAddTraits(traits)
    }

    private func pick(_ id: String) {
        if shop.allows(id) {
            settings.tuning.exhibit = id
        } else {
            open(.pro)
        }
    }
}

/// La vignette ronde d'un objet : sa photo quand l'app en embarque une, sinon son signe sur un disque de sa couleur.
struct Thumb: View {
    let symbol: String
    let tint: UInt32
    var picture: UIImage?
    var size: CGFloat = 52
    /// Vrai : c'est l'objet exposé.
    var on = false
    /// Vrai : il vient avec Fold Holo Pro.
    var locked = false

    var body: some View {
        let rim: Color = on ? Color.white : Color.white.opacity(0.16)
        let rimWidth: CGFloat = on ? 2.5 : 1
        let fade: Double = locked ? 0.6 : 1
        return face
            .frame(width: size, height: size)
            .clipShape(Circle())
            .opacity(fade)
            .overlay(Circle().strokeBorder(rim, lineWidth: rimWidth))
            .overlay(alignment: .bottomTrailing) { padlock }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var face: some View {
        if let picture {
            Image(uiImage: picture)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
        } else {
            let shades: [Color] = [Color(hex: tint), Color(hex: tint, opacity: 0.45), Color(hex: 0x10131C)]
            let glyphSize: CGFloat = size * 0.4
            ZStack {
                RadialGradient(colors: shades, center: UnitPoint(x: 0.36, y: 0.3), startRadius: 1, endRadius: size * 0.8)
                Image(systemName: symbol)
                    .font(.system(size: glyphSize, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .shadow(color: Color.black.opacity(0.4), radius: 2, y: 1)
            }
        }
    }

    @ViewBuilder
    private var padlock: some View {
        if locked {
            let side: CGFloat = size * 0.36
            Image(systemName: "lock.fill")
                .font(.system(size: size * 0.19, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: side, height: side)
                .background(Color(hex: 0x14161C), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
        }
    }
}

/// Les photos des vignettes, embarquées dans l'app (`<identifiant>-vignette.jpg`) et lues une seule fois.
enum Vignette {
    private static let lock = NSLock()
    private static var known: [String: UIImage?] = [:]

    static func image(_ id: String) -> UIImage? {
        lock.lock()
        defer { lock.unlock() }
        if let seen = known[id] { return seen }
        let image = Bundle.main.url(forResource: id + "-vignette", withExtension: "jpg").flatMap { UIImage(contentsOfFile: $0.path) }
        known.updateValue(image, forKey: id)
        return image
    }
}

/// Le fond noir à points de la scène, dessiné à plat : derrière l'accueil et les consignes, quand il n'y a pas de
/// scène. Un point plus gros tous les cinq, dont une colonne sur l'axe de l'écran, comme dans le décor.
struct DotField: View {
    static let pitch: CGFloat = 26
    /// Son éclat derrière un texte : assez pour le reconnaître, pas assez pour gêner la lecture.
    static let dimmed = 0.5

    var body: some View {
        Canvas { context, size in
            let pitch = DotField.pitch
            let half = Int((size.width / 2 / pitch).rounded(.up))
            let rows = Int((size.height / pitch).rounded(.up))
            for row in 0...max(0, rows) {
                for column in -half...half {
                    let big = column % Tex.dotsAcross == 0 && row % Tex.dotsAcross == Tex.dotsAcross / 2
                    let kind = big ? Tex.bigDot : Tex.smallDot
                    let r = pitch * kind.radius
                    let x = size.width / 2 + CGFloat(column) * pitch, y = (CGFloat(row) + 0.5) * pitch
                    context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                                 with: .color(Color(hex: kind.grey)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Un curseur couché : à droite plus grand, à gauche plus petit. La course est logarithmique, pour que doubler la
/// taille demande le même geste d'où que l'on parte.
private struct SizeSlider: View {
    @Binding var value: Float
    let range: ClosedRange<Float>
    let touched: () -> Void

    private static let size = CGSize(width: 264, height: 44)
    private static let inset: CGFloat = 36

    /// La place du repère le long de la course : 0 à gauche, 1 à droite.
    static func fraction(of value: Float, in range: ClosedRange<Float>) -> CGFloat {
        let v = max(range.lowerBound, min(range.upperBound, value))
        return CGFloat(log(v / range.lowerBound) / log(range.upperBound / range.lowerBound))
    }

    static func value(at fraction: CGFloat, in range: ClosedRange<Float>) -> Float {
        let f = Float(max(0, min(1, fraction)))
        return range.lowerBound * pow(range.upperBound / range.lowerBound, f)
    }

    var body: some View {
        let track = SizeSlider.size.width - 2 * SizeSlider.inset
        let at = SizeSlider.fraction(of: value, in: range)
        ZStack {
            Capsule().fill(.ultraThinMaterial)
            HStack {
                Image(systemName: "minus")
                Spacer()
                Image(systemName: "plus")
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(.white.opacity(0.7))
            .padding(.horizontal, 13)
            // Des graduations fines, et le repère de la taille en cours.
            HStack(spacing: 0) {
                ForEach(0..<9, id: \.self) { index in
                    Rectangle().fill(Color.white.opacity(0.28)).frame(width: 1, height: 12)
                    if index < 8 { Spacer(minLength: 0) }
                }
            }
            .frame(width: track)
            Capsule()
                .fill(Color.white)
                .frame(width: 5, height: 26)
                .offset(x: at * track - track / 2)
        }
        .frame(width: SizeSlider.size.width, height: SizeSlider.size.height)
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .contentShape(Capsule())
        // Le petit est toujours à gauche, même dans une langue qui s'écrit de droite à gauche.
        .environment(\.layoutDirection, .leftToRight)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    value = SizeSlider.value(at: (drag.location.x - SizeSlider.inset) / track, in: range)
                    touched()
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Taille de l'objet", "Object size"))
        .accessibilityValue("\(Int((value * 100).rounded())) %")
        .accessibilityAdjustableAction { direction in
            let step: CGFloat = direction == .increment ? 0.1 : -0.1
            value = SizeSlider.value(at: SizeSlider.fraction(of: value, in: range) + step, in: range)
        }
    }
}

// MARK: - L'accueil

/// Le premier lancement. Un petit projecteur s'allume et le logo se matérialise comme un hologramme ; puis trois
/// écrans disent comment s'y prendre, chacun avec son image projetée de la même façon. La caméra n'est demandée
/// qu'après, une fois dit à quoi elle sert.
private struct OnboardingView: View {
    let done: () -> Void
    @State private var page = OnboardingView.firstPage

    private struct Step {
        /// Le symbole projeté ; rien : le logo.
        let symbol: String?
        let title: String
        let text: String
        var note: String?
    }

    #if DEBUG
    /// Pour les captures d'écran : « -page 2 » ouvre l'accueil à cet écran.
    private static var firstPage: Int { max(0, min(3, UserDefaults.standard.integer(forKey: "page"))) }
    #else
    private static let firstPage = 0
    #endif

    private var steps: [Step] {
        [
            Step(symbol: nil, title: "Fold Holo",
                 text: T("L'objet tient debout dans le coin de votre écran plié, comme un hologramme.",
                         "The object stands in the corner of your folded screen, like a hologram.")),
            Step(symbol: "laptopcomputer", title: T("Pliez le téléphone à angle droit", "Fold your phone at a right angle"),
                 text: T("Posez-le comme un petit ordinateur portable : une moitié à plat sur la table, l'autre relevée face à vous.",
                         "Set it down like a tiny laptop: one half flat on the table, the other raised, facing you.")),
            Step(symbol: "eye.fill", title: T("La caméra avant suit votre regard", "The front camera follows your eyes"),
                 text: T("L'image se redessine à chaque instant pour l'endroit exact d'où vous regardez. Bougez la tête : vous faites le tour de l'objet.",
                         "The picture is redrawn at every instant for the exact spot you are looking from. Move your head: you look around the object."),
                 note: T("Les images de la caméra sont analysées sur l'appareil, jamais enregistrées ni envoyées.",
                         "Camera images are analysed on the device, never recorded and never sent.")),
            Step(symbol: "sparkles", title: T("Le secret : fermez un œil", "The secret: close one eye"),
                 text: T("Avec un seul œil, le cerveau n'a plus aucun moyen de savoir que l'écran est plat.",
                         "With one eye only, your brain has no way left to tell the screen is flat.")),
        ]
    }

    var body: some View {
        let all = steps
        let index = max(0, min(all.count - 1, page))
        let step = all[index]
        let last = index == all.count - 1
        VStack(spacing: 10) {
            Spacer(minLength: 0)
            // Chaque écran a son hologramme, qui se matérialise quand on y arrive.
            HoloStage(side: step.symbol == nil ? 112 : 92) { picture(step) }
                .id(index)
            Text(step.title)
                .font(.system(size: step.symbol == nil ? 34 : 22, weight: .bold, design: .rounded))
                .foregroundStyle(Holo.ink)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
            Text(step.text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
            if let note = step.note {
                Label(note, systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(Holo.blue)
                    .multilineTextAlignment(.leading)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                ForEach(0..<all.count, id: \.self) { i in
                    Capsule()
                        .fill(i == index ? Holo.blue : Color.white.opacity(0.25))
                        .frame(width: i == index ? 20 : 7, height: 7)
                }
            }
            .accessibilityHidden(true)
            Button {
                if last {
                    done()
                } else {
                    withAnimation(.easeInOut(duration: 0.25)) { page = index + 1 }
                }
            } label: {
                Text(last ? T("Commencer", "Start") : T("Continuer", "Continue"))
                    .font(.headline)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Holo.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func picture(_ step: Step) -> some View {
        if let symbol = step.symbol {
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .padding(10)
                .foregroundStyle(Holo.ink)
        } else {
            LogoMark(size: 112)
        }
    }
}

/// Les couleurs des hologrammes de l'interface.
enum Holo {
    static let blue = Color(hex: 0x58C8FF)
    static let violet = Color(hex: 0xA878FF)
    /// Du bleu au violet, comme le trait du logo.
    static let ink = LinearGradient(colors: [blue, violet], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// De 0 à 1 pendant que `t` va de `from` à `to`.
    static func ramp(_ t: Double, _ from: Double, _ to: Double) -> Double {
        guard to > from else { return t >= to ? 1 : 0 }
        return max(0, min(1, (t - from) / (to - from)))
    }
}

/// Un hologramme d'interface : un petit projecteur s'allume, son faisceau monte, et ce qu'il montre se dessine de
/// bas en haut sous une barre de lumière, strié de lignes qui défilent. L'image tremble tant qu'elle n'est pas
/// stable, puis flotte doucement. Tout est fonction du temps écoulé depuis l'apparition de la vue.
struct HoloStage<Content: View>: View {
    let side: CGFloat
    private let content: () -> Content
    @State private var start = Date()

    init(side: CGFloat, @ViewBuilder content: @escaping () -> Content) {
        self.side = side
        self.content = content
    }

    var body: some View {
        TimelineView(.animation) { context in
            drawn(at: context.date.timeIntervalSince(start))
        }
        .frame(width: side * 1.6, height: side * 1.42)
        .accessibilityHidden(true)
    }

    private func drawn(at t: Double) -> some View {
        let lit: Double = Holo.ramp(t, 0, 0.35)
        let reveal: Double = Holo.ramp(t, 0.3, 1.4)
        let settled: Double = Holo.ramp(t, 1.4, 2.0)
        let shake: Double = (1 - settled) * (0.5 + 0.5 * sin(t * 47))
        let pulse: Double = 0.85 + 0.15 * sin(t * 2.2)
        let drawing: Bool = reveal > 0 && reveal < 1
        let lift: CGFloat = side * 0.2
        let float: CGFloat = CGFloat(settled * 3 * sin(t * 1.6))
        let jitter: CGFloat = CGFloat((1 - settled) * 2.5 * sin(t * 131))
        let shown: CGFloat = side * CGFloat(reveal)
        let lines: Double = 0.9 - 0.45 * settled
        return ZStack(alignment: .bottom) {
            // Le faisceau, du projecteur vers le haut.
            Beam()
                .fill(LinearGradient(colors: [Holo.blue.opacity(0.42), Holo.blue.opacity(0)], startPoint: .bottom, endPoint: .top))
                .frame(width: side * 1.6, height: side * 1.3)
                .opacity(lit * pulse)
            // Ce qu'il montre : dessiné de bas en haut, strié.
            content()
                .frame(width: side, height: side)
                .overlay(ScanLines(time: t).opacity(lines).blendMode(.destinationOut))
                .compositingGroup()
                .mask(alignment: .bottom) { Rectangle().frame(height: shown) }
                .opacity(1 - 0.45 * shake)
                .shadow(color: Holo.blue.opacity(0.65 * reveal), radius: 14)
                .offset(x: jitter, y: float - lift)
            // La barre de lumière qui le dessine.
            Capsule()
                .fill(Color(hex: 0xC8F0FF))
                .frame(width: side * 1.2, height: 3)
                .shadow(color: Holo.blue, radius: 8)
                .offset(y: -lift - shown)
                .opacity(drawing ? 1 : 0)
            // Le projecteur.
            Ellipse()
                .stroke(Holo.blue, lineWidth: 2.5)
                .frame(width: side * 0.66, height: side * 0.14)
                .shadow(color: Holo.blue, radius: 6)
                .opacity(lit)
        }
    }
}

/// Le faisceau d'un projecteur : étroit en bas, large en haut.
private struct Beam: SwiftUI.Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX - rect.width * 0.16, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX + rect.width * 0.16, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// Des lignes d'hologramme qui montent avec le temps. Posées sur une image, elles y creusent des rayures.
private struct ScanLines: View {
    /// Le temps, en secondes.
    let time: Double

    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 5
            var y = size.height + step - CGFloat((time * 14).truncatingRemainder(dividingBy: 5))
            while y > -step {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1.5)), with: .color(Color.black.opacity(0.55)))
                y -= step
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Les réglages

/// Une ligne sur l'objet montré, en haut de la moitié relevée.
private struct SceneNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Color.white.opacity(0.82))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.5)))
            // Sous la caméra de l'écran : plus haut, elle coupe le texte en deux.
            .padding(.top, 68)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Ce que le suivi de la main coûte en ce moment, mesuré sur l'appareil. Rien n'est affiché qui n'ait été mesuré.
private struct HandMeasureRow: View {
    let wanted: Int
    let measure: () -> HandMeasure?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            Text(HandMeasureRow.text(measure(), wanted: wanted))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    static func text(_ measure: HandMeasure?, wanted: Int) -> String {
        guard let measure else {
            return T("Pas encore de mesure : appelez l'hologramme et montrez la main à la caméra.",
                     "No measurement yet: summon the hologram and show your hand to the camera.")
        }
        let ms = measure.milliseconds.formatted(.number.precision(.fractionLength(1)))
        var text = measure.rate > 0
            ? TF("Mesuré : %@ ms par image, %@ analyses par seconde.", "Measured: %@ ms per frame, %@ analyses per second.",
                 ms, measure.rate.formatted(.number.precision(.fractionLength(0))))
            : TF("Mesuré : %@ ms par image.", "Measured: %@ ms per frame.", ms)
        if wanted == 1, measure.engine != 1 {
            text += " " + T("Modèles MediaPipe indisponibles : la détection d'Apple est utilisée.",
                            "MediaPipe models unavailable: Apple's detection is used.")
        }
        return text
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var settings: Settings
    @EnvironmentObject private var shop: Shop
    @Environment(\.dismiss) private var dismiss
    let calibrate: () -> Void
    /// Ouvre le réglage guidé de la vue (« 1 ou 2 ? »).
    let exam: () -> Void
    let pro: () -> Void
    let tutorial: () -> Void
    /// La dernière mesure du suivi de la main, lue deux fois par seconde tant que l'écran est ouvert.
    let handMeasure: () -> HandMeasure?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        pro()
                    } label: {
                        HStack {
                            Label("Fold Holo Pro", systemImage: shop.owned ? "checkmark.seal.fill" : "sparkles")
                            Spacer()
                            Text(shop.owned ? T("Activé", "On") : T("Tous les objets", "Every object"))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    Toggle(T("Rotation automatique", "Automatic rotation"), isOn: $settings.tuning.autoSpin)
                    Toggle(T("Sons", "Sounds"), isOn: $settings.tuning.sound)
                }
                Section {
                    Toggle(T("Gestes de la main", "Hand gestures"), isOn: $settings.tuning.hands)
                    Button(T("Tutoriel des gestes", "Gesture tutorial")) { tutorial() }
                } footer: {
                    Text(T("Devant l'écran, sans le toucher : un balayage franc de la main ouverte change d'hologramme ; pincez pour l'attraper, puis déplacez la main de côté pour le tourner, vers le haut ou le bas pour le grossir ou le réduire ; des ronds de l'index le font tourner. La caméra avant voit la main ; les images restent sur l'appareil.",
                           "In front of the screen, without touching it: a clear sweep of your open hand changes the hologram; pinch to grab it, then move your hand sideways to turn it, up or down to make it bigger or smaller; circles with your index finger turn it. The front camera sees your hand; the images stay on the device."))
                }
                if settings.tuning.hands {
                    Section {
                        Picker(T("Détection de la main", "Hand detection"), selection: $settings.tuning.handEngine) {
                            Text("Apple").tag(0)
                            Text(T("MediaPipe (essai)", "MediaPipe (trial)")).tag(1)
                        }
                        HandMeasureRow(wanted: settings.tuning.handEngine, measure: handMeasure)
                    } footer: {
                        Text(T("« MediaPipe (essai) » repère 21 points de la main avec les modèles de MediaPipe (Google, licence Apache 2.0). Ils tournent sur l'appareil, sans la bibliothèque de Google : rien n'est envoyé. La profondeur des doigts est une estimation du modèle, pas une mesure.",
                               "“MediaPipe (trial)” finds 21 points of your hand with MediaPipe's models (Google, Apache 2.0 licence). They run on the device, without Google's library: nothing is sent. Finger depth is the model's estimate, not a measurement."))
                    }
                }
                Section {
                    Toggle(T("Suivi du visage", "Face tracking"), isOn: $settings.tuning.tracking)
                    Picker(T("Œil suivi", "Tracked eye"), selection: $settings.tuning.eye) {
                        Text(T("Gauche", "Left")).tag(1)
                        Text(T("Les deux", "Both")).tag(0)
                        Text(T("Droit", "Right")).tag(2)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(T("Suivi coupé, la caméra est éteinte et la vue reste au point de vue par défaut. Si vous fermez un œil, choisissez ici celui qui reste ouvert.",
                           "With tracking off, the camera is off and the view stays at the default viewpoint. If you close one eye, pick the one that stays open."))
                }
                Section {
                    Picker(T("Écran toujours allumé", "Keep the screen on"), selection: $settings.tuning.awake) {
                        Text(T("Pendant la charge", "While charging")).tag(0)
                        Text(T("Toujours", "Always")).tag(1)
                        Text(T("Jamais", "Never")).tag(2)
                    }
                    Button(T("Réglage guidé de la vue", "Guided view setup")) { exam() }
                    Button(T("Régler le pli et la taille réelle", "Adjust the fold and the true size")) { calibrate() }
                    NavigationLink(T("Guide d'installation", "Setup guide")) { GuideView(done: nil) }
                }
                Section(T("Crédits", "Credits")) {
                    Text(T("Objets 3D réalistes : jeu de données « SimReady Assets » de NVIDIA, licence Creative Commons Attribution 4.0 (CC BY 4.0). Fold Holo a allégé ces modèles et effacé deux inscriptions du réveil ; NVIDIA ne cautionne pas l'app. Dinosaures : Quaternius (CC0). Cartes des astres : NASA et USGS (domaine public).",
                           "Realistic 3D objects: NVIDIA's “SimReady Assets” dataset, Creative Commons Attribution 4.0 licence (CC BY 4.0). Fold Holo simplified these models and erased two inscriptions from the alarm clock; NVIDIA does not endorse the app. Dinosaurs: Quaternius (CC0). Planet maps: NASA and USGS (public domain)."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(verbatim: SimReady.source + "\n" + SimReady.license)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Section(T("Confidentialité", "Privacy")) {
                    Text(T("Fold Holo utilise la caméra avant pour savoir où sont vos yeux, voir votre main et, dans le miroir holographique, lire les expressions de votre visage. Les images sont analysées sur l'appareil, à l'instant, puis oubliées : rien n'est enregistré, rien n'est envoyé, et l'app ne se connecte à aucun serveur.",
                           "Fold Holo uses the front camera to know where your eyes are, to see your hand and, in the Holo mirror, to read your facial expressions. Images are analysed on the device, on the spot, then forgotten: nothing is recorded, nothing is sent, and the app connects to no server."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(T("Réglages", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("OK", "Done")) { dismiss() }
                }
            }
        }
    }
}

// MARK: - Le guide

private struct GuideView: View {
    let done: (() -> Void)?

    private var steps: [(String, String, String)] {
        [
            ("laptopcomputer", T("iPhone Duo : pliez-le à angle droit", "iPhone Duo: fold it at a right angle"),
             T("Posé comme un petit ordinateur portable, une moitié à plat sur la table. L'objet tient alors debout dans le coin, à cheval sur le pli.",
               "Set down like a tiny laptop, one half flat on the table. The object then stands in the corner, across the fold.")),
            ("viewfinder", T("La bonne position", "The right position"),
             T("Écran ouvert à 90°, posé sur une table. Votre visage en face, à 40 cm environ, le regard un peu au-dessus de l'écran, comme devant un ordinateur portable. Sous le nom de l'objet, une ligne vous dit quoi corriger.",
               "Screen open at 90°, set on a table. Your face in front of it, about 40 cm (16 in) away, looking from a little above the screen, as at a laptop. Under the object's name, a line tells you what to adjust.")),
            ("hand.tap.fill", T("Faites apparaître l'objet", "Bring up the object"),
             T("Touchez l'anneau de lumière : l'objet apparaît. Touchez l'anneau de nouveau pour le ranger. Sur la moitié posée, glissez le doigt de côté pour le tourner ; écartez deux doigts pour le grossir.",
               "Tap the ring of light: the object appears. Tap the ring again to hide it. On the flat half, slide a finger sideways to turn it; spread two fingers to make it bigger.")),
            ("eye.fill", T("Fermez un œil", "Close one eye"),
             T("C'est ce qui rend l'illusion totale. Dans les réglages, choisissez l'œil qui reste ouvert.",
               "This is what makes the illusion complete. In the settings, pick the eye that stays open.")),
            ("lightbulb.fill", T("Baissez la lumière", "Dim the lights"),
             T("Dans la pénombre, luminosité à fond, les bords de l'écran disparaissent.",
               "In a dim room, with brightness all the way up, the edges of the screen vanish.")),
            ("arrow.left.and.right", T("Bougez doucement", "Move slowly"),
             T("De côté, de haut en bas, plus près, plus loin. Une seule personne à la fois : l'image n'est juste que pour l'œil suivi.",
               "Sideways, up and down, closer, further. One person at a time: the picture is only right for the tracked eye.")),
        ]
    }

    var body: some View {
        List {
            ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: step.0)
                        .font(.title3)
                        .frame(width: 30)
                        .foregroundStyle(Color(hex: 0x9FB2FF))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(step.1).font(.headline)
                        Text(step.2).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle(T("Guide d'installation", "Setup guide"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let done {
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("OK", "Done")) { done() }
                }
            }
        }
    }
}

// MARK: - Le réglage du pli

/// Un panneau en bas de l'écran, la grille de réglage à la place de l'objet. Trois vérifications : les rails restent
/// droits en passant le pli (angle), le mât est vertical (hauteur du regard), la barre mesure 5 cm (taille réelle).
private struct CalibrationPanel: View {
    @EnvironmentObject private var settings: Settings
    @ObservedObject var show: Showcase
    let done: () -> Void

    var body: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 10) {
                if show.fold.role != .single {
                    // Chaque écran a ses propres corrections : on dit lequel est en train d'être réglé.
                    Text(show.displayLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if show.corner {
                    trim(T("Angle du pli", "Fold angle"), $settings.tuning.hingeTrim, -20...20,
                         T("Les deux rails jaunes doivent rester droits en passant le pli.", "The two yellow rails must stay straight across the fold."))
                    trim(T("Hauteur du regard", "Eye height"), $settings.tuning.tiltTrim, -25...25,
                         T("Le mât jaune doit paraître bien vertical.", "The yellow pole must look perfectly upright."))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Rectangle()
                        .fill(Color(hex: 0xFFD27A))
                        .frame(width: CGFloat(0.05 * show.pointsPerMeter), height: 3)
                    trim(T("Taille réelle", "True size"), $settings.tuning.scale, 0.85...1.15,
                         T("La barre ci-dessus doit mesurer exactement 5 cm.", "The bar above must measure exactly 5 cm."))
                }
                Menu {
                    Toggle(T("Inverser gauche-droite", "Flip left-right"), isOn: $settings.tuning.flipX)
                    Toggle(T("Inverser haut-bas", "Flip up-down"), isOn: $settings.tuning.flipY)
                    Toggle(T("Échanger les deux axes", "Swap the two axes"), isOn: $settings.tuning.swapAxes)
                    // La place de la caméra vient du système ou d'un relevé sur ce modèle ; les deux réglages à la
                    // main ne sont proposés que si l'on ne sait rien, ou si le spectateur a repris la main.
                    let folded = show.corner || show.fold.posture == .laptop || show.fold.posture == .book
                    if folded, show.lens.basis != .manual || !settings.tuning.cameraAuto {
                        Toggle(T("Place de la caméra automatique", "Automatic camera position"), isOn: $settings.tuning.cameraAuto)
                    }
                    if show.lens.basis == .manual {
                        if show.corner || show.fold.posture == .laptop {
                            Toggle(T("Caméra sur la moitié relevée", "Camera on the raised half"), isOn: $settings.tuning.cameraOnWall)
                        }
                        if show.fold.posture == .book {
                            Toggle(T("Caméra sur l'autre moitié", "Camera on the other half"), isOn: $settings.tuning.cameraAcross)
                        }
                    }
                } label: {
                    Label(T("La vue part du mauvais côté ?", "Does the view move the wrong way?"), systemImage: "arrow.triangle.2.circlepath")
                        .font(.footnote)
                }
                HStack {
                    Button(T("Remettre à zéro", "Reset")) {
                        settings.tuning.hingeTrim = 0
                        settings.tuning.tiltTrim = 0
                        settings.tuning.scale = 1
                        settings.tuning.flipX = false
                        settings.tuning.flipY = false
                        settings.tuning.swapAxes = false
                        settings.tuning.cameraOnWall = false
                        settings.tuning.cameraAcross = false
                        settings.tuning.cameraAuto = true
                    }
                    Spacer()
                    Button(T("Terminé", "Done")) { done() }
                        .fontWeight(.semibold)
                }
                .font(.subheadline)
            }
            .padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(10)
            .frame(maxWidth: 480)
        }
        .tint(Color(hex: 0x7AD7FF))
    }

    private func trim(_ title: String, _ value: Binding<Float>, _ range: ClosedRange<Float>, _ hint: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Slider(value: value, in: range)
            }
            Text(hint).font(.caption).foregroundStyle(.secondary)
        }
    }
}
