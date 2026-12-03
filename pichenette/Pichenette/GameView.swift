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
    enum Phase { case menu, armed, measuring, rising, result }

    var phase: Phase = .menu
    /// Le chiffre de l'afficheur pendant que le compteur monte, en g.
    var level: Double = 0
    var tier = 0
    var outcome: Outcome?
    /// Un mot au joueur quand la mesure est refusée.
    var hint: String?
    /// Le record, en g.
    var best: Double = 0
    var ambiance: Ambiance = .gym
    /// Le nombre de coups donnés : chaque coup fait un éclair blanc sur l'écran.
    var strikes = 0

    @ObservationIgnored let world: World
    @ObservationIgnored private let meter = ImpactMeter()
    @ObservationIgnored private var target: Double?
    @ObservationIgnored private var trace: [Double] = []

    init() {
        let saved = Ambiance.named(Shot.ambiance ?? UserDefaults.standard.string(forKey: "ambiance"))
        world = World(ambiance: saved)
        ambiance = saved
        best = UserDefaults.standard.double(forKey: "best")
        world.onLevel = { [weak self] value in self?.climb(to: value) }
        world.onBell = {
            Sound.play(.bell)
            Haptics.success()
        }
        world.onApex = { [weak self] in self?.finish() }
        world.frame(menu: true)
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
        meter.start()
        UIApplication.shared.isIdleTimerDisabled = true
        hint = nil
        phase = .armed
        world.frame(menu: false)
    }

    func again() {
        world.reset()
        outcome = nil
        level = 0
        tier = 0
        hint = nil
        phase = .armed
    }

    func menu() {
        world.reset()
        meter.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        outcome = nil
        phase = .menu
        world.frame(menu: true)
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
        outcome = Outcome(g: target, tier: tier, record: record, trace: trace)
        Sound.stop(.rise)
        if record { Sound.play(.record) } else if Scale.score(target) < Scale.best { Sound.play(.ding) }
        Haptics.success()
        phase = .result
    }
}

// MARK: - L'écran

struct RootView: View {
    @Environment(Game.self) private var game

    var body: some View {
        ZStack {
            WorldView(world: game.world).ignoresSafeArea()
            // Le bas de l'image s'assombrit, et le haut sur le menu : les textes s'y lisent sur tous les décors.
            LinearGradient(stops: [.init(color: .black.opacity(game.phase == .menu ? 0.75 : 0), location: 0), .init(color: .clear, location: 0.26),
                                   .init(color: .clear, location: 0.66), .init(color: .black.opacity(0.8), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            switch game.phase {
            case .menu: MenuLayer().transition(.opacity)
            case .armed, .measuring: ArmedLayer().transition(.opacity)
            case .rising: RisingLayer().transition(.opacity)
            case .result: ResultLayer().transition(.opacity)
            }
            if game.strikes > 0 { Flash().id(game.strikes) }
        }
        .animation(.easeInOut(duration: 0.25), value: game.phase)
        .defersSystemGestures(on: .all)
        .onAppear {
            switch Shot.route {
            case "armed":
                game.play()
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

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Caption(text: T("Testeur de force", "Strength tester"), color: Ink.ember)
                Text("PICHENETTE")
                    .font(.punch(60))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .onScene()
                Text(T("Frappe l'écran d'un doigt.\nL'accéléromètre mesure ta force.",
                       "Strike the screen with one finger.\nThe accelerometer measures your strength."))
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
            .padding(.bottom, 10)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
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

            VStack {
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
                    Spacer()
                    if game.best > 0 { BestLine(compact: true).allowsHitTesting(false) }
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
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
                .padding(.bottom, 90)
        }
        .padding(.horizontal, 20)
        .allowsHitTesting(false)
    }
}

// MARK: Le résultat

struct ResultLayer: View {
    @Environment(Game.self) private var game

    var body: some View {
        if let outcome = game.outcome {
            VStack(spacing: 0) {
                if outcome.record {
                    Text(T("NOUVEAU RECORD", "NEW RECORD"))
                        .font(.system(size: 12, weight: .heavy))
                        .tracking(2)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .background(Capsule().fill(Ink.gold))
                }
                Spacer()
                card(outcome)
                Button {
                    Haptics.tap()
                    game.menu()
                } label: {
                    Text("MENU")
                        .font(.system(size: 13, weight: .bold))
                        .tracking(2.4)
                        .foregroundStyle(Ink.dim)
                        .frame(height: 40)
                        .padding(.horizontal, 30)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 4)
        }
    }

    private func card(_ outcome: Outcome) -> some View {
        VStack(spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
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
            HStack(spacing: 10) {
                ShareLink(item: T("J'ai fait \(Force.points(outcome.g)) sur \(Scale.best) sur Pichenette : rang « \(Tier.all[outcome.tier].name) ». Qui dit mieux ?",
                                  "I scored \(Force.points(outcome.g)) out of \(Scale.best) on Pichenette: rank “\(Tier.all[outcome.tier].name)”. Beat that!")) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 20, weight: .bold))
                        .frame(width: 56, height: 56)
                }
                .buttonStyle(PunchButton(fill: Color.white.opacity(0.1), border: true))
                Button {
                    Haptics.tap()
                    Sound.play(.tap)
                    game.again()
                } label: {
                    Text(T("REJOUER", "AGAIN"))
                        .font(.punch(25))
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                }
                .buttonStyle(PunchButton())
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18).fill(Ink.panel.opacity(0.92)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Ink.line, lineWidth: 1))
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
