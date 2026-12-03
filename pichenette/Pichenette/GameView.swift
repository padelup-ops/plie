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
    /// Le chiffre affiché pendant que le compteur monte, en g.
    var level: Double = 0
    var tier = 0
    var outcome: Outcome?
    /// Un mot au joueur quand la mesure est refusée.
    var hint: String?
    /// Le record, en g.
    var best: Double = 0
    var ambiance: Ambiance = .fair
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
        let record = target > best && target >= 0.5
        if record {
            best = target
            UserDefaults.standard.set(best, forKey: "best")
        }
        if trace.isEmpty { trace = meter.trace(touch: 0, peak: target) }
        outcome = Outcome(g: target, tier: tier, record: record, trace: trace)
        Sound.stop(.rise)
        if record { Sound.play(.record) } else if target < Scale.top { Sound.play(.ding) }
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

// MARK: Le menu

struct MenuLayer: View {
    @Environment(Game.self) private var game

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 6) {
                Text("PICHENETTE")
                    .font(.toy(46, .black))
                    .tracking(1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .outlined(4)
                Text(T("Frappe l'écran d'un doigt.\nL'accéléromètre mesure ta force.",
                       "Strike the screen with one finger.\nThe accelerometer measures your strength."))
                    .font(.toy(16, .bold))
                    .multilineTextAlignment(.center)
                    .outlined(2)
            }
            .padding(.top, 26)
            Spacer()
            AmbiancePicker()
            if game.best > 0 { BestPill() }
            Button {
                Haptics.tap()
                Sound.play(.tap)
                game.play()
            } label: {
                Text(T("JOUER", "PLAY"))
                    .font(.toy(27, .black))
                    .frame(maxWidth: .infinity)
                    .frame(height: 64)
            }
            .buttonStyle(ToyButton())
            .padding(.bottom, 10)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
    }
}

/// Le choix de l'ambiance : une pastille par décor, la scène change aussitôt derrière.
struct AmbiancePicker: View {
    @Environment(Game.self) private var game

    var body: some View {
        VStack(spacing: 8) {
            Text(game.ambiance.name)
                .font(.toy(14, .heavy))
                .foregroundStyle(Ink.navy)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Capsule().fill(Ink.cream))
                .overlay(Capsule().strokeBorder(Ink.navy, lineWidth: 2.5))
            HStack(spacing: 12) {
                ForEach(Ambiance.all) { ambiance in
                    let chosen = ambiance == game.ambiance
                    Button {
                        Haptics.tap()
                        Sound.play(.tap)
                        game.choose(ambiance)
                    } label: {
                        Circle()
                            .fill(LinearGradient(stops: [.init(color: Color(hex: ambiance.swatch.0), location: 0.5),
                                                         .init(color: Color(hex: ambiance.swatch.1), location: 0.5)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: 44, height: 44)
                            .overlay(Circle().strokeBorder(Ink.navy, lineWidth: 3))
                            .padding(4)
                            .overlay(Circle().strokeBorder(.white, lineWidth: chosen ? 3 : 0))
                            .scaleEffect(chosen ? 1.08 : 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ambiance.name)
                }
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: game.ambiance)
    }
}

/// Le record.
struct BestPill: View {
    @Environment(Game.self) private var game
    var compact = false

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "trophy.fill").foregroundStyle(Ink.sun)
            Text(compact ? Force.text(game.best) : Force.text(game.best) + "  ·  " + Tier.all[Tier.index(at: game.best)].name)
        }
        .font(.toy(compact ? 15 : 16, .heavy))
        .foregroundStyle(Ink.navy)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: compact ? 36 : 40)
        .background(Capsule().fill(Ink.cream))
        .overlay(Capsule().strokeBorder(Ink.navy, lineWidth: 3))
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

            VStack(spacing: 8) {
                Text(T("FRAPPE !", "STRIKE!"))
                    .font(.toy(54, .black))
                    .outlined(4)
                    .scaleEffect(pulse ? 1.07 : 0.95)
                    .padding(.top, 56)
                Text(T("Un doigt, un coup sec,\nn'importe où sur l'écran.", "One finger, one sharp tap,\nanywhere on the screen."))
                    .font(.toy(17, .bold))
                    .multilineTextAlignment(.center)
                    .outlined(2)
                if let hint = game.hint {
                    Text(hint)
                        .font(.toy(15, .heavy))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Ink.coral))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Ink.navy, lineWidth: 3))
                        .padding(.top, 6)
                }
                Spacer()
                HStack(spacing: 8) {
                    Image(systemName: "hand.raised.fill").foregroundStyle(Ink.coral)
                    Text(T("Tiens bien ton téléphone dans l'autre main.", "Hold your phone firmly in your other hand."))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.toy(14, .heavy))
                .foregroundStyle(Ink.navy)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(Capsule().fill(Ink.cream))
                .overlay(Capsule().strokeBorder(Ink.navy, lineWidth: 3))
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
                            .font(.system(size: 18, weight: .black))
                            .foregroundStyle(Ink.navy)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(Ink.cream))
                            .overlay(Circle().strokeBorder(Ink.navy, lineWidth: 3))
                    }
                    Spacer()
                    if game.best > 0 { BestPill(compact: true).allowsHitTesting(false) }
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { pulse = true }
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

/// Le choc en très gros : le nombre, puis « g » en plus petit.
struct ForceText: View {
    let g: Double

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Force.number(g)).font(.toy(72, .black)).monospacedDigit()
            Text("g").font(.toy(34, .heavy))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .outlined(4)
    }
}

struct RisingLayer: View {
    @Environment(Game.self) private var game

    var body: some View {
        VStack(spacing: 0) {
            ForceText(g: game.level)
            Text(Tier.all[game.tier].name)
                .font(.toy(24, .heavy))
                .outlined(3)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 30)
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
                    Text(T("NOUVEAU RECORD !", "NEW RECORD!"))
                        .font(.toy(15, .black))
                        .foregroundStyle(Ink.navy)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Capsule().fill(Ink.sun))
                        .overlay(Capsule().strokeBorder(Ink.navy, lineWidth: 3))
                }
                ForceText(g: outcome.g)
                Text(Tier.all[outcome.tier].name)
                    .font(.toy(27, .heavy))
                    .outlined(3)
                Spacer()
                card(outcome)
                Button {
                    Haptics.tap()
                    game.menu()
                } label: {
                    Text("Menu")
                        .font(.toy(16, .heavy))
                        .foregroundStyle(.white)
                        .shadow(color: Ink.navy.opacity(0.8), radius: 3, y: 1)
                        .frame(height: 40)
                        .padding(.horizontal, 30)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, outcome.record ? 14 : 30)
            .padding(.bottom, 4)
        }
    }

    private func card(_ outcome: Outcome) -> some View {
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("LA COURBE DE TON COUP", "YOUR HIT, AS THE SENSOR SAW IT"))
                        .font(.toy(12, .heavy))
                        .foregroundStyle(Ink.navy.opacity(0.6))
                    if outcome.tier + 1 < Tier.all.count {
                        let next = Tier.all[outcome.tier + 1]
                        Text(T("Prochain rang : \(next.name), à \(Force.short(next.floor))",
                               "Next rank: \(next.name), at \(Force.short(next.floor))"))
                            .font(.toy(15, .heavy))
                            .foregroundStyle(Ink.navy)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(T("La cloche a sonné : rang maximum !", "You rang the bell: top rank!"))
                            .font(.toy(15, .heavy))
                            .foregroundStyle(Ink.navy)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 10)
                if outcome.trace.count > 1 {
                    TraceView(samples: outcome.trace).frame(width: 112, height: 50)
                }
            }
            HStack(spacing: 12) {
                ShareLink(item: T("J'ai frappé à \(Force.text(outcome.g)) sur Pichenette : rang « \(Tier.all[outcome.tier].name) ». Qui dit mieux ?",
                                  "I hit \(Force.text(outcome.g)) on Pichenette: rank “\(Tier.all[outcome.tier].name)”. Beat that!")) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 22, weight: .heavy))
                        .frame(width: 36, height: 58)
                }
                .buttonStyle(ToyButton(color: .white, text: Ink.navy))
                Button {
                    Haptics.tap()
                    Sound.play(.tap)
                    game.again()
                } label: {
                    Text(T("REJOUER", "AGAIN"))
                        .font(.toy(23, .black))
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                }
                .buttonStyle(ToyButton())
            }
            .padding(.bottom, 6)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 28).fill(Ink.cream))
        .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(Ink.navy, lineWidth: 3))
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
            .stroke(Ink.coral, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
    }
}
