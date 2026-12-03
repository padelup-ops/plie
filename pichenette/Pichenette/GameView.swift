import SwiftUI
import UIKit

// MARK: - La partie

struct Outcome {
    /// Le choc mesuré, en g.
    var g: Double
    var tier: Int
    var record: Bool
    /// La courbe du choc autour du coup.
    var trace: [Double]
}

@Observable
final class Game {
    /// `waiting` : la poire est rangée, on attend le bouton. `lowering` : elle descend.
    enum Phase { case menu, waiting, lowering, armed, measuring, rising, result }
    /// Les coups d'une partie, comme sur les vraies machines.
    static let chances = 3

    var phase: Phase = .menu
    /// Le chiffre de l'afficheur pendant que le compteur monte, en g.
    var level: Double = 0
    var tier = 0
    /// Le dernier coup.
    var outcome: Outcome?
    /// Les coups de la partie en cours, dans l'ordre.
    var hits: [Outcome] = []
    /// Un mot au joueur quand la mesure est refusée.
    var hint: String?
    /// Le record, en g.
    var best: Double = 0
    /// Le record du total des trois coups d'une partie, en points.
    var bestTotal = 0
    /// La partie qui vient de finir a battu ce record.
    var totalRecord = false
    var ambiance: Ambiance = .gym
    /// Le nombre de coups donnés : chaque coup fait un éclair blanc sur l'écran.
    var strikes = 0

    @ObservationIgnored let world: World
    @ObservationIgnored private let meter = ImpactMeter()
    @ObservationIgnored private var target: Double?
    @ObservationIgnored private var trace: [Double] = []
    @ObservationIgnored private var drops = 0

    /// Les trois coups sont joués.
    var over: Bool { hits.count >= Game.chances }
    /// Le total des coups de la partie, en points.
    var total: Int { hits.reduce(0) { $0 + Scale.score($1.g) } }
    /// Le meilleur coup de la partie : c'est lui qui compte.
    var top: Outcome? {
        var best: Outcome?
        for hit in hits where Scale.score(hit.g) > Scale.score(best?.g ?? -1) { best = hit }
        return best
    }

    init() {
        let saved = Ambiance.named(Shot.ambiance ?? UserDefaults.standard.string(forKey: "ambiance"))
        world = World(ambiance: saved)
        ambiance = saved
        best = UserDefaults.standard.double(forKey: "best")
        bestTotal = UserDefaults.standard.integer(forKey: "bestTotal")
        world.onLevel = { [weak self] value in self?.climb(to: value) }
        world.onBell = {
            Sound.play(.bell)
            Haptics.bell()
        }
        world.onApex = { [weak self] in self?.finish() }
        world.frame(menu: true)
        world.stow(now: true)
        world.best(best)
    }

    func choose(_ chosen: Ambiance) {
        guard chosen != ambiance else { return }
        ambiance = chosen
        UserDefaults.standard.set(chosen.id, forKey: "ambiance")
        world.show(chosen)
    }

    func play() {
        Sound.warmUp()
        Haptics.warmUp()
        meter.start()
        UIApplication.shared.isIdleTimerDisabled = true
        world.frame(menu: false)
        again()
    }

    /// Une nouvelle partie : trois coups, la poire rangée.
    func again() {
        world.reset()
        world.stow()
        hits = []
        totalRecord = false
        outcome = nil
        level = 0
        tier = 0
        hint = nil
        phase = .waiting
    }

    func menu() {
        Haptics.settle()
        world.reset()
        world.stow()
        meter.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        hits = []
        outcome = nil
        phase = .menu
        world.frame(menu: true)
    }

    /// Le bouton de la borne : la poire se décroche et descend. On ne frappe qu'une fois qu'elle est en bas.
    func lower() {
        guard phase == .waiting || (phase == .result && !over) else { return }
        world.reset()
        world.lower()
        Sound.play(.drop)
        Haptics.drop()
        outcome = nil
        level = 0
        tier = 0
        hint = nil
        phase = .lowering
        drops += 1
        let drop = drops
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [self] in
            if drop == drops, phase == .lowering { phase = .armed }
        }
    }

    /// Des coups déjà joués, pour les captures d'écran.
    func rehearse(_ shocks: [Double]) {
        hits = shocks.map { Outcome(g: $0, tier: Tier.index(at: $0), record: false, trace: meter.trace(touch: 0, peak: $0)) }
    }

    /// Le doigt a touché l'écran à l'instant `touch` (l'horloge des touchers).
    func strike(at touch: TimeInterval) {
        guard phase == .armed else { return }
        phase = .measuring
        hint = nil
        trace = []
        world.thump()
        // Ni son ni vibration tant que la fenêtre de mesure n'est pas refermée : ils secoueraient le capteur.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [self] in
            let reading = meter.read(touch: touch)
            if reading.shaken {
                Sound.play(.fizz)
                Haptics.failure()
                hint = T("Sans secouer ! Tiens le téléphone immobile, puis frappe.", "No shaking! Hold the phone still, then strike.")
                phase = .armed
                return
            }
            fire(g: reading.peak)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in
                trace = meter.trace(touch: touch, peak: reading.peak)
            }
        }
    }

    /// Le coup est mesuré : `g`. `freeze` fige le compteur en route (captures d'écran).
    func fire(g: Double, freeze: Double? = nil) {
        target = g
        level = 0
        tier = 0
        phase = .rising
        strikes += 1
        Haptics.thump(g / 3)
        if g >= 0.5 { Haptics.rise(for: Scale.duration(for: g), strength: g / Scale.top) }
        Sound.play(.thump, volume: Float(min(1, 0.45 + g / 4)))
        Sound.play(g >= 0.5 ? .rise : .fizz)
        world.launch(g: g, freeze: freeze)
    }

    private func climb(to value: Double) {
        guard phase == .rising, let target else { return }
        level = min(value, target)
        let reached = Tier.index(at: level)
        if reached > tier {
            tier = reached
            Sound.play(.tick, volume: 0.7)
            Haptics.tick()
        }
    }

    private func finish() {
        guard phase == .rising, let target else { return }
        level = target
        tier = Tier.index(at: target)
        let record = Scale.score(target) > Scale.score(best) && target >= 0.5
        if record {
            best = target
            UserDefaults.standard.set(best, forKey: "best")
            world.best(best)
        }
        if trace.isEmpty { trace = meter.trace(touch: 0, peak: target) }
        let hit = Outcome(g: target, tier: tier, record: record, trace: trace)
        outcome = hit
        hits.append(hit)
        if over, total > bestTotal {
            totalRecord = bestTotal > 0
            bestTotal = total
            UserDefaults.standard.set(bestTotal, forKey: "bestTotal")
        }
        Sound.stop(.rise)
        if record { Sound.play(.record) } else if Scale.score(target) < Scale.best { Sound.play(.ding) }
        Haptics.settle()
        if record { Haptics.record() } else { Haptics.land(target / Scale.top) }
        phase = .result
    }
}

// MARK: - L'écran

struct RootView: View {
    @Environment(Game.self) private var game
    @Environment(Shop.self) private var shop
    @Environment(Ads.self) private var ads

    var body: some View {
        ZStack {
            WorldView(world: game.world).ignoresSafeArea()
            // Le bas de l'image s'assombrit, et le haut sur le menu : les textes s'y lisent sur tous les décors.
            LinearGradient(stops: [.init(color: .black.opacity(game.phase == .menu ? 0.7 : 0), location: 0), .init(color: .clear, location: 0.13),
                                   .init(color: .clear, location: 0.66), .init(color: .black.opacity(0.8), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            switch game.phase {
            case .menu: MenuLayer().transition(.opacity)
            case .waiting, .lowering: WaitingLayer().transition(.opacity)
            case .armed, .measuring: ArmedLayer().transition(.opacity)
            case .rising: RisingLayer().transition(.opacity)
            case .result: ResultLayer().transition(.opacity)
            }
            if game.phase != .menu { TopBar().transition(.opacity) }
            if game.strikes > 0 { Flash().id(game.strikes) }
        }
        .animation(.easeInOut(duration: 0.25), value: game.phase)
        .defersSystemGestures(on: .all)
        .task {
            // Au lancement : ce que le joueur possède, puis (sans Punching Pro) ses choix de publicité, une fois le menu affiché.
            await shop.start()
            try? await Task.sleep(nanoseconds: 800_000_000)
            await ads.prepare(pro: shop.owned)
        }
        .onAppear {
            switch Shot.route {
            case "waiting":
                game.play()
            case "armed":
                game.play()
                game.lower()
            case "final":
                game.play()
                game.rehearse([Shot.g * 0.62, Shot.g * 1.18])
                game.fire(g: Shot.g)
            case "flight":
                game.play()
                game.fire(g: Shot.g, freeze: Shot.at)
            case "result":
                game.play()
                game.fire(g: Shot.g)
            case "icon":
                // L'icône rendue depuis la scène, déposée dans les documents de l'app pour le workflow des captures.
                if let data = World.iconImage().pngData(),
                   let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    try? data.write(to: folder.appendingPathComponent("icon.png"))
                }
            default:
                break
            }
        }
    }
}

/// L'éclair du coup : l'écran blanchit d'un coup, puis revient.
struct Flash: View {
    @State private var lit = true

    var body: some View {
        Color.white
            .opacity(lit ? 0.7 : 0)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .onAppear { withAnimation(.easeOut(duration: 0.35)) { lit = false } }
    }
}

/// Un bouton qui appelle le doigt : sa lueur bat doucement.
struct Beating: ViewModifier {
    @State private var high = false

    func body(content: Content) -> some View {
        content
            .shadow(color: Ink.ember.opacity(high ? 0.95 : 0.25), radius: high ? 22 : 8)
            .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { high = true } }
    }
}

extension View {
    func beating() -> some View { modifier(Beating()) }
}

/// Une petite ligne en capitales espacées : un titre de rubrique.
struct Caption: View {
    let text: String
    var color: Color = Ink.dim

    var body: some View {
        Text(text.uppercased(with: Lang.locale))
            .font(.system(size: 12, weight: .bold))
            .tracking(2.4)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

// MARK: Le menu

struct MenuLayer: View {
    @Environment(Game.self) private var game
    @Environment(Shop.self) private var shop
    /// La carte Punching Pro ; la capture d'écran « pro » l'ouvre d'emblée.
    @State private var showPro = Shot.route == "pro"

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                // Le nom du jeu est sur le fronton de la borne, juste dessous.
                Caption(text: T("Testeur de force", "Strength tester"), color: Ink.ember)
                Text(T("Trois coups, d'un doigt sur l'écran.\nL'accéléromètre mesure ta force.",
                       "Three hits, one finger on the screen.\nThe accelerometer measures your strength."))
                    .font(.system(size: 15, weight: .medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Ink.dim)
                    .padding(.top, 2)
            }
            .padding(.top, 22)
            Spacer()
            AmbiancePicker()
            if game.best > 0 { BestLine() }
            Button {
                Haptics.tap()
                Sound.play(.tap)
                game.play()
            } label: {
                Text(T("JOUER", "PLAY"))
                    .font(.punch(28))
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
            }
            .buttonStyle(PunchButton())
            .beating()
            // Le jeu est gratuit, avec une publicité de temps en temps entre deux parties : Punching Pro la retire.
            Button {
                Haptics.tap()
                showPro = true
            } label: {
                Label(shop.owned ? T("Punching Pro · activé", "Punching Pro · active") : T("Jouer sans pub · \(shop.price)", "Play without ads · \(shop.price)"),
                      systemImage: shop.owned ? "checkmark.seal.fill" : "bolt.circle.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(shop.owned ? Ink.dim : Ink.gold)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 4)
        .sheet(isPresented: $showPro) { ProView() }
    }
}

/// Le choix de l'ambiance : une pastille par lieu, la scène change aussitôt derrière.
struct AmbiancePicker: View {
    @Environment(Game.self) private var game

    var body: some View {
        VStack(spacing: 10) {
            Caption(text: game.ambiance.name, color: .white)
            HStack(spacing: 12) {
                ForEach(Ambiance.all) { ambiance in
                    let chosen = ambiance == game.ambiance
                    Button {
                        Haptics.tap()
                        Sound.play(.tap)
                        game.choose(ambiance)
                    } label: {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(LinearGradient(colors: [Color(hex: ambiance.swatch.0), Color(hex: ambiance.swatch.1)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 46, height: 46)
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(chosen ? .white : Ink.line, lineWidth: chosen ? 2.5 : 1))
                            .opacity(chosen ? 1 : 0.7)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ambiance.name)
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: game.ambiance)
    }
}

/// Le record, sur une ligne.
struct BestLine: View {
    @Environment(Game.self) private var game
    var compact = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "trophy.fill").foregroundStyle(Ink.gold)
            Text(Force.points(game.best)).monospacedDigit()
            if !compact {
                Text(Tier.all[Tier.index(at: game.best)].name.uppercased(with: Lang.locale))
                    .foregroundStyle(Ink.dim)
            }
        }
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.white)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(Capsule().fill(Ink.panel.opacity(0.85)))
        .overlay(Capsule().strokeBorder(Ink.line, lineWidth: 1))
    }
}

// MARK: La partie en cours

/// En haut de l'écran pendant la partie : le retour au menu, les trois coups, le record.
struct TopBar: View {
    @Environment(Game.self) private var game

    var body: some View {
        VStack {
            ZStack {
                HStack {
                    Button {
                        Haptics.tap()
                        game.menu()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(Ink.panel.opacity(0.85)))
                            .overlay(Circle().strokeBorder(Ink.line, lineWidth: 1))
                    }
                    .accessibilityLabel("Menu")
                    Spacer()
                    if game.best > 0 { BestLine(compact: true).allowsHitTesting(false) }
                }
                Chances().allowsHitTesting(false)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

/// Les trois coups de la partie : le score de ceux qui sont joués, le coup en cours cerclé.
struct Chances: View {
    @Environment(Game.self) private var game

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<Game.chances, id: \.self) { i in
                let hit = i < game.hits.count ? game.hits[i] : nil
                let current = i == game.hits.count
                Text(hit.map { Force.points($0.g) } ?? "\(i + 1)")
                    .font(.system(size: 14, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(hit.map { Color(hex: Tier.all[$0.tier].color) } ?? (current ? .white : Ink.dim))
                    .frame(width: 44, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Ink.panel.opacity(0.85)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(current ? Ink.ember : Ink.line, lineWidth: current ? 2 : 1))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Coup \(min(game.hits.count + 1, Game.chances)) sur \(Game.chances)",
                              "Hit \(min(game.hits.count + 1, Game.chances)) of \(Game.chances)"))
    }
}

/// Le bouton de la borne : un gros bouton rouge bombé, cerclé de chrome. Il fait descendre la poire.
struct DropButton: View {
    @Environment(Game.self) private var game
    @Environment(\.isEnabled) private var enabled
    var size: CGFloat = 104
    @State private var ring = false

    var body: some View {
        Button {
            game.lower()
        } label: {
            Image(systemName: "arrow.down")
                .font(.system(size: size * 0.36, weight: .black))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
        }
        .buttonStyle(Dome(size: size))
        // Un anneau s'échappe du bouton, encore et encore : c'est là qu'il faut appuyer.
        .background(
            Circle()
                .stroke(Ink.ember, lineWidth: 3)
                .scaleEffect(ring ? 1.5 : 0.95)
                .opacity(enabled ? (ring ? 0 : 0.9) : 0)
        )
        .onAppear { withAnimation(.easeOut(duration: 1.1).repeatForever(autoreverses: false)) { ring = true } }
        .accessibilityLabel(T("Faire descendre le ballon", "Bring the bag down"))
    }
}

struct Dome: ButtonStyle {
    let size: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(hex: 0xF1F3F7), Color(hex: 0x5E636E)], startPoint: .top, endPoint: .bottom))
            Circle().fill(Color(hex: 0x121317)).padding(size * 0.07)
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xFF7A55), Color(hex: 0xE5261B), Color(hex: 0x8A0E0A)],
                                     center: UnitPoint(x: 0.42, y: 0.3), startRadius: 1, endRadius: size * 0.55))
                .padding(size * (down ? 0.125 : 0.105))
            Ellipse()
                .fill(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.44, height: size * 0.2)
                .offset(y: -size * 0.24)
            configuration.label
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .shadow(color: Ink.ember.opacity(down ? 0.3 : 0.75), radius: down ? 6 : 16)
        .scaleEffect(down ? 0.96 : 1)
        .animation(.easeOut(duration: 0.1), value: down)
    }
}

/// La poire est rangée : on attend que le joueur appuie sur le bouton.
struct WaitingLayer: View {
    @Environment(Game.self) private var game

    var body: some View {
        let falling = game.phase == .lowering
        VStack(spacing: 10) {
            Spacer()
            DropButton()
                .disabled(falling)
                .opacity(falling ? 0.5 : 1)
            Text(falling ? T("Le ballon descend…", "Here comes the bag…")
                         : T("Appuie sur le bouton pour faire descendre le ballon.", "Press the button to bring the bag down."))
                .font(.system(size: 15, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
            Text(T("Tu as \(Game.chances) coups. Le meilleur compte.", "You get \(Game.chances) hits. The best one counts."))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Ink.dim)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 22)
        .animation(.easeOut(duration: 0.15), value: falling)
    }
}

// MARK: Prêt à frapper

struct ArmedLayer: View {
    @Environment(Game.self) private var game
    @State private var pulse = false

    var body: some View {
        ZStack {
            // Tout l'écran reçoit le coup.
            TouchCatcher { game.strike(at: $0) }.ignoresSafeArea()

            VStack(spacing: 6) {
                Spacer()
                if let hint = game.hint {
                    Text(hint)
                        .font(.system(size: 14, weight: .bold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Ink.ember))
                        .padding(.bottom, 6)
                }
                Text(T("FRAPPE", "STRIKE"))
                    .font(.punch(64))
                    .onScene()
                    .opacity(pulse ? 1 : 0.55)
                Text(T("Un doigt, un coup sec, n'importe où sur l'écran.", "One finger, one sharp tap, anywhere on the screen."))
                    .font(.system(size: 15, weight: .medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Ink.dim)
                    .padding(.bottom, 10)
                HStack(spacing: 8) {
                    Image(systemName: "hand.raised.fill").foregroundStyle(Ink.ember)
                    Text(T("Tiens bien ton téléphone dans l'autre main.", "Hold your phone firmly in your other hand."))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(Capsule().fill(Ink.panel.opacity(0.85)))
                .overlay(Capsule().strokeBorder(Ink.line, lineWidth: 1))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            .allowsHitTesting(false)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// Reçoit le coup avec l'instant exact du toucher : c'est lui qui situe la fenêtre de mesure.
struct TouchCatcher: UIViewRepresentable {
    let onTouch: (TimeInterval) -> Void

    func makeUIView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onTouch = onTouch
        return view
    }

    func updateUIView(_ view: CatcherView, context: Context) { view.onTouch = onTouch }
}

final class CatcherView: UIView {
    var onTouch: ((TimeInterval) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) n'est pas utilisé") }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first { onTouch?(touch.timestamp) }
    }
}

// MARK: Le compteur

/// Le rang, à sa couleur. Le chiffre, lui, est sur l'afficheur de la borne.
struct RankText: View {
    let tier: Int
    var size: CGFloat = 44

    var body: some View {
        let color = Color(hex: Tier.all[tier].color)
        Text(Tier.all[tier].name.uppercased(with: Lang.locale))
            .font(.punch(size))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(color)
            .shadow(color: color.opacity(0.7), radius: 14)
            .shadow(color: .black.opacity(0.9), radius: 5, y: 2)
    }
}

struct RisingLayer: View {
    @Environment(Game.self) private var game

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            RankText(tier: game.tier, size: 56)
                .id(game.tier)
                .transition(.asymmetric(insertion: .scale(scale: 1.9).combined(with: .opacity), removal: .opacity))
                .padding(.bottom, 90)
        }
        .padding(.horizontal, 20)
        .allowsHitTesting(false)
        .animation(.spring(response: 0.22, dampingFraction: 0.5), value: game.tier)
    }
}

// MARK: Le résultat

struct ResultLayer: View {
    @Environment(Game.self) private var game
    @Environment(Shop.self) private var shop
    @Environment(Ads.self) private var ads

    var body: some View {
        if let outcome = game.outcome {
            let record = game.over ? game.hits.contains(where: \.record) : outcome.record
            VStack(spacing: 10) {
                if record {
                    Text(T("NOUVEAU RECORD", "NEW RECORD"))
                        .font(.system(size: 12, weight: .heavy))
                        .tracking(2)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .background(Capsule().fill(Ink.gold))
                }
                Spacer()
                if game.over {
                    card(game.top ?? outcome, final: true)
                } else {
                    // Il reste des coups : la carte du coup, et le bouton pour faire redescendre la poire.
                    card(outcome, final: false)
                    HStack(spacing: 14) {
                        DropButton(size: 84)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(T("COUP \(game.hits.count + 1) SUR \(Game.chances)", "HIT \(game.hits.count + 1) OF \(Game.chances)"))
                                .font(.punch(24))
                                .foregroundStyle(.white)
                            Text(T("Appuie pour faire descendre le ballon.", "Press to bring the bag down."))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Ink.dim)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 10)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 54)
            .padding(.bottom, 4)
        }
    }

    /// La carte d'un coup ; à la fin de la partie (`final`), celle du meilleur des trois, avec le partage.
    private func card(_ outcome: Outcome, final: Bool) -> some View {
        VStack(spacing: 11) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    if final { Caption(text: T("Meilleur des \(Game.chances) coups", "Best of \(Game.chances) hits"), color: Ink.ember) }
                    RankText(tier: outcome.tier, size: 34)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Force.points(outcome.g) + " / \(Scale.best)")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                        Text(Force.text(outcome.g))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Ink.dim)
                    }
                    .monospacedDigit()
                    Group {
                        if outcome.tier + 1 < Tier.all.count {
                            let next = Tier.all[outcome.tier + 1]
                            Text(T("Prochain rang : \(next.name), à \(Force.points(next.floor))",
                                   "Next rank: \(next.name), at \(Force.points(next.floor))"))
                        } else {
                            Text(T("La cloche a sonné : rang maximum.", "You rang the bell: top rank."))
                        }
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Ink.dim)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 10)
                if outcome.trace.count > 1 {
                    TraceView(samples: outcome.trace).frame(width: 108, height: 48)
                }
            }
            RankBar(g: outcome.g, tier: outcome.tier)
            chase(outcome, final: final)
            if final {
                HStack(spacing: 10) {
                    ShareLink(item: T("J'ai fait \(Force.points(outcome.g)) sur \(Scale.best) sur Punching : rang « \(Tier.all[outcome.tier].name) ». Qui dit mieux ?",
                                      "I scored \(Force.points(outcome.g)) out of \(Scale.best) on Punching: rank “\(Tier.all[outcome.tier].name)”. Beat that!")) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 20, weight: .bold))
                            .frame(width: 56, height: 56)
                    }
                    .buttonStyle(PunchButton(fill: Color.white.opacity(0.1), border: true))
                    Button {
                        Haptics.tap()
                        Sound.play(.tap)
                        // Entre deux parties, et seulement là : une publicité de temps en temps, sauf avec Punching Pro.
                        ads.between(pro: shop.owned) { game.again() }
                    } label: {
                        Text(T("REJOUER", "AGAIN"))
                            .font(.punch(25))
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                    }
                    .buttonStyle(PunchButton())
                    .beating()
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18).fill(Ink.panel.opacity(0.92)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Ink.line, lineWidth: 1))
    }
}

extension ResultLayer {
    /// Ce qui donne envie d'y retourner : l'écart au record après un coup ; à la fin, le total des trois coups.
    @ViewBuilder
    fileprivate func chase(_ outcome: Outcome, final: Bool) -> some View {
        let gap = Scale.score(game.best) - Scale.score(outcome.g)
        if final || gap > 0 {
            HStack(spacing: 8) {
                if final {
                    Image(systemName: "sum").foregroundStyle(Ink.gold)
                    Text(T("Total des \(Game.chances) coups : \(game.total)", "Total of \(Game.chances) hits: \(game.total)"))
                        .foregroundStyle(.white)
                    Spacer(minLength: 6)
                    Text(game.totalRecord ? T("Record du total !", "Best total!") : T("Record : \(game.bestTotal)", "Best: \(game.bestTotal)"))
                        .foregroundStyle(game.totalRecord ? Ink.gold : Ink.dim)
                } else {
                    Image(systemName: "trophy.fill").foregroundStyle(Ink.gold)
                    Text(gap <= 80 ? T("Si près ! Plus que \(gap) points pour battre ton record.", "So close! \(gap) more points to beat your best.")
                                   : T("Ton record est à \(gap) points.", "Your best is \(gap) points away."))
                        .foregroundStyle(gap <= 80 ? Ink.gold : Ink.dim)
                    Spacer(minLength: 0)
                }
            }
            .font(.system(size: 13, weight: .bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }
}

/// Où l'on en est entre son rang et le suivant : une barre qui se remplit aux couleurs des deux rangs.
struct RankBar: View {
    let g: Double
    let tier: Int
    @State private var shown = false

    var body: some View {
        let last = tier + 1 >= Tier.all.count
        let low = Double(Scale.score(Tier.all[tier].floor))
        let high = last ? low : Double(Scale.score(Tier.all[tier + 1].floor))
        let part = high > low ? min(1, max(0, (Double(Scale.score(g)) - low) / (high - low))) : 1
        let here = Color(hex: Tier.all[tier].color)
        let next = Color(hex: Tier.all[last ? tier : tier + 1].color)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(LinearGradient(colors: [here, next], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, geo.size.width * (shown ? part : 0)))
                    .shadow(color: here.opacity(0.8), radius: 5)
            }
        }
        .frame(height: 6)
        .onAppear { withAnimation(.easeOut(duration: 0.7).delay(0.15)) { shown = true } }
        .accessibilityHidden(true)
    }
}

/// La courbe du choc : le pic du coup, puis les rebonds du téléphone dans la main.
struct TraceView: View {
    let samples: [Double]

    var body: some View {
        GeometryReader { geo in
            let top = max(0.2, samples.max() ?? 0.2)
            let step = geo.size.width / CGFloat(max(1, samples.count - 1))
            Path { path in
                for (i, value) in samples.enumerated() {
                    let point = CGPoint(x: CGFloat(i) * step, y: 3 + (geo.size.height - 6) * (1 - CGFloat(value / top)))
                    if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
            .stroke(Ink.ember, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .shadow(color: Ink.ember.opacity(0.8), radius: 4)
        }
    }
}
