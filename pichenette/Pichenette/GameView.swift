import SwiftUI
import UIKit

// MARK: - La partie

struct Outcome {
    /// Le choc mesuré, en g.
    var g: Double
    /// L'altitude atteinte, en mètres.
    var altitude: Double
    var zone: Int
    var record: Bool
    /// La courbe du choc autour du coup.
    var trace: [Double]
}

@Observable
final class Game {
    enum Phase { case menu, armed, measuring, flying, result }

    var phase: Phase = .menu
    /// L'altitude affichée pendant la montée.
    var altitude: Double = 0
    var zone = 0
    var outcome: Outcome?
    /// Un mot au joueur quand la mesure est refusée.
    var hint: String?
    var bestAltitude: Double = 0
    var bestG: Double = 0

    @ObservationIgnored let world = World()
    @ObservationIgnored private let meter = ImpactMeter()
    @ObservationIgnored private var target: (g: Double, altitude: Double)?
    @ObservationIgnored private var trace: [Double] = []

    init() {
        bestAltitude = UserDefaults.standard.double(forKey: "bestAltitude")
        bestG = UserDefaults.standard.double(forKey: "bestG")
        world.onAltitude = { [weak self] value in self?.climb(to: value) }
        world.onApex = { [weak self] in self?.finish() }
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
        altitude = 0
        zone = 0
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

    /// La fusée part avec un choc de `g`. `freeze` fige la montée (captures d'écran).
    func fire(g: Double, freeze: Double? = nil) {
        let goal = Flight.altitude(for: g)
        target = (g, goal)
        altitude = 0
        zone = 0
        phase = .flying
        Haptics.thump(g / 3)
        Sound.play(.thump, volume: Float(min(1, 0.45 + g / 4)))
        Sound.play(Flight.height(for: goal) >= Flight.hopHeight ? .launch : .fizz)
        world.launch(altitude: goal, freeze: freeze)
    }

    private func climb(to value: Double) {
        guard phase == .flying, let target else { return }
        altitude = min(value, target.altitude)
        let reached = Zone.index(at: altitude)
        if reached > zone {
            zone = reached
            if reached >= 2 {
                Sound.play(.tick, volume: 0.7)
                Haptics.tick()
            }
        }
    }

    private func finish() {
        guard phase == .flying, let target else { return }
        altitude = target.altitude
        zone = Zone.index(at: target.altitude)
        let record = target.altitude > bestAltitude && zone >= 1
        if record {
            bestAltitude = target.altitude
            bestG = target.g
            UserDefaults.standard.set(bestAltitude, forKey: "bestAltitude")
            UserDefaults.standard.set(bestG, forKey: "bestG")
        }
        if trace.isEmpty { trace = meter.trace(touch: 0, peak: target.g) }
        outcome = Outcome(g: target.g, altitude: target.altitude, zone: zone, record: record, trace: trace)
        Sound.play(record ? .record : .ding)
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
            case .flying: FlightLayer().transition(.opacity)
            case .result: ResultLayer().transition(.opacity)
            }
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

// MARK: Le menu

struct MenuLayer: View {
    @Environment(Game.self) private var game

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 8) {
                Text("PICHENETTE")
                    .font(.toy(48, .black))
                    .tracking(1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .outlined(4)
                Text(T("Frappe l'écran d'un doigt.\nPlus le coup est sec, plus la fusée monte.",
                       "Strike the screen with one finger.\nThe sharper the hit, the higher the rocket flies."))
                    .font(.toy(17, .bold))
                    .multilineTextAlignment(.center)
                    .outlined(2)
            }
            .padding(.top, 34)
            Spacer()
            if game.bestAltitude > 0 { BestPill() }
            Button {
                Haptics.tap()
                Sound.play(.tap)
                game.play()
            } label: {
                Text(T("JOUER", "PLAY"))
                    .font(.toy(27, .black))
                    .frame(maxWidth: .infinity)
                    .frame(height: 66)
            }
            .buttonStyle(ToyButton())
            Text(T("Le choc est mesuré par l'accéléromètre de l'iPhone.", "The hit is measured by the iPhone's accelerometer."))
                .font(.toy(13, .semibold))
                .foregroundStyle(.white)
                .shadow(color: Ink.navy.opacity(0.6), radius: 3, y: 1)
                .padding(.top, 4)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 14)
    }
}

/// Le record : l'altitude et le choc qui l'a donnée.
struct BestPill: View {
    @Environment(Game.self) private var game
    var compact = false

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "trophy.fill").foregroundStyle(Ink.sun)
            Text(compact ? Altitude.text(game.bestAltitude) : Altitude.text(game.bestAltitude) + "  ·  " + Altitude.g(game.bestG))
        }
        .font(.toy(compact ? 15 : 17, .heavy))
        .foregroundStyle(Ink.navy)
        .padding(.horizontal, 14)
        .frame(height: compact ? 36 : 42)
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

            VStack(spacing: 10) {
                Text(T("FRAPPE !", "STRIKE!"))
                    .font(.toy(56, .black))
                    .outlined(4)
                    .scaleEffect(pulse ? 1.07 : 0.95)
                    .padding(.top, 64)
                Text(T("Un doigt, un coup sec,\nn'importe où sur l'écran.", "One finger, one sharp hit,\nanywhere on the screen."))
                    .font(.toy(18, .bold))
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
                    if game.bestAltitude > 0 { BestPill(compact: true).allowsHitTesting(false) }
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

// MARK: La montée

/// L'altitude en très gros : le nombre, puis son unité en plus petit.
struct AltitudeText: View {
    let meters: Double

    var body: some View {
        let parts = Altitude.parts(meters)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(parts.value).font(.toy(66, .black)).monospacedDigit()
            Text(parts.unit).font(.toy(28, .heavy))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.45)
        .outlined(4)
    }
}

struct FlightLayer: View {
    @Environment(Game.self) private var game

    var body: some View {
        VStack(spacing: 2) {
            AltitudeText(meters: game.altitude)
            Text(Zone.all[game.zone].name)
                .font(.toy(24, .heavy))
                .outlined(3)
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 40)
        .allowsHitTesting(false)
    }
}

// MARK: Le résultat

struct ResultLayer: View {
    @Environment(Game.self) private var game

    var body: some View {
        if let outcome = game.outcome {
            VStack(spacing: 2) {
                if outcome.record {
                    Text(T("NOUVEAU RECORD !", "NEW RECORD!"))
                        .font(.toy(15, .black))
                        .foregroundStyle(Ink.navy)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Capsule().fill(Ink.sun))
                        .overlay(Capsule().strokeBorder(Ink.navy, lineWidth: 3))
                        .padding(.bottom, 4)
                }
                AltitudeText(meters: outcome.altitude)
                Text(Zone.all[outcome.zone].name)
                    .font(.toy(26, .heavy))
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
                        .shadow(color: Ink.navy.opacity(0.7), radius: 3, y: 1)
                        .frame(height: 40)
                        .padding(.horizontal, 30)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, outcome.record ? 22 : 40)
            .padding(.bottom, 4)
        }
    }

    private func card(_ outcome: Outcome) -> some View {
        VStack(spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(T("CHOC MESURÉ", "MEASURED HIT"))
                        .font(.toy(12, .heavy))
                        .foregroundStyle(Ink.navy.opacity(0.6))
                    Text(Altitude.g(outcome.g))
                        .font(.toy(36, .black))
                        .foregroundStyle(Ink.navy)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 12)
                if outcome.trace.count > 1 {
                    TraceView(samples: outcome.trace).frame(width: 132, height: 54)
                }
            }
            if outcome.zone + 1 < Zone.all.count {
                let next = Zone.all[outcome.zone + 1]
                Text(T("Prochain palier : \(next.name), à \(Altitude.g(Flight.g(for: next.floor)))",
                       "Next stop: \(next.name), at \(Altitude.g(Flight.g(for: next.floor)))"))
                    .font(.toy(14, .bold))
                    .foregroundStyle(Ink.navy.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 12) {
                ShareLink(item: T("J'ai envoyé ma fusée à \(Altitude.text(outcome.altitude)) d'une pichenette de \(Altitude.g(outcome.g)). Qui dit mieux ?",
                                  "I flicked my rocket up to \(Altitude.text(outcome.altitude)) with a \(Altitude.g(outcome.g)) hit. Beat that!")) {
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
