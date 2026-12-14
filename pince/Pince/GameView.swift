import SwiftUI
import SceneKit

// MARK: - L'écran de jeu

/// Le jeu, en plein écran. Pour les captures, `-previewSize 951x669` le dessine à une taille donnée
/// (celle de l'iPhone Duo ouvert, par exemple) au milieu de l'écran ; `-previewTurn YES` le couche d'un quart de tour,
/// pour filmer en large sur un simulateur qui reste debout.
struct RootView: View {
    var body: some View {
        #if DEBUG
        if let size = RootView.previewSize {
            ZStack {
                Color.black.ignoresSafeArea()
                GameView().frame(width: size.width, height: size.height).clipped()
                    .rotationEffect(.degrees(UserDefaults.standard.bool(forKey: "previewTurn") ? 90 : 0))
                    .frame(width: 10, height: 10)
            }
            .ignoresSafeArea()
        } else {
            GameView()
        }
        #else
        GameView()
        #endif
    }

    #if DEBUG
    private static let previewSize: CGSize? = {
        let parts = (UserDefaults.standard.string(forKey: "previewSize") ?? "").split(separator: "x").compactMap { Double($0) }
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }()
    #endif
}

struct GameView: View {
    @Environment(Game.self) private var game

    var body: some View {
        // Les marges sûres (encoche, barre du bas) se lisent ici : une fois qu'on dessine en plein écran,
        // elles sont annoncées à zéro.
        if game.poster {
            // L'affiche : la machine seule.
            MachineView(game: game, panel: 0, deck: false)
                .ignoresSafeArea()
        } else {
            GeometryReader { safe in
                screen(insets: safe.safeAreaInsets)
            }
        }
    }

    private func screen(insets: EdgeInsets) -> some View {
        GeometryReader { geo in
            let size = geo.size
            let wide = size.width > size.height
            // Téléphone couché : les commandes se posent dans les coins.
            let compact = wide && size.height < 520
            // Sur un grand écran, les commandes sont dessinées plus gros.
            let k: CGFloat = min(size.width, size.height) >= 700 ? 1.4 : 1
            // La hauteur du pupitre : la face avant de la machine, sous la vitre. Elle est en 3D elle aussi,
            // avec le bac où tombent les doudous ; les commandes sont posées dessus.
            // iPhone Duo à moitié plié, posé comme un ordinateur portable : la pliure passe au milieu. La machine prend
            // la moitié relevée, face au joueur ; le pupitre et le bac prennent la moitié posée sur la table.
            let laptop = game.halfFolded && !wide
            let panel = laptop ? size.height / 2
                : (wide ? max(120, size.height * (compact ? 0.27 : 0.22)) : min(250 * k, max(190 * k, size.height * 0.27)) + insets.bottom)
            ZStack {
                MachineView(game: game, panel: panel, deck: laptop)
                if laptop {
                    // La moitié posée à plat : le dessus du pupitre.
                    DeckSurface()
                        .frame(height: panel)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .transition(.opacity)
                }

                VStack(spacing: 0) {
                    ZStack {
                        CoinPill()
                        HStack {
                            TrackingBadge()
                            if Advent.visible() { AdventButton() }
                            Spacer()
                            if !game.shop.owned { PassPill() }
                            if compact { TopButtons() }
                        }
                    }
                    .padding(.horizontal, max(16, insets.leading + 8) / k)
                    .padding(.top, max(12, insets.top + 6) / k)
                    .frame(width: size.width / k)
                    .scaleEffect(k, anchor: .top)
                    .frame(width: size.width, alignment: .top)
                    Spacer(minLength: 0)
                    if compact {
                        CornerControls(height: size.height, insets: insets)
                    } else if laptop {
                        DeckConsole(width: size.width / k, height: (panel - insets.bottom) / k)
                            .frame(width: size.width / k)
                            .scaleEffect(k, anchor: .bottom)
                            .frame(width: size.width, height: panel - insets.bottom, alignment: .bottom)
                            .padding(.bottom, insets.bottom)
                    } else {
                        Group {
                            if wide {
                                // Écran couché : la machine prend toute la largeur, le pupitre tient sur une seule rangée.
                                WideConsole(height: (panel - insets.bottom) / k, trailing: max(14, insets.trailing + 6) / k)
                            } else {
                                ControlBar(width: size.width / k, height: (panel - insets.bottom) / k, wide: wide)
                            }
                        }
                            .frame(width: size.width / k)
                            .scaleEffect(k, anchor: .bottom)
                            .frame(width: size.width, height: panel - insets.bottom, alignment: .bottom)
                            .padding(.bottom, insets.bottom)
                    }
                }

                if let step = game.guide, game.prize == nil {
                    GuideBubble(step: step)
                        .scaleEffect(k, anchor: .top)
                        .padding(.horizontal, 14)
                        .padding(.top, max(12, insets.top + 6) + 52 * k)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }

                if game.showCollection {
                    Modal(onClose: { game.showCollection = false }) { CollectionCard() }
                }
                if game.showSettings {
                    Modal(onClose: { game.showSettings = false }) { SettingsCard() }
                }
                if let prize = game.prize {
                    Modal(onClose: { game.closePrize() }) { PrizeCard(prize: prize) }
                    Confetti().ignoresSafeArea()
                }
                if !game.introSeen {
                    Onboarding(insets: insets)
                        .transition(.opacity)
                }
                if let step = game.tuningStep {
                    Modal(onClose: nil) { TuningCard(step: step) }
                }
                if game.showPass {
                    Modal(onClose: { game.showPass = false }) { PassCard() }
                }
                if game.showAdvent {
                    Modal(onClose: { game.showAdvent = false }) { AdventCard() }
                }
                if let start = game.filmStart, game.prize == nil {
                    FilmCaptions(start: start)
                        .padding(.top, max(12, insets.top + 6) + 54)
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .modifier(ReviewPrompt())
            .onHinge { angle in
                let folded = angle.map { $0 > 40 && $0 < 150 } ?? false
                if folded != game.halfFolded { game.halfFolded = folded }
                game.hingeAngle = angle
            }
            .animation(.easeInOut(duration: 0.3), value: game.halfFolded)
            .animation(.easeOut(duration: 0.2), value: game.tuningStep)
            .animation(.easeOut(duration: 0.2), value: game.showPass)
            .animation(.easeOut(duration: 0.2), value: game.showAdvent)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: game.guide)
            .animation(.spring(response: 0.35, dampingFraction: 0.82), value: game.prize)
            .animation(.easeOut(duration: 0.2), value: game.showCollection)
            .animation(.easeOut(duration: 0.2), value: game.showSettings)
            .animation(.easeOut(duration: 0.25), value: game.introSeen)
        }
        .ignoresSafeArea()
        .background(Color(hex: Tint.cream))
    }
}

// MARK: - La vue 3D

struct MachineView: UIViewRepresentable {
    let game: Game
    /// La hauteur, en points, de la face avant de la machine en bas de l'écran.
    let panel: CGFloat
    /// iPhone Duo à moitié plié : le bas de la vue est couché sur la table.
    let deck: Bool

    func makeUIView(context: Context) -> StageView {
        let view = StageView(game: game)
        view.panel = panel
        view.deck = deck
        return view
    }

    func updateUIView(_ view: StageView, context: Context) {
        view.panel = panel
        view.deck = deck
    }
}

final class StageView: SCNView {
    private let game: Game
    var panel: CGFloat = 0 {
        didSet { if oldValue != panel { refresh() } }
    }
    var deck = false {
        didSet { if oldValue != deck { refresh() } }
    }

    init(game: Game) {
        self.game = game
        super.init(frame: .zero, options: nil)
        scene = game.machine.scene
        pointOfView = game.machine.cameraNode
        delegate = game.machine
        isPlaying = true
        rendersContinuously = true
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 60
        backgroundColor = UIColor(hex: 0xF7D9E6)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) n'est pas utilisé") }

    override func layoutSubviews() {
        super.layoutSubviews()
        refresh()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        refresh()
        #if DEBUG
        // Pour les captures : `-wide YES` couche l'écran, le simulateur ne sachant pas tourner tout seul.
        if UserDefaults.standard.bool(forKey: "wide"), let scene = window?.windowScene {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
        }
        #endif
    }

    /// La taille de la vue et le sens de l'écran fixent la « fenêtre » par laquelle on regarde la machine.
    private func refresh() {
        let pad = traitCollection.userInterfaceIdiom == .pad
        game.machine.resize(bounds.size, panel: panel, pointsPerMeter: pad ? 5200 : 6100, restDistance: pad ? 0.5 : 0.38, deck: deck)
        game.deckPose = deck
        if let orientation = window?.windowScene?.interfaceOrientation, orientation != .unknown {
            game.tracker.orientation = orientation
            if bounds.width > 20 {
                // Aucun autre iPhone n'a un écran de plus de 600 points dans son petit côté : c'est l'intérieur du Duo.
                let inner = traitCollection.userInterfaceIdiom == .phone && min(bounds.width, bounds.height) > 600
                game.setScreen("\(Int(bounds.width))x\(Int(bounds.height))/\(orientation.rawValue)", inner: inner)
            }
        }
    }
}

// MARK: - Les portraits

/// Une photo de chaque doudou, prise une fois pour toutes dans un petit studio 3D.
enum Portraits {
    private static var cache: [Species: UIImage] = [:]

    static func image(_ species: Species) -> UIImage {
        if let image = cache[species] { return image }
        let scene = SCNScene()
        scene.background.contents = UIColor(hex: 0xFFF1E0)
        let model = PlushModel.make(species)
        model.eulerAngles.y = -0.3
        scene.rootNode.addChildNode(model)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.color = UIColor(hex: 0xFFF4F0)
        ambient.light?.intensity = 600
        scene.rootNode.addChildNode(ambient)
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 650
        key.simdPosition = SIMD3<Float>(2, 4, 4)
        key.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(key)

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 26
        camera.simdPosition = SIMD3<Float>(0, 0.36, 7.4)
        scene.rootNode.addChildNode(camera)

        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        let image = renderer.snapshot(atTime: 0, with: CGSize(width: 360, height: 360), antialiasingMode: .multisampling4X)
        cache[species] = image
        return image
    }
}

struct Portrait: View {
    let species: Species
    var size: CGFloat

    var body: some View {
        Image(uiImage: Portraits.image(species))
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color(hex: species.rarity.tint), lineWidth: max(3, size * 0.045)))
    }
}

// MARK: - Les pièces, les boutons du haut

struct CoinIcon: View {
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            Circle().fill(Color(hex: 0xE89B1C))
            Circle().fill(Color(hex: Tint.gold)).padding(size * 0.1)
            Image(systemName: "star.fill")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(Color(hex: 0xFFF3C4))
        }
        .frame(width: size, height: size)
    }
}

struct CoinPill: View {
    @Environment(Game.self) private var game

    var body: some View {
        HStack(spacing: 8) {
            CoinIcon(size: 24)
            Text("\(game.coins)")
                .font(.toon(21))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .frame(height: 40)
        .background(Capsule().fill(Color(hex: Tint.plum)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 2))
        .overlay(alignment: .bottom) {
            if let delta = game.delta {
                Text(delta > 0 ? "+\(delta)" : "\(delta)")
                    .font(.toon(18))
                    .foregroundStyle(Color(hex: delta > 0 ? 0x2FA36B : Tint.rose))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.white))
                    .offset(y: 24)
                    .transition(.scale.combined(with: .opacity))
                    .id(game.deltaTick)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: game.deltaTick)
        .animation(.easeOut(duration: 0.25), value: game.coins)
    }
}

struct RoundButton: View {
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color(hex: Tint.plum))
                .frame(width: 42, height: 42)
                .background(Circle().fill(.white))
                .overlay(Circle().strokeBorder(Color(hex: Tint.coral), lineWidth: 2.5))
        }
        .buttonStyle(.plain)
    }
}

/// Indique comment le relief est calculé : avec le visage, ou en penchant l'appareil.
struct TrackingBadge: View {
    @Environment(Game.self) private var game

    var body: some View {
        if game.depth > 0, game.tracking != .none {
            HStack(spacing: 5) {
                Image(systemName: game.tracking == .tilt ? "gyroscope" : (game.faceSeen ? "eye.fill" : "eye.slash.fill"))
                    .font(.system(size: 13, weight: .bold))
                Text("3D").font(.toon(14))
            }
            .foregroundStyle(Color(hex: Tint.plum))
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Capsule().fill(Color(hex: game.tracking == .tilt || game.faceSeen ? Tint.mint : Tint.butter)))
        }
    }
}

struct TopButtons: View {
    @Environment(Game.self) private var game

    var body: some View {
        HStack(spacing: 10) {
            RoundButton(symbol: "teddybear.fill") {
                game.say(.pop)
                Haptics.tap()
                game.showCollection = true
            }
            RoundButton(symbol: "gearshape.fill") {
                game.say(.pop)
                Haptics.tap()
                game.showSettings = true
            }
        }
    }
}

// MARK: - Les commandes

struct Joystick: View {
    @Environment(Game.self) private var game
    let diameter: CGFloat
    /// Sur la plaque sombre, un anneau clair détache le manche.
    var ringed = false
    let onMove: (CGSize) -> Void
    @State private var knob = CGSize.zero
    @State private var held = false
    /// La direction du manche, parmi huit, et s'il est en bout de course : pour les crans qu'on sent sous le doigt.
    @State private var sector: Int?
    @State private var atEdge = false

    var body: some View {
        let reach = diameter * 0.27
        // Le manche a du volume : une boule au bout d'une tige qui dépasse du pupitre. Comme tout ce qui est devant la
        // vitre, elle se décale à l'opposé du regard ; on relit donc à chaque image d'où le joueur regarde.
        TimelineView(.animation) { _ in
            let lean = game.machine.lean
            let height = diameter * 0.36
            let top = CGSize(width: knob.width - CGFloat(lean.x) * height, height: knob.height + CGFloat(lean.y) * height)
            let foot = CGSize(width: knob.width * 0.16, height: knob.height * 0.16)
            let middle = diameter / 2
            ZStack {
                Circle().fill(Color(hex: ringed ? 0x2F1830 : 0x4B2A4A))
                if ringed {
                    Circle().strokeBorder(Color(hex: Tint.mint), lineWidth: max(2.5, diameter * 0.028))
                }
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: 0x7A4A6C), Color(hex: 0x3F2140)], center: .center, startRadius: 0, endRadius: diameter / 2))
                    .padding(diameter * 0.06)
                ForEach(0..<4, id: \.self) { i in
                    Image(systemName: "arrowtriangle.up.fill")
                        .font(.system(size: diameter * 0.075))
                        .foregroundStyle(.white.opacity(0.4))
                        .offset(y: -diameter * 0.37)
                        .rotationEffect(.degrees(Double(i) * 90))
                }
                // Le soufflet, au pied de la tige
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: 0x1E0C22), Color(hex: 0x3A1E3C)], center: .center, startRadius: 0, endRadius: diameter * 0.13))
                    .frame(width: diameter * 0.26, height: diameter * 0.26)
                    .offset(foot)
                // L'ombre de la boule, posée sur la plaque
                Ellipse()
                    .fill(.black.opacity(0.3))
                    .frame(width: diameter * 0.44, height: diameter * 0.34)
                    .blur(radius: diameter * 0.04)
                    .offset(x: knob.width * 0.7 + diameter * 0.02, y: knob.height * 0.7 + diameter * 0.08)
                // La tige chromée
                Path { path in
                    path.move(to: CGPoint(x: middle + foot.width, y: middle + foot.height))
                    path.addLine(to: CGPoint(x: middle + top.width, y: middle + top.height))
                }
                .stroke(LinearGradient(colors: [Color(hex: 0xF4F0F6), Color(hex: 0x9C8FA6)], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: diameter * 0.085, lineCap: .round))
                // La boule
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: 0xFFB3C0), Color(hex: Tint.rose), Color(hex: 0xA8324E)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: diameter * 0.32))
                    .frame(width: diameter * 0.46, height: diameter * 0.46)
                    .overlay(alignment: .topLeading) {
                        Circle().fill(.white.opacity(0.75))
                            .frame(width: diameter * 0.1, height: diameter * 0.1)
                            .offset(x: diameter * 0.09, y: diameter * 0.07)
                    }
                    .offset(top)
            }
            .frame(width: diameter, height: diameter)
        }
        .frame(width: diameter, height: diameter)
        // Sans pièce dans la fente, le manche est verrouillé : il s'estompe et ne bouge pas.
        .opacity(game.credit || game.busy ? 1 : 0.55)
        .animation(.easeOut(duration: 0.2), value: game.credit)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    guard game.credit else {
                        // On le touche quand même : la pièce s'agite pour rappeler de payer.
                        if !held {
                            held = true
                            game.refuse()
                        }
                        return
                    }
                    if !held {
                        held = true
                        Haptics.tap()
                    }
                    var v = drag.translation
                    let length = hypot(v.width, v.height)
                    if length > reach {
                        v.width *= reach / length
                        v.height *= reach / length
                    }
                    // Une butée quand le manche arrive au bout, un cran quand il change de direction.
                    let edge = length >= reach
                    if edge, !atEdge { Haptics.stop() }
                    atEdge = edge
                    let now: Int? = length > reach * 0.35 ? Int((atan2(v.height, v.width) / (.pi / 4)).rounded()) & 7 : nil
                    if let now, let sector, now != sector { Haptics.detent() }
                    sector = now
                    knob = v
                    onMove(CGSize(width: v.width / reach, height: -v.height / reach))
                }
                .onEnded { _ in
                    if held, knob != .zero { Haptics.spring() }
                    held = false
                    sector = nil
                    atEdge = false
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { knob = .zero }
                    onMove(.zero)
                }
        )
    }
}

/// Un gros bouton rond d'arcade qui s'enfonce.
struct ArcadeButton: ButtonStyle {
    var color: Color
    var shade: Color

    func makeBody(configuration: Configuration) -> some View {
        ArcadeBody(configuration: configuration, color: color, shade: shade)
    }
}

/// Le bouton a du volume, lui aussi : son dessus se décale à l'opposé du regard, et l'on voit son flanc.
private struct ArcadeBody: View {
    @Environment(Game.self) private var game
    let configuration: ButtonStyleConfiguration
    let color: Color
    let shade: Color

    var body: some View {
        let down = configuration.isPressed
        TimelineView(.animation) { _ in
            let lean = game.machine.lean
            let rise: CGFloat = down ? 5 : 22
            let shift = CGSize(width: -CGFloat(lean.x) * rise, height: CGFloat(lean.y) * rise)
            configuration.label
                .background(
                    ZStack {
                        Circle().fill(color)
                        Circle().fill(LinearGradient(colors: [.white.opacity(0.4), .clear], startPoint: .top, endPoint: .center)).padding(7)
                    }
                )
                .offset(shift)
                .background(
                    ZStack {
                        Circle().fill(.black.opacity(0.22)).offset(x: 2, y: 5).blur(radius: 3)
                        ForEach(0..<6, id: \.self) { i in
                            Circle().fill(shade).offset(x: shift.width * CGFloat(i) / 6, y: shift.height * CGFloat(i) / 6)
                        }
                    }
                )
        }
        .animation(.spring(response: 0.18, dampingFraction: 0.6), value: down)
    }
}

/// Le bouton qui fait descendre la pince, avec son prix. Sans pièces, il laisse la place à un cadeau.
struct DropControl: View {
    @Environment(Game.self) private var game
    let diameter: CGFloat
    /// Le prix sous le bouton. Sur la plaque, c'est une étiquette à part qui le donne.
    var labelled = true

    var body: some View {
        VStack(spacing: 12) {
            if game.broke {
                // La bourse est vide : le cadeau du jour s'il est encore à prendre, sinon l'étoile du Pass.
                Button(action: { game.takeGift() }) {
                    Image(systemName: game.giftReady ? "gift.fill" : "star.fill")
                        .font(.system(size: diameter * 0.4, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: diameter, height: diameter)
                }
                .buttonStyle(ArcadeButton(color: Color(hex: game.giftReady ? 0x4FBF8B : 0xFFB02E), shade: Color(hex: game.giftReady ? 0x2F8F63 : 0xC97F12)))
                if labelled, game.giftReady {
                    Text("+\(game.shop.owned ? Game.refill : Game.gift)").font(.toon(16)).foregroundStyle(Color(hex: 0x2F8F63))
                }
            } else {
                Button(action: { game.drop() }) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: diameter * 0.42, weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: diameter, height: diameter)
                }
                .buttonStyle(ArcadeButton(color: Color(hex: game.canDrop ? 0xF2496B : 0xC9B8C2), shade: Color(hex: game.canDrop ? 0xB52C4C : 0xA4939D)))
                .disabled(game.busy || game.prize != nil)
                if labelled {
                    HStack(spacing: 4) {
                        CoinIcon(size: 16)
                        Text("\(Game.cost)").font(.toon(16)).foregroundStyle(Color(hex: Tint.plum))
                    }
                }
            }
        }
        .accessibilityLabel(game.broke ? (game.giftReady ? T("Cadeau du jour", "Daily gift") : T("Pass Peekaclaw", "Peekaclaw Pass")) : T("Descendre la pince", "Drop the claw"))
    }
}

/// Le monnayeur : une pièce qu'on glisse soi-même dans la fente pour payer la partie.
/// On peut aussi toucher la pièce, elle y va toute seule.
struct CoinSlot: View {
    @Environment(Game.self) private var game
    /// Vrai : la fente au-dessus, la pièce dessous. Faux : la pièce à gauche, la fente à droite.
    var vertical = false
    @State private var drag = CGSize.zero
    @State private var lifted = false
    @State private var near = false
    @State private var swallowed = false
    @State private var wiggle: CGFloat = 0
    @State private var pulse = false

    private let coin: CGFloat = 36
    private let gap: CGFloat = 9
    private let slotW: CGFloat = 36
    private let slotH: CGFloat = 46
    /// Tenue, la pièce se place un peu au-dessus du doigt : sinon il la cache.
    private let lift: CGFloat = 46

    /// Le chemin de la pièce jusqu'à la fente.
    private var toSlot: CGSize {
        vertical ? CGSize(width: 0, height: -(coin / 2 + gap + slotH / 2)) : CGSize(width: coin / 2 + gap + slotW / 2, height: 0)
    }

    /// Où est la pièce par rapport à sa place : là où est le doigt, remontée d'un cran quand on la tient.
    private var held: CGSize {
        CGSize(width: drag.width, height: drag.height - (lifted ? lift : 0))
    }

    var body: some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: gap)) : AnyLayout(HStackLayout(spacing: gap))
        layout {
            if vertical { slot }
            ZStack {
                Circle()
                    .strokeBorder(Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
                if game.canInsert || swallowed {
                    CoinIcon(size: coin)
                        .shadow(color: .black.opacity(lifted ? 0.45 : 0.35), radius: lifted ? 9 : 3, x: 0, y: lifted ? 12 : 3)
                        .scaleEffect(swallowed ? 0.3 : (lifted ? 1.5 : (pulse ? 1.08 : 1)))
                        .opacity(swallowed ? 0 : 1)
                        .offset(x: held.width + wiggle, y: held.height)
                        .gesture(
                            // Dès qu'on pose le doigt, la pièce se soulève et le suit.
                            DragGesture(minimumDistance: 0)
                                .onChanged { touch in
                                    if !lifted {
                                        withAnimation(.spring(response: 0.22, dampingFraction: 0.6)) { lifted = true }
                                        Haptics.tap()
                                    }
                                    drag = touch.translation
                                    let close = hypot(held.width - toSlot.width, held.height - toSlot.height) < 34
                                    if close != near {
                                        near = close
                                        if close { Haptics.detent() }
                                    }
                                }
                                .onEnded { _ in
                                    if near {
                                        swallow()
                                    } else {
                                        withAnimation(.spring(response: 0.32, dampingFraction: 0.6)) {
                                            drag = .zero
                                            lifted = false
                                        }
                                    }
                                    near = false
                                }
                        )
                        .accessibilityLabel(T("Mettre une pièce", "Insert a coin"))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { swallow() }
                }
            }
            .frame(width: coin, height: coin)
            .zIndex(2)
            if !vertical { slot }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
        .onChange(of: game.nudge) { _, _ in
            // On a touché une commande sans payer : la pièce s'agite.
            withAnimation(.linear(duration: 0.07).repeatCount(5, autoreverses: true)) { wiggle = 7 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { wiggle = 0 }
        }
    }

    /// La fente : une plaque dorée, une ouverture sombre qui s'allume quand la partie est payée, et le prix.
    private var slot: some View {
        VStack(spacing: 3) {
            Capsule()
                .fill(Color(hex: game.credit ? 0x7CE0B0 : (near ? 0xFFF3B0 : 0x2F1830)))
                .frame(width: near ? 9 : 7, height: near ? 26 : 22)
                .shadow(color: Color(hex: game.credit ? 0x7CE0B0 : 0xFFE27A).opacity(game.credit || near ? 0.95 : 0), radius: near ? 8 : 5)
            if game.credit {
                // Les essais qu'il reste : trois voyants, qui s'éteignent un à un.
                HStack(spacing: 3) {
                    ForEach(0..<Game.triesPerCoin, id: \.self) { i in
                        Circle()
                            .fill(Color(hex: i < game.tries ? 0x2FA36B : 0xC9A45A))
                            .frame(width: 7, height: 7)
                    }
                }
                .frame(height: 13)
                .accessibilityLabel(TF("%@ essais restants", "%@ tries left", "\(game.tries)"))
            } else {
                Text("\(Game.cost)")
                    .font(.toon(11, .black))
                    .foregroundStyle(Color(hex: 0x7A4A12))
                    .frame(height: 13)
            }
        }
        .frame(width: slotW, height: slotH)
        .animation(.easeOut(duration: 0.12), value: near)
        .animation(.easeOut(duration: 0.2), value: game.tries)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(LinearGradient(colors: [Color(hex: 0xFFF0B8), Color(hex: 0xF2B84A)], startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color(hex: 0xC98A1E), lineWidth: 2))
    }

    /// La pièce file dans la fente, puis la partie est payée.
    private func swallow() {
        guard game.canInsert, !swallowed else { return }
        withAnimation(.easeIn(duration: 0.16)) {
            lifted = false
            drag = toSlot
            swallowed = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
            game.insertCoin()
            drag = .zero
            swallowed = false
        }
    }
}

/// La plaque de commande, sombre et un peu en relief, comme sur une vraie borne.
struct ConsolePlate<Content: View>: View {
    var radius: CGFloat = 18
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: radius).fill(Color(hex: 0x2F1830)).offset(y: 5)
                    RoundedRectangle(cornerRadius: radius)
                        .fill(LinearGradient(colors: [Color(hex: 0x6A3B5C), Color(hex: 0x4B2A4A)], startPoint: .top, endPoint: .bottom))
                    RoundedRectangle(cornerRadius: radius)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .top, endPoint: .center), lineWidth: 2)
                }
            )
    }
}

/// Un petit bouton de la rangée du bas : une icône et un mot.
struct MenuItem: View {
    let symbol: String
    let title: String
    let stacked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: {
            Haptics.tap()
            action()
        }) {
            Group {
                if stacked {
                    VStack(spacing: 2) {
                        Image(systemName: symbol).font(.system(size: 14, weight: .bold))
                        Text(title).font(.toon(10, .bold))
                    }
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: symbol).font(.system(size: 13, weight: .bold))
                        Text(title).font(.toon(12, .bold))
                    }
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(Color(hex: Tint.cream))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Les commandes, posées sur la face avant de la machine : la plaque (manche, prix, bouton) et, dessous,
/// la rangée des petits boutons. La gauche reste libre : c'est là que se trouve le bac de sortie, sous la trappe.
// MARK: - iPhone Duo à moitié plié : le pupitre posé à plat

/// Le dessus du pupitre, sur la moitié de l'écran posée sur la table. La pliure est le bord avant de la machine.
struct DeckSurface: View {
    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(hex: 0xEBDDF7), Color(hex: 0xF8ECF5), Color(hex: Tint.cream)], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [Color(hex: Tint.plum, opacity: 0.3), Color(hex: Tint.plum, opacity: 0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 20)
            Rectangle().fill(Color(hex: Tint.rose)).frame(height: 4)
        }
    }
}

/// La sortie des lots : un casier creusé dans le pupitre, où attend le dernier doudou gagné. Son fond est plus bas
/// que le pupitre : il se décale vers celui qui regarde, et l'on voit la paroi du fond.
struct PrizeTray: View {
    @Environment(Game.self) private var game
    let side: CGFloat

    var body: some View {
        TimelineView(.animation) { _ in
            let lean = game.machine.lean
            let depth = side * 0.2
            let shift = CGSize(width: CGFloat(lean.x) * depth, height: -CGFloat(lean.y) * depth)
            ZStack {
                RoundedRectangle(cornerRadius: side * 0.16).fill(Color(hex: 0xB85A82))
                RoundedRectangle(cornerRadius: side * 0.12)
                    .fill(Color(hex: 0xF7B4CC))
                    .padding(side * 0.08)
                    .offset(shift)
                if let species = game.lastPrize {
                    Portrait(species: species, size: side * 0.64)
                        .offset(x: shift.width * 0.5, y: shift.height * 0.5)
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: side * 0.16))
            .overlay(RoundedRectangle(cornerRadius: side * 0.16).strokeBorder(Color(hex: Tint.rose), lineWidth: 4))
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

/// Le pupitre de l'iPhone Duo à moitié plié : la sortie des lots, la plaque des commandes, quatre touches de menu.
struct DeckConsole: View {
    @Environment(Game.self) private var game
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let keys: CGFloat = 50
        let tray = min(92, height * 0.2)
        let stick = max(84, min(150, height - keys - tray - 110, (width - 190) * 0.42))
        VStack(spacing: 14) {
            PrizeTray(side: tray)
            ConsolePlate {
                HStack(spacing: 20) {
                    Joystick(diameter: stick, ringed: true) { game.stick($0) }.guideGlow(3)
                    CoinSlot(vertical: true).guideGlow(2).zIndex(5)
                    DropControl(diameter: stick * 0.8, labelled: false).guideGlow(4)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
            }
            HStack(spacing: 8) {
                ConsolePlate(radius: 12) {
                    MenuItem(symbol: "teddybear.fill", title: "\(game.collected)/\(Species.allCases.count)", stacked: true) {
                        game.say(.pop)
                        game.showCollection = true
                    }
                    .frame(height: keys)
                }
                ConsolePlate(radius: 12) {
                    MenuItem(symbol: "scope", title: T("Recentrer", "Recenter"), stacked: true) { game.recenter() }
                        .frame(height: keys)
                }
                ConsolePlate(radius: 12) {
                    MenuItem(symbol: game.soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill", title: T("Son", "Sound"), stacked: true) {
                        game.setSound(!game.soundOn)
                        game.setMusic(game.soundOn)
                    }
                    .frame(height: keys)
                }
                ConsolePlate(radius: 12) {
                    MenuItem(symbol: "gearshape.fill", title: T("Réglages", "Settings"), stacked: true) {
                        game.say(.pop)
                        game.showSettings = true
                    }
                    .frame(height: keys)
                }
            }
            .padding(.horizontal, 14)
        }
        .padding(.top, 18)
        .frame(width: width, height: height)
    }
}

/// Le pupitre de l'écran couché : une seule rangée, serrée à droite pour laisser voir le bac à gauche.
struct WideConsole: View {
    @Environment(Game.self) private var game
    let height: CGFloat
    let trailing: CGFloat

    var body: some View {
        let stick = max(70, min(height - 28, 124))
        HStack(spacing: 10) {
            ConsolePlate {
                HStack(spacing: 14) {
                    Joystick(diameter: stick, ringed: true) { game.stick($0) }.guideGlow(3)
                    CoinSlot(vertical: true).guideGlow(2).zIndex(5)
                    DropControl(diameter: stick * 0.8, labelled: false).guideGlow(4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            ConsolePlate(radius: 14) {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        MenuItem(symbol: "teddybear.fill", title: "\(game.collected)/\(Species.allCases.count)", stacked: true) {
                            game.say(.pop)
                            game.showCollection = true
                        }
                        MenuItem(symbol: "scope", title: T("Recentrer", "Recenter"), stacked: true) { game.recenter() }
                    }
                    HStack(spacing: 0) {
                        MenuItem(symbol: game.soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill", title: T("Son", "Sound"), stacked: true) {
                            game.setSound(!game.soundOn)
                            game.setMusic(game.soundOn)
                        }
                        MenuItem(symbol: "gearshape.fill", title: T("Réglages", "Settings"), stacked: true) {
                            game.say(.pop)
                            game.showSettings = true
                        }
                    }
                }
                .padding(4)
                .frame(width: 150, height: stick + 16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .padding(.trailing, trailing)
        .frame(height: height)
    }
}

struct ControlBar: View {
    @Environment(Game.self) private var game
    let width: CGFloat
    let height: CGFloat
    let wide: Bool

    var body: some View {
        // La place laissée au bac, à gauche.
        let reserve = width * (wide ? 0.36 : 0.31)
        let room = min(width - reserve - 12, 440)
        // Assez de place : le prix se met entre le manche et le bouton. Sinon, sous le bouton.
        let roomy = room >= 330
        let menu: CGFloat = roomy ? 36 : 44
        let stick = min(height - menu - 36, 150, (room - (roomy ? 120 : 56)) * 0.56)
        let button = stick * 0.76
        VStack(spacing: 9) {
            ConsolePlate {
                HStack(spacing: roomy ? 16 : 14) {
                    Joystick(diameter: stick, ringed: true) { game.stick($0) }.guideGlow(3)
                    if roomy {
                        CoinSlot(vertical: true).guideGlow(2).zIndex(5)
                        DropControl(diameter: button, labelled: false).guideGlow(4)
                    } else {
                        VStack(spacing: 10) {
                            DropControl(diameter: min(button, height - menu - 102), labelled: false).guideGlow(4)
                            CoinSlot().guideGlow(2).zIndex(5)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .frame(width: room)
            }
            ConsolePlate(radius: 12) {
                HStack(spacing: 0) {
                    MenuItem(symbol: "teddybear.fill", title: T("Doudous", "Plushies") + " \(game.collected)/\(Species.allCases.count)", stacked: !roomy) {
                        game.say(.pop)
                        game.showCollection = true
                    }
                    MenuItem(symbol: "scope", title: T("Recentrer", "Recenter"), stacked: !roomy) { game.recenter() }
                    MenuItem(symbol: game.soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill", title: T("Son", "Sound"), stacked: !roomy) {
                        game.setSound(!game.soundOn)
                        game.setMusic(game.soundOn)
                    }
                    MenuItem(symbol: "gearshape.fill", title: T("Réglages", "Settings"), stacked: !roomy) {
                        game.say(.pop)
                        game.showSettings = true
                    }
                }
                .padding(.horizontal, 6)
                .frame(width: room, height: menu)
            }
        }
        .frame(width: room)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .padding(.leading, reserve)
        .padding(.trailing, max(6, (width - reserve - room) / 2))
        .frame(height: height)
    }
}

/// Les commandes dans les coins, pour un téléphone tenu couché : la machine reste dégagée.
struct CornerControls: View {
    @Environment(Game.self) private var game
    let height: CGFloat
    let insets: EdgeInsets

    var body: some View {
        let stick = min(120, height * 0.3)
        HStack(alignment: .bottom) {
            Joystick(diameter: stick) { game.stick($0) }.guideGlow(3)
            Spacer()
            VStack(spacing: 12) {
                CoinSlot()
                    .padding(8)
                    .background(Capsule().fill(Color(hex: 0x4B2A4A)))
                    .guideGlow(2)
                DropControl(diameter: stick * 0.8, labelled: false).guideGlow(4)
            }
        }
        .padding(.bottom, max(14, insets.bottom + 6))
        .padding(.leading, max(14, insets.leading - 8))
        .padding(.trailing, max(14, insets.trailing - 8))
    }
}

// MARK: - Les cartes

/// Un voile sombre et une carte au milieu. Toucher le voile ferme la carte.
struct Modal<Content: View>: View {
    let onClose: (() -> Void)?
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Color(hex: 0x2B1830, opacity: 0.55)
                .ignoresSafeArea()
                .onTapGesture { onClose?() }
            content()
                .padding(22)
                .frame(maxWidth: 430)
                .background(RoundedRectangle(cornerRadius: 30).fill(Color(hex: Tint.paper)))
                .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(Color(hex: Tint.coral), lineWidth: 4))
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
                .scaleEffect(UIDevice.current.userInterfaceIdiom == .pad ? 1.35 : 1)
                .transition(.scale(scale: 0.85).combined(with: .opacity))
        }
        .transition(.opacity)
    }
}

struct BigButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.toon(20))
                .foregroundStyle(.white)
                .padding(.horizontal, 30)
                .frame(height: 52)
                .background(Capsule().fill(Color(hex: Tint.rose)))
                .background(Capsule().fill(Color(hex: 0xB52C4C)).offset(y: 4))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Le partage

/// La carte qu'on envoie quand on partage un doudou : son portrait, son nom, sa rareté.
struct ShareCard: View {
    let species: Species

    var body: some View {
        VStack(spacing: 14) {
            Text("PEEKACLAW")
                .font(.toon(22, .black))
                .kerning(3)
                .foregroundStyle(.white)
            Portrait(species: species, size: 230)
                .shadow(color: Color(hex: Tint.plum, opacity: 0.25), radius: 14, x: 0, y: 8)
            Text(species.name)
                .font(.toon(27))
                .foregroundStyle(Color(hex: Tint.plum))
                .multilineTextAlignment(.center)
            Text(species.rarity.label)
                .font(.toon(16))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(Capsule().fill(Color(hex: species.rarity.tint)))
        }
        .padding(.vertical, 30)
        .frame(width: 360, height: 470)
        .background(
            LinearGradient(colors: [Color(hex: 0xA9A4F5), Color(hex: 0xF0B4E4), Color(hex: 0xFFC4DA), Color(hex: 0xFFE3BD)],
                           startPoint: .top, endPoint: .bottom)
        )
    }
}

enum ShareArt {
    private static var cache: [Species: UIImage] = [:]

    @MainActor
    static func image(for species: Species) -> UIImage {
        if let image = cache[species] { return image }
        let renderer = ImageRenderer(content: ShareCard(species: species))
        renderer.scale = 3
        let image = renderer.uiImage ?? Portraits.image(species)
        cache[species] = image
        return image
    }
}

/// Ouvre la feuille de partage d'iOS avec la carte du doudou et un petit mot.
struct ShareButton: View {
    let species: Species
    var compact = false

    var body: some View {
        let picture = Image(uiImage: ShareArt.image(for: species))
        let words = TF("J'ai attrapé %@ dans Peekaclaw !", "I caught %@ in Peekaclaw!", species.name)
        ShareLink(item: picture, message: Text(words), preview: SharePreview(species.name, image: picture)) {
            if compact {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(hex: Tint.plum))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(.white))
                    .overlay(Circle().strokeBorder(Color(hex: Tint.coral), lineWidth: 2))
            } else {
                Label(T("Partager", "Share"), systemImage: "square.and.arrow.up")
                    .font(.toon(18))
                    .foregroundStyle(Color(hex: Tint.rose))
                    .padding(.horizontal, 18)
                    .frame(height: 52)
                    .background(Capsule().fill(.white))
                    .overlay(Capsule().strokeBorder(Color(hex: Tint.rose), lineWidth: 3))
            }
        }
        .accessibilityLabel(TF("Partager %@", "Share %@", species.name))
    }
}

struct PrizeCard: View {
    @Environment(Game.self) private var game
    let prize: Prize
    @State private var bounce = false

    var body: some View {
        VStack(spacing: 12) {
            Text(T("Gagné !", "You got one!"))
                .font(.toon(30))
                .foregroundStyle(Color(hex: Tint.rose))
            Portrait(species: prize.species, size: 170)
                .scaleEffect(bounce ? 1 : 0.6)
                .overlay(alignment: .topTrailing) {
                    if prize.isNew {
                        Text(T("NOUVEAU", "NEW"))
                            .font(.toon(13))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(Capsule().fill(Color(hex: 0x2FA36B)))
                            .rotationEffect(.degrees(12))
                            .offset(x: 14, y: 4)
                    }
                }
            Text(prize.species.name)
                .font(.toon(22))
                .foregroundStyle(Color(hex: Tint.plum))
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Text(prize.species.rarity.label)
                    .font(.toon(14))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(Capsule().fill(Color(hex: prize.species.rarity.tint)))
                if prize.reward > 0 {
                    HStack(spacing: 4) {
                        CoinIcon(size: 20)
                        Text("+\(prize.reward)").font(.toon(18)).foregroundStyle(Color(hex: Tint.plum))
                    }
                }
            }
            HStack(spacing: 14) {
                ShareButton(species: prize.species)
                BigButton(title: T("Super !", "Yay!")) { game.closePrize() }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.5)) { bounce = true }
        }
    }
}

struct CollectionCard: View {
    @Environment(Game.self) private var game

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
        VStack(spacing: 14) {
            HStack {
                Text(T("Mes doudous", "My plushies"))
                    .font(.toon(26))
                    .foregroundStyle(Color(hex: Tint.rose))
                Spacer()
                Text("\(game.collected)/\(Species.allCases.count)")
                    .font(.toon(18))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(Color(hex: Tint.plum)))
            }
            ScrollView {
                CollectionHeader(theme: .classic)
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(Species.all(in: .classic)) { species in CollectionCell(species: species) }
                }
                .padding(.horizontal, 2)
                CollectionHeader(theme: .christmas)
                    .padding(.top, 10)
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(Species.all(in: .christmas)) { species in CollectionCell(species: species) }
                }
                .padding(.horizontal, 2)
                .padding(.bottom, 4)
            }
            .frame(maxHeight: 430)
            BigButton(title: T("Fermer", "Close")) { game.showCollection = false }
        }
    }
}

/// Le titre d'une machine dans la collection, avec son compteur. Hors saison, la machine de Noël dit quand elle revient.
private struct CollectionHeader: View {
    @Environment(Game.self) private var game
    let theme: Theme

    var body: some View {
        let all = Species.all(in: theme)
        let caught = all.filter { (game.owned[$0.rawValue] ?? 0) > 0 }.count
        let festive = theme == .christmas
        let tint = Color(hex: festive ? 0xD9404E : Tint.rose)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Image(systemName: festive ? "snowflake" : "sparkles")
                Text(festive ? T("Noël", "Christmas") : T("Classique", "Classic"))
                Rectangle().fill(tint.opacity(0.25)).frame(height: 2)
                Text("\(caught)/\(all.count)")
            }
            .font(.toon(16))
            .foregroundStyle(tint)
            if festive && !Advent.visible() {
                Text(T("De retour le 25 novembre", "Back on November 25"))
                    .font(.toon(13, .bold))
                    .foregroundStyle(Color(hex: Tint.plum, opacity: 0.7))
            }
        }
        .padding(.horizontal, 2)
    }
}

/// Un doudou de la collection : son portrait s'il a été attrapé, un point d'interrogation sinon.
private struct CollectionCell: View {
    @Environment(Game.self) private var game
    let species: Species

    var body: some View {
        let count = game.owned[species.rawValue] ?? 0
        VStack(spacing: 6) {
            if count > 0 {
                Portrait(species: species, size: 84)
                    .overlay(alignment: .topLeading) {
                        ShareButton(species: species, compact: true).offset(x: -6, y: -4)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Text("×\(count)")
                            .font(.toon(13))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .frame(height: 22)
                            .background(Capsule().fill(Color(hex: Tint.plum)))
                            .offset(x: 6, y: 2)
                    }
                Text(species.name)
                    .font(.toon(12, .bold))
                    .foregroundStyle(Color(hex: Tint.plum))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            } else {
                ZStack {
                    Circle().fill(Color(hex: 0xF5E6EC))
                    Circle().strokeBorder(Color(hex: species.rarity.tint), style: StrokeStyle(lineWidth: 3, dash: [6, 6]))
                    Image(systemName: "questionmark")
                        .font(.system(size: 30, weight: .black))
                        .foregroundStyle(Color(hex: 0xD9BFCB))
                }
                .frame(width: 84, height: 84)
                Text(species.rarity.label)
                    .font(.toon(12, .bold))
                    .foregroundStyle(Color(hex: species.rarity.tint))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .top)
    }
}

// MARK: - Le calendrier de l'Avent

/// Le bouton du calendrier, en haut de l'écran pendant les fêtes : un point doré quand une case attend.
struct AdventButton: View {
    @Environment(Game.self) private var game

    var body: some View {
        Button(action: {
            game.say(.pop)
            Haptics.tap()
            game.showAdvent = true
        }) {
            Image(systemName: "gift.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 30)
                .background(Capsule().fill(Color(hex: 0xD9404E)))
                .overlay(alignment: .topTrailing) {
                    if game.adventReady {
                        Circle()
                            .fill(Color(hex: Tint.gold))
                            .frame(width: 11, height: 11)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                            .offset(x: 3, y: -3)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(T("Calendrier de l'Avent", "Advent calendar"))
    }
}

/// Le calendrier : vingt-quatre cases, une par jour de décembre. Les cases manquées restent ouvrables.
struct AdventCard: View {
    @Environment(Game.self) private var game

    private var hint: String {
        if Advent.day() == 0 { return T("La première case s'ouvre le 1er décembre.", "The first door opens on December 1.") }
        if game.adventReady { return T("Une surprise t'attend : touche une case !", "A surprise is waiting: tap a door!") }
        return T("Reviens demain pour la prochaine case.", "Come back tomorrow for the next door.")
    }

    var body: some View {
        VStack(spacing: 12) {
            Text(T("Calendrier de l'Avent", "Advent calendar"))
                .font(.toon(26))
                .foregroundStyle(Color(hex: 0xD9404E))
                .multilineTextAlignment(.center)
            Text(hint)
                .font(.toon(14, .bold))
                .foregroundStyle(Color(hex: Tint.plum, opacity: 0.75))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
                ForEach(1..<25, id: \.self) { day in AdventDoor(day: day) }
            }
            Toggle(T("Machine de Noël", "Christmas machine"),
                   isOn: Binding(get: { game.theme == .christmas }, set: { game.setTheme($0 ? .christmas : .classic) }))
                .font(.toon(16, .bold))
                .foregroundStyle(Color(hex: Tint.plum))
                .tint(Color(hex: 0xD9404E))
                .disabled(game.busy)
            if !game.shop.owned {
                Text(T("Avec le Pass, les pièces du calendrier sont doublées.", "With the Pass, calendar coins are doubled."))
                    .font(.toon(12, .bold))
                    .foregroundStyle(Color(hex: Tint.plum, opacity: 0.55))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            BigButton(title: T("Fermer", "Close")) { game.showAdvent = false }
        }
    }
}

private struct AdventDoor: View {
    @Environment(Game.self) private var game
    let day: Int

    var body: some View {
        let opened = game.adventOpened.contains(day)
        let ready = !opened && day <= Advent.day()
        let gift = Advent.gift(day)
        let special: Bool = { if case .plush = gift { return true } else { return false } }()
        let ground: UInt32 = opened ? 0xFFF3E6 : (ready ? (day % 2 == 0 ? 0x4FBF8B : 0xE8505B) : 0xEADCE2)
        Button(action: { game.openDoor(day) }) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color(hex: ground))
                if opened {
                    switch gift {
                    case .coins(let amount):
                        VStack(spacing: 1) {
                            CoinIcon(size: 18)
                            Text("+\(amount)").font(.toon(11)).foregroundStyle(Color(hex: Tint.plum))
                        }
                    case .plush(let species):
                        Portrait(species: species, size: 40)
                    }
                } else {
                    Text("\(day)")
                        .font(.toon(18))
                        .foregroundStyle(ready ? Color.white : Color(hex: 0xBFA9B4))
                    if special {
                        // Une case à doudou : une petite étoile la signale.
                        Image(systemName: "star.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(hex: Tint.gold))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(5)
                    }
                }
            }
            .frame(height: 50)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(hex: Tint.gold, opacity: ready ? 1 : 0), lineWidth: 2.5))
        }
        .buttonStyle(.plain)
        .disabled(!ready)
    }
}

struct SettingsCard: View {
    @Environment(Game.self) private var game

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(T("Réglages", "Settings"))
                .font(.toon(26))
                .foregroundStyle(Color(hex: Tint.rose))
            Button(action: {
                game.showSettings = false
                game.showPass = true
            }) {
                HStack {
                    Image(systemName: "star.circle.fill").foregroundStyle(Color(hex: 0xFFB02E))
                    Text(T("Pass Peekaclaw", "Peekaclaw Pass"))
                    Spacer()
                    Text(game.shop.owned ? T("Acquis", "Owned") : game.shop.price)
                        .foregroundStyle(Color(hex: game.shop.owned ? 0x2FA36B : Tint.rose))
                }
            }
            .buttonStyle(.plain)
            Toggle(T("Bruitages", "Sound effects"), isOn: Binding(get: { game.soundOn }, set: { game.setSound($0) }))
            Toggle(T("Musique", "Music"), isOn: Binding(get: { game.musicOn }, set: { game.setMusic($0) }))
            Toggle(T("Mode facile", "Easy mode"), isOn: Binding(get: { game.easy }, set: { game.setEasy($0) }))
            if UIDevice.current.userInterfaceIdiom == .phone {
                Toggle(T("Vibrations", "Vibrations"), isOn: Binding(get: { game.hapticsOn }, set: { game.setHaptics($0) }))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(T("Relief", "3D effect"))
                Picker(T("Relief", "3D effect"), selection: Binding(get: { game.depth }, set: { game.setDepth($0) })) {
                    Text(T("À plat", "Off")).tag(0)
                    Text(T("Normal", "Normal")).tag(1)
                    Text(T("Fort", "Strong")).tag(2)
                }
                .pickerStyle(.segmented)
                if game.depth > 0, HeadTracker.hasDepthTracking, game.tracking == .face || game.tracking == .camera {
                    Picker(T("Suivi", "Tracking"), selection: Binding(get: { game.simpleCamera ? 1 : 0 }, set: { game.setSimpleCamera($0 == 1) })) {
                        Text(T("Suivi automatique", "Automatic tracking")).tag(0)
                        Text(T("Caméra simple", "Plain camera")).tag(1)
                    }
                    .pickerStyle(.segmented)
                }
                Text(status)
                    .font(.toon(13, .medium))
                    .foregroundStyle(Color(hex: Tint.plum, opacity: 0.7))
                    .fixedSize(horizontal: false, vertical: true)
                if game.depth > 0, game.tracking == .face || game.tracking == .camera {
                    // Le relief doit suivre la tête : en allant à droite, on découvre le côté droit de la machine.
                    // Si ce n'est pas le cas sur cet écran, deux gestes suffisent à le régler.
                    Button(action: { game.startTuning() }) {
                        Label(T("Régler le relief pour cet écran", "Tune the 3D effect for this screen"), systemImage: "slider.horizontal.3")
                            .font(.toon(15))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .background(Capsule().fill(Color(hex: Tint.plum)))
                    }
                    .buttonStyle(.plain)
                }
            }
            Button(action: { game.replayIntro() }) {
                Label(T("Revoir l'introduction", "Replay the introduction"), systemImage: "sparkles")
                    .font(.toon(15))
                    .foregroundStyle(Color(hex: Tint.plum))
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(Capsule().fill(Color(hex: Tint.butter)))
            }
            .buttonStyle(.plain)
            HStack {
                if game.depth > 0, game.tracking != .none {
                    Button(action: { game.recenter() }) {
                        Label(T("Recentrer la vue", "Recenter the view"), systemImage: "scope")
                            .font(.toon(15))
                            .foregroundStyle(Color(hex: Tint.plum))
                            .padding(.horizontal, 14)
                            .frame(height: 40)
                            .background(Capsule().fill(Color(hex: Tint.mint)))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                BigButton(title: T("Fermer", "Close")) { game.showSettings = false }
            }
        }
        .font(.toon(17, .bold))
        .foregroundStyle(Color(hex: Tint.plum))
        .tint(Color(hex: Tint.rose))
    }

    private var status: String {
        if game.depth == 0 { return T("L'image reste fixe.", "The picture stays still.") }
        switch game.tracking {
        case .face, .camera:
            let privacy = T(" Aucune image n'est enregistrée ni envoyée.", " No image is recorded or sent.")
            if game.faceSeen {
                let side = game.faceRight >= 0 ? "→" : "←", lift = game.faceUp >= 0 ? "↑" : "↓"
                return T("Je vois ta tête.", "I can see your head.")
                    + " \(side) \(abs(game.faceRight)) cm, \(lift) \(abs(game.faceUp)) cm, \(game.faceDistance) cm."
                    + privacy
            }
            return T("Je ne vois pas ton visage : place-toi bien face à la caméra avant, dans la lumière.",
                     "I can't see your face: sit right in front of the front camera, in good light.") + privacy
        case .tilt:
            return T("Sans la caméra, le relief suit l'inclinaison de l'appareil : penche-le pour regarder sur les côtés.",
                     "Without the camera, the effect follows the tilt of the device: lean it to look around.")
        case .none:
            return T("Le relief n'est pas disponible sur cet appareil.", "The 3D effect isn't available on this device.")
        }
    }
}

/// Les légendes du film de présentation : une phrase à la fois, en haut de l'écran.
struct FilmCaptions: View {
    let start: Date

    private let lines: [(from: Double, to: Double, text: String)] = [
        (0.4, 3.5, T("Une machine à pince… en relief", "A claw machine… in 3D")),
        (3.9, 7.8, T("Bouge la tête : tu vois derrière la vitre", "Move your head: see behind the glass")),
        (8.2, 13.0, T("Vise juste et attrape-le !", "Aim true and grab it!")),
    ]

    var body: some View {
        TimelineView(.periodic(from: start, by: 0.1)) { timeline in
            let t = timeline.date.timeIntervalSince(start)
            ZStack {
                ForEach(0..<lines.count, id: \.self) { i in
                    if t >= lines[i].from, t < lines[i].to {
                        Text(lines[i].text)
                            .font(.toon(19))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(Color(hex: Tint.plum, opacity: 0.92)))
                            .padding(.horizontal, 14)
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                }
            }
            .animation(.easeOut(duration: 0.25), value: Int(t * 10))
        }
        .allowsHitTesting(false)
    }
}

/// La pastille du Pass, en haut de l'écran, tant qu'on ne l'a pas.
struct PassPill: View {
    @Environment(Game.self) private var game

    var body: some View {
        Button(action: {
            game.say(.pop)
            Haptics.tap()
            game.showPass = true
        }) {
            HStack(spacing: 5) {
                Image(systemName: "star.fill").font(.system(size: 12, weight: .bold))
                Text("Pass").font(.toon(14))
            }
            .foregroundStyle(Color(hex: 0x6A3B12))
            .padding(.horizontal, 11)
            .frame(height: 30)
            .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFE27A), Color(hex: 0xFFB02E)], startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().strokeBorder(Color(hex: 0xC97F12), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(T("Pass Peekaclaw", "Peekaclaw Pass"))
    }
}

/// La carte du Pass : ce qu'il apporte, son prix, l'achat et la restauration.
struct PassCard: View {
    @Environment(Game.self) private var game

    var body: some View {
        let shop = game.shop
        VStack(spacing: 14) {
            Image(systemName: "star.circle.fill")
                .font(.system(size: 58))
                .foregroundStyle(Color(hex: 0xFFB02E))
            Text(T("Pass Peekaclaw", "Peekaclaw Pass"))
                .font(.toon(28))
                .foregroundStyle(Color(hex: Tint.rose))
            if game.broke, !game.giftReady, !shop.owned {
                Text(T("Les pièces gratuites reviennent demain.", "Free coins come back tomorrow."))
                    .font(.toon(15, .bold))
                    .foregroundStyle(Color(hex: Tint.plum, opacity: 0.75))
                    .multilineTextAlignment(.center)
            }
            VStack(alignment: .leading, spacing: 11) {
                perk("infinity", T("Des pièces à volonté, pour toujours", "Unlimited coins, forever"))
                perk("sparkles", T("La pince dorée", "The golden claw"))
                perk("checkmark.seal.fill", T("Un seul achat, pas d'abonnement", "One purchase, no subscription"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let message = shop.message {
                Text(message)
                    .font(.toon(14, .bold))
                    .foregroundStyle(Color(hex: shop.owned ? 0x2FA36B : Tint.rose))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if shop.owned {
                BigButton(title: T("Fermer", "Close")) { game.showPass = false }
            } else {
                BigButton(title: T("Débloquer", "Unlock") + " · " + shop.price) {
                    Task { await shop.buy() }
                }
                .opacity(shop.working ? 0.5 : 1)
                .disabled(shop.working)
                HStack(spacing: 22) {
                    Button(T("Restaurer mes achats", "Restore purchases")) { Task { await shop.restore() } }
                    Button(T("Plus tard", "Later")) { game.showPass = false }
                }
                .font(.toon(14))
                .foregroundStyle(Color(hex: Tint.plum, opacity: 0.7))
                .disabled(shop.working)
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { shop.message = nil }
    }

    private func perk(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color(hex: 0xFFB02E)))
            Text(text)
                .font(.toon(16, .bold))
                .foregroundStyle(Color(hex: Tint.plum))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Le réglage du relief, en trois poses : en face, à droite, en haut. On en déduit comment la caméra de cet écran
/// voit le joueur, quel que soit l'appareil et le sens dans lequel il est tenu.
struct TuningCard: View {
    @Environment(Game.self) private var game
    let step: Int

    var body: some View {
        VStack(spacing: 14) {
            Text(T("Régler le relief", "Tune the 3D effect"))
                .font(.toon(26))
                .foregroundStyle(Color(hex: Tint.rose))
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .fill(Color(hex: i <= step ? Tint.rose : 0xF5D6DE))
                        .frame(width: i == step ? 34 : 16, height: 8)
                }
            }
            Image(systemName: ["face.smiling", "arrow.right", "arrow.up"][min(step, 2)])
                .font(.system(size: 54, weight: .black))
                .foregroundStyle(Color(hex: Tint.plum))
                .frame(width: 110, height: 110)
                .background(Circle().fill(Color(hex: game.faceSeen ? Tint.mint : Tint.butter)))
            Text(instruction)
                .font(.toon(17, .bold))
                .foregroundStyle(Color(hex: Tint.plum))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let hint = game.tuningHint {
                Text(hint)
                    .font(.toon(14, .bold))
                    .foregroundStyle(Color(hex: Tint.rose))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 18) {
                Button(T("Annuler", "Cancel")) { game.cancelTuning() }
                    .font(.toon(16))
                    .foregroundStyle(Color(hex: Tint.plum, opacity: 0.7))
                BigButton(title: step < 2 ? T("Suivant", "Next") : T("Terminer", "Done")) { game.tuningNext() }
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
    }

    private var instruction: String {
        switch step {
        case 0:
            return T("Installe-toi comme pour jouer, la tête bien en face de l'écran. Puis touche Suivant.",
                     "Sit as you would to play, your head right in front of the screen. Then tap Next.")
        case 1:
            return T("Sans bouger l'appareil, décale ta tête d'une main vers la DROITE. Puis touche Suivant.",
                     "Without moving the device, shift your head a hand's width to the RIGHT. Then tap Next.")
        default:
            return T("Reviens au milieu, puis MONTE la tête d'une main (ou baisse l'appareil). Puis touche Terminer.",
                     "Come back to the middle, then RAISE your head a hand's width (or lower the device). Then tap Done.")
        }
    }
}

// MARK: - La première partie guidée

/// Un doudou explique quoi faire, et attend que le joueur essaie : bouger la tête, mettre la pièce, déplacer la pince,
/// appuyer sur le bouton.
struct GuideBubble: View {
    @Environment(Game.self) private var game
    let step: Int

    private var who: Species {
        switch step {
        case 1: return .bunny
        case 2: return .bear
        case 3: return .axolotl
        case 4: return .fox
        default: return .unicorn
        }
    }

    private var words: String {
        switch step {
        case 1: return T("Coucou ! Bouge la tête à gauche puis à droite : tu vois derrière la vitre !",
                         "Hi! Move your head left, then right: you can see behind the glass!")
        case 2: return T("À toi ! Glisse la pièce dans la fente : elle donne trois essais.",
                         "Your turn! Slide the coin into the slot: it buys three tries.")
        case 3: return T("Déplace la pince avec le manche, pile au-dessus d'un doudou.",
                         "Move the claw with the joystick, right above a plushie.")
        case 4: return T("Et maintenant, appuie sur le gros bouton !", "And now, press the big button!")
        default: return T("Bravo ! À toi de jouer.", "Well done! Now it's your turn.")
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                Portrait(species: who, size: 62)
                    .rotationEffect(.degrees(sin(t * 2.2) * 5))
                    .offset(y: CGFloat(sin(t * 3)) * 4)
            }
            .frame(width: 66, height: 74)
            VStack(alignment: .leading, spacing: 7) {
                Text(words)
                    .font(.toon(16, .bold))
                    .foregroundStyle(Color(hex: Tint.plum))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    ForEach(1..<5, id: \.self) { index in
                        Circle()
                            .fill(Color(hex: index <= step ? Tint.rose : Tint.plum, opacity: index <= step ? 1 : 0.18))
                            .frame(width: 7, height: 7)
                    }
                    Spacer(minLength: 8)
                    if step == 1 {
                        Button(T("Suivant", "Next")) { game.guideReached(2) }
                            .font(.toon(14))
                            .foregroundStyle(Color(hex: Tint.rose))
                    }
                    if step < 5 {
                        Button(T("Passer", "Skip")) { game.endGuide() }
                            .font(.toon(14))
                            .foregroundStyle(Color(hex: Tint.plum, opacity: 0.5))
                            .padding(.leading, 8)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 400)
        .background(RoundedRectangle(cornerRadius: 24).fill(Color(hex: Tint.paper)))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color(hex: Tint.coral), lineWidth: 3))
        .shadow(color: Color(hex: Tint.plum, opacity: 0.25), radius: 10, y: 5)
    }
}

/// Pendant la partie guidée, un halo doré bat autour de la commande à toucher.
struct GuideGlow: ViewModifier {
    @Environment(Game.self) private var game
    let step: Int

    func body(content: Content) -> some View {
        content.overlay {
            if game.guide == step {
                TimelineView(.animation) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                    let beat = 0.5 + 0.5 * sin(t * 5)
                    Capsule()
                        .strokeBorder(Color(hex: Tint.gold), lineWidth: 4)
                        .padding(-8 - CGFloat(beat) * 6)
                        .opacity(0.55 + 0.45 * beat)
                }
                .allowsHitTesting(false)
            }
        }
    }
}

extension View {
    func guideGlow(_ step: Int) -> some View { modifier(GuideGlow(step: step)) }
}

// MARK: - L'accueil

/// L'accueil, à la première ouverture : quatre pages à feuilleter, avec les doudous qui font coucou.
struct Onboarding: View {
    @Environment(Game.self) private var game
    let insets: EdgeInsets
    /// Pour les captures : `-introPage 2` ouvre directement la troisième page.
    @State private var page = min(3, max(0, UserDefaults.standard.integer(forKey: "introPage")))
    private static let count = 4

    var body: some View {
        GeometryReader { geo in
            // Sur un grand écran (iPhone Duo ouvert, iPad), tout est dessiné plus gros, à proportion.
            let big: CGFloat = max(1, min(2.1, min(geo.size.width, geo.size.height) / 440))
            // Écran couché : le dessin passe à côté du texte.
            let low = geo.size.height / big < 520
            let last = page == Onboarding.count - 1
            ZStack {
                LinearGradient(colors: [Color(hex: 0xFFD3E2), Color(hex: 0xFFE8CC), Color(hex: 0xD6F3EA)],
                               startPoint: .top, endPoint: .bottom)
                Bubbles()
                VStack(spacing: low ? 6 : 14) {
                    HStack {
                        Spacer()
                        Button(T("Passer", "Skip")) { finish() }
                            .font(.toon(16))
                            .foregroundStyle(Color(hex: Tint.plum, opacity: 0.6))
                            .opacity(last ? 0 : 1)
                            .disabled(last)
                    }
                    TabView(selection: $page) {
                        ForEach(0..<Onboarding.count, id: \.self) { index in
                            OnboardingPage(index: index, low: low).tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    HStack(spacing: 8) {
                        ForEach(0..<Onboarding.count, id: \.self) { index in
                            Capsule()
                                .fill(Color(hex: index == page ? Tint.rose : Tint.plum, opacity: index == page ? 1 : 0.2))
                                .frame(width: index == page ? 22 : 8, height: 8)
                        }
                    }
                    BigButton(title: last ? T("C'est parti !", "Let's play!") : T("Suivant", "Next")) {
                        if last {
                            finish()
                        } else {
                            game.say(.pop)
                            page += 1
                        }
                    }
                    .padding(.top, low ? 2 : 6)
                }
                .frame(maxWidth: 560, maxHeight: 700)
                .padding(.leading, max(22, insets.leading + 8))
                .padding(.trailing, max(22, insets.trailing + 8))
                .padding(.top, max(low ? 10 : 22, insets.top + 6))
                .padding(.bottom, max(low ? 10 : 26, insets.bottom + 8))
                .frame(width: geo.size.width / big, height: geo.size.height / big)
                .scaleEffect(big)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.82), value: page)
        .onChange(of: page) { _, _ in Haptics.tap() }
    }

    private func finish() {
        game.say(.pop)
        Haptics.tap()
        game.begin()
    }
}

/// Une page de l'accueil : un dessin animé, un titre, une phrase.
private struct OnboardingPage: View {
    let index: Int
    let low: Bool

    private var title: String {
        switch index {
        case 0: return T("Coucou !", "Hello there!")
        case 1: return T("Bouge la tête", "Move your head")
        case 2: return T("Une pièce, trois essais", "One coin, three tries")
        default: return T("Ta caméra reste privée", "Your camera stays private")
        }
    }

    private var words: String {
        switch index {
        case 0: return T("Des doudous tout doux t'attendent derrière la vitre. Sauras-tu les attraper ?",
                         "Soft little plushies are waiting behind the glass. Can you catch them?")
        case 1: return T("La machine est en relief : bouge la tête pour regarder sur les côtés et par-dessus.",
                         "The machine is in 3D: move your head to look around the sides and over the top.")
        case 2: return T("Glisse une pièce dans la fente : elle donne trois essais. Place la pince pile au-dessus d'un doudou, puis fais-la descendre.",
                         "Slide a coin into the slot: it buys three tries. Put the claw right above a plushie, then drop it.")
        default: return T("La caméra avant sert seulement à repérer ta tête. Aucune image n'est enregistrée ni envoyée.",
                          "The front camera is only used to locate your head. No image is recorded or sent.")
        }
    }

    var body: some View {
        let art = OnboardingArt(index: index)
            .scaleEffect(low ? 0.72 : 1)
            .frame(width: low ? 166 : 230, height: low ? 144 : 200)
        let text = VStack(spacing: 8) {
            Text(title)
                .font(.toon(low ? 24 : 30))
                .foregroundStyle(Color(hex: Tint.rose))
                .multilineTextAlignment(.center)
            Text(words)
                .font(.toon(low ? 15 : 17, .semibold))
                .foregroundStyle(Color(hex: Tint.plum))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        Group {
            if low {
                HStack(spacing: 20) { art; text }
            } else {
                VStack(spacing: 22) { art; text }
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Les dessins de l'accueil, qui bougent tout seuls.
private struct OnboardingArt: View {
    let index: Int

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            ZStack {
                switch index {
                case 0: hello(t)
                case 1: peek(t)
                case 2: coin(t)
                default: secret(t)
                }
            }
            .frame(width: 230, height: 200)
        }
    }

    /// Trois doudous qui sautillent.
    @ViewBuilder private func hello(_ t: Double) -> some View {
        let left: CGFloat = 34 + CGFloat(sin(t * 2.1)) * 6
        let right: CGFloat = 34 + CGFloat(sin(t * 2.1 + 2)) * 6
        let middle: CGFloat = -14 + CGFloat(sin(t * 2.4 + 1)) * 8
        Circle().fill(Color.white.opacity(0.55)).frame(width: 190, height: 190)
        Portrait(species: .bear, size: 84)
            .rotationEffect(.degrees(-8 + sin(t * 1.7) * 3))
            .offset(x: -70, y: left)
        Portrait(species: .axolotl, size: 84)
            .rotationEffect(.degrees(8 + sin(t * 1.7 + 1) * 3))
            .offset(x: 70, y: right)
        Portrait(species: .bunny, size: 128)
            .offset(y: middle)
        sparkle(t, 0, x: -88, y: -66)
        sparkle(t, 1, x: 92, y: -50)
        sparkle(t, 2, x: 14, y: -96)
    }

    private func sparkle(_ t: Double, _ k: Double, x: CGFloat, y: CGFloat) -> some View {
        let glow = abs(sin(t * 2 + k * 2.1))
        return Image(systemName: "sparkle")
            .font(.system(size: 22, weight: .bold))
            .foregroundStyle(Color(hex: Tint.gold))
            .scaleEffect(CGFloat(0.6 + 0.4 * glow))
            .opacity(0.5 + 0.5 * glow)
            .offset(x: x, y: y)
    }

    /// La vitrine : la tête va d'un côté, les doudous glissent de l'autre, ceux de devant plus que ceux du fond.
    @ViewBuilder private func peek(_ t: Double) -> some View {
        let lean = CGFloat(sin(t * 1.5))
        ZStack {
            LinearGradient(colors: [Color(hex: 0xCFEFFF), Color(hex: 0xFFE3F0)], startPoint: .top, endPoint: .bottom)
            Portrait(species: .whale, size: 62).offset(x: -48 - lean * 8, y: 8)
            Portrait(species: .frog, size: 62).offset(x: 48 - lean * 8, y: 10)
            Portrait(species: .fox, size: 92).offset(x: -lean * 26, y: 28)
        }
        .frame(width: 200, height: 136)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Color(hex: Tint.coral), lineWidth: 5))
        .offset(y: -24)
        Image(systemName: "arrow.left.and.right")
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(Color(hex: Tint.plum, opacity: 0.25))
            .offset(y: 76)
        Image(systemName: "face.smiling")
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(Color(hex: Tint.rose))
            .frame(width: 44, height: 44)
            .background(Circle().fill(Color.white))
            .offset(x: lean * 58, y: 76)
    }

    /// La pièce tombe dans la fente, puis les trois essais s'allument.
    @ViewBuilder private func coin(_ t: Double) -> some View {
        let beat = t.truncatingRemainder(dividingBy: 2.6) / 2.6
        let fall = CGFloat(min(1, beat / 0.4))
        let lit = beat < 0.4 ? 0 : min(3, Int((beat - 0.4) / 0.12) + 1)
        RoundedRectangle(cornerRadius: 24)
            .fill(Color(hex: 0x5A3560))
            .frame(width: 132, height: 150)
            .offset(y: 22)
        Capsule()
            .fill(Color(hex: 0x2B1830))
            .frame(width: 14, height: 58)
            .offset(y: 2)
        CoinIcon(size: 54)
            .scaleEffect(x: 1 - fall * 0.78, y: 1)
            .offset(y: -86 + fall * 88)
            .opacity(fall < 1 ? 1 : 0)
        HStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(Color(hex: i < lit ? 0x7CF29A : 0x3A2040))
                    .frame(width: 16, height: 16)
            }
        }
        .offset(y: 68)
    }

    /// Le fantôme garde le secret : la caméra ne sort pas de l'appareil.
    @ViewBuilder private func secret(_ t: Double) -> some View {
        let bob = CGFloat(sin(t * 2)) * 6
        Circle().fill(Color.white.opacity(0.55)).frame(width: 184, height: 184)
        Portrait(species: .ghost, size: 124)
            .offset(y: bob)
        Image(systemName: "camera.fill")
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 48, height: 48)
            .background(Circle().fill(Color(hex: Tint.coral)))
            .overlay(Circle().strokeBorder(Color.white, lineWidth: 4))
            .offset(x: -62, y: -50 - bob)
        Image(systemName: "lock.fill")
            .font(.system(size: 22, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 54, height: 54)
            .background(Circle().fill(Color(hex: 0x4FBF8B)))
            .overlay(Circle().strokeBorder(Color.white, lineWidth: 4))
            .offset(x: 58, y: 48 + bob)
    }
}

/// Des bulles claires qui montent doucement derrière l'accueil.
private struct Bubbles: View {
    private func noise(_ i: Int, _ k: Int) -> Double {
        let v = sin(Double(i) * 12.9898 + Double(k) * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 36000)
                let w = Double(size.width), h = Double(size.height)
                for i in 0..<16 {
                    let r = 14 + noise(i, 1) * 34
                    let speed = 10 + noise(i, 2) * 16
                    let rise = (t * speed + noise(i, 3) * 900).truncatingRemainder(dividingBy: h + 120)
                    let x = noise(i, 4) * w + sin(t * 0.6 + noise(i, 5) * 6) * 16
                    let rect = CGRect(x: x - r, y: h + 60 - rise - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(0.28)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Les confettis

struct Confetti: View {
    @State private var start = Date()
    private let colors: [UInt32] = [Tint.coral, Tint.butter, Tint.mint, Tint.sky, Tint.lilac, Tint.rose]

    private func noise(_ i: Int, _ k: Int) -> Double {
        let v = sin(Double(i) * 12.9898 + Double(k) * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                for i in 0..<70 {
                    let speed = 140 + noise(i, 1) * 200
                    let fall = t * speed - noise(i, 2) * 500
                    guard fall > -20, fall < size.height + 20 else { continue }
                    let x = noise(i, 3) * size.width + sin(t * 2.2 + noise(i, 4) * 6) * 22
                    var piece = context
                    piece.translateBy(x: x, y: fall)
                    piece.rotate(by: .radians(t * (2 + noise(i, 5) * 4) + noise(i, 6) * 6))
                    piece.fill(Path(roundedRect: CGRect(x: -5, y: -7, width: 10, height: 14), cornerRadius: 3),
                               with: .color(Color(hex: colors[i % colors.count])))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
