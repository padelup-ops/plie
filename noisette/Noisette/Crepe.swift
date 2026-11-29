import SceneKit
import SwiftUI
import UIKit

// MARK: - Le bonus : les crêpes sautées

/// Un coup de poignet vers le haut fait sauter la crêpe : elle monte, se retourne, et dérive.
/// Il faut la rattraper en inclinant l'appareil pour la ramener au-dessus de la poêle.
/// Chaque crêpe rattrapée compte ; plus on enchaîne, plus elle part de travers. Une crêpe à côté, et c'est fini.
final class CrepeGame {
    enum Phase { case resting, flying, missed }

    /// Rayon de la crêpe et distance au centre à ne pas dépasser pour qu'elle retombe dans la poêle (rayon 1).
    static let radius = 0.68
    static let reach = 0.44
    static let perfect = 0.13
    /// Force du coup de poignet (en g) qui déclenche le saut, et celle d'un grand coup (double tour).
    static let flick = 0.75
    static let bigFlick = 1.7
    static let gravity = 7.0

    private(set) var phase = Phase.resting
    /// Position du centre de la crêpe dans le repère de la poêle, et sa hauteur au-dessus du fond.
    private(set) var x = 0.0
    private(set) var y = 0.0
    private(set) var height = 0.0
    /// Angle de retournement (un demi-tour par saut simple) et petite rotation à plat.
    private(set) var turn = 0.0
    private(set) var spin = 0.0
    private(set) var squash = 0.0
    private(set) var tiltX = 0.0
    private(set) var tiltY = 0.0
    private(set) var clock = 0.0
    private(set) var sinceMiss = 0.0
    private(set) var score = 0
    private(set) var catches = 0

    /// Signaux pour les sons et les vibrations (ils arrivent depuis la boucle d'affichage).
    var onToss: ((Int) -> Void)?
    var onCatch: ((Bool, Int) -> Void)?
    var onMiss: ((Int) -> Void)?

    private var vx = 0.0
    private var vy = 0.0
    private var rise = 0.0
    private var turnRate = 0.0
    private var turnGoal = 0.0
    private var flips = 1
    private var rest = 0.0
    private var last: TimeInterval?
    private var wanted: Double?
    private let lock = NSLock()

    /// Lance la crêpe à la main (balayage vers le haut), pour jouer sans secouer l'appareil.
    func toss(strength: Double) {
        lock.lock()
        wanted = strength
        lock.unlock()
    }

    /// Avance jusqu'à l'instant donné. `lift` est l'accélération vers le haut donnée par la main, en g.
    func advance(at now: TimeInterval, tilt: (x: Double, y: Double), lift: Double) {
        lock.lock()
        defer { lock.unlock() }
        var dt = 0.0
        if let last { dt = min(0.05, max(0, now - last)) }
        last = now
        clock += dt
        let blend = 1 - exp(-dt / 0.05)
        tiltX += (tilt.x - tiltX) * blend
        tiltY += (tilt.y - tiltY) * blend
        squash *= exp(-dt / 0.12)
        if frozen { return }

        switch phase {
        case .resting:
            rest += dt
            // Posée, la crêpe revient doucement au milieu de la poêle.
            let back = 1 - exp(-dt / 0.25)
            x -= x * back
            y -= y * back
            let asked = wanted ?? lift
            wanted = nil
            // Un petit délai après la réception : le geste qui rattrape ne doit pas relancer.
            if rest > 0.3, asked >= CrepeGame.flick { launch(asked) }
        case .flying:
            wanted = nil
            rise -= CrepeGame.gravity * dt
            height += rise * dt
            turn = min(turnGoal, turn + turnRate * dt)
            spin += 0.9 * dt
            // En l'air, incliner l'appareil la ramène : elle glisse du côté qui penche, comme le beurre.
            vx += tiltX * 2.6 * dt
            vy += tiltY * 2.6 * dt
            x += vx * dt
            y += vy * dt
            if height <= 0, rise < 0 { land() }
        case .missed:
            wanted = nil
            sinceMiss += dt
            // Elle glisse hors de la poêle.
            x += vx * dt * 0.6
            y += vy * dt * 0.6
        }
    }

    private func launch(_ strength: Double) {
        flips = strength >= CrepeGame.bigFlick ? 2 : 1
        rise = min(4.2, 2.7 + (strength - CrepeGame.flick) * 1.5)
        let flight = 2 * rise / CrepeGame.gravity
        turnGoal = turn + Double(flips) * Double.pi
        turnRate = Double(flips) * Double.pi / (flight * 0.92)
        // Elle part un peu de travers, de plus en plus à mesure qu'on enchaîne.
        let wild = min(0.62, 0.2 + 0.035 * Double(catches))
        let angle = Double.random(in: 0..<(2 * Double.pi))
        let kick = wild * Double.random(in: 0.55...1)
        vx = cos(angle) * kick + tiltX * 0.25
        vy = sin(angle) * kick + tiltY * 0.25
        height = 0.001
        phase = .flying
        onToss?(flips)
    }

    private func land() {
        height = 0
        rise = 0
        turn = turnGoal
        let off = hypot(x, y)
        if off <= CrepeGame.reach {
            let clean = off <= CrepeGame.perfect
            let points = flips + (clean ? 1 : 0)
            score += points
            catches += 1
            squash = 1
            rest = 0
            vx = 0
            vy = 0
            phase = .resting
            onCatch?(clean, points)
        } else {
            sinceMiss = 0
            phase = .missed
            // Elle continue sur sa lancée, vers l'extérieur.
            let push = 0.9 / max(0.2, off)
            vx = x * push
            vy = y * push
            onMiss?(score)
        }
    }

    /// Capture d'écran : une crêpe en plein saut, avec quelques points déjà marqués.
    func pose() {
        lock.lock()
        defer { lock.unlock() }
        score = 12
        catches = 9
        phase = .flying
        height = 0.95
        rise = 0.0001
        turn = 2.2
        turnGoal = 2.2
        turnRate = 0
        x = 0.16
        y = -0.1
        vx = 0
        vy = 0
        frozen = true
    }

    /// La pose est figée (capture d'écran) : la crêpe reste en l'air.
    private var frozen = false
}

// MARK: - L'écran du bonus

struct CrepeView: View {
    let onExit: () -> Void

    @Environment(Scores.self) private var scores
    @State private var game = CrepeGame()
    @State private var tight = false
    @State private var previousBest = 0
    @State private var rank: Int?
    @State private var praise: String?
    @State private var praiseAt = Date.distantPast

    static let board = "butterpanic.crepes"

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height * 0.95 || Shot.wide
            let panel: CGFloat = wide ? min(0.46, max(0.34, 330 / max(1, geo.size.width))) : 0
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let now = timeline.date
                let _ = tick()
                ZStack {
                    CrepeScene(game: game, panel: panel)
                        .ignoresSafeArea()
                        .accessibilityLabel(T("La poêle et sa crêpe", "The pan and its crêpe"))
                    // Au doigt : glisser incline la poêle, balayer vers le haut fait sauter la crêpe.
                    Color.clear
                        .contentShape(Rectangle())
                        .ignoresSafeArea()
                        .gesture(
                            DragGesture(minimumDistance: 6)
                                .onChanged { value in
                                    var x = Double(value.translation.width) / 90, y = Double(value.translation.height) / 90
                                    let m = hypot(x, y)
                                    if m > 1 { x /= m; y /= m }
                                    Session.touch = (x, y)
                                }
                                .onEnded { value in
                                    Session.touch = nil
                                    let up = -Double(value.predictedEndTranslation.height)
                                    if game.phase == .resting, up > 160 { game.toss(strength: up > 520 ? 1.9 : 1.1) }
                                }
                        )
                        .accessibilityHidden(true)

                    if wide {
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            hud(now).frame(width: geo.size.width * panel)
                        }
                    } else {
                        hud(now).frame(maxWidth: 560)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .onChange(of: geo.size, initial: true) { _, size in
                tight = size.height < 560
                Session.sensor.orientation = Session.interfaceOrientation()
            }
        }
        .background(Ink.stove.ignoresSafeArea())
        .onAppear {
            Session.enter()
            wire(game)
            if Shot.route == "crepe" { game.pose() }
        }
        .onDisappear { Session.leave() }
    }

    // MARK: Déroulement

    private func wire(_ game: CrepeGame) {
        previousBest = scores.crepes
        game.onToss = { flips in
            DispatchQueue.main.async {
                Haptics.tap()
                Sound.play(.whoosh, volume: flips > 1 ? 0.9 : 0.6)
            }
        }
        game.onCatch = { clean, points in
            DispatchQueue.main.async {
                Haptics.bump(clean ? 1.6 : 1.0)
                Sound.play(.tock, volume: 0.9)
                if clean { Sound.play(.tick, volume: 0.7) }
                praise = clean ? T("Pile au milieu ! +\(points)", "Dead centre! +\(points)") : (points > 1 ? T("Double tour ! +\(points)", "Double flip! +\(points)") : "+\(points)")
                praiseAt = Date()
            }
        }
        game.onMiss = { [weak game] total in
            Task { @MainActor in
                Haptics.buzz()
                Sound.play(.crack, volume: 0.9)
                guard let game, game === self.game else { return }
                scores.recordCrepes(total)
                GameCenter.shared.submit(points: total, to: CrepeView.board)
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                rank = await GameCenter.shared.rank(CrepeView.board)
            }
        }
    }

    private func tick() {
        Sound.level(.fire, 0.45)
        Sound.level(.sizzle, game.phase == .resting ? 0.3 : 0.08)
        Session.rumble.set(0, dry: 0)
    }

    private func restart() {
        Haptics.tap()
        rank = nil
        praise = nil
        let fresh = CrepeGame()
        wire(fresh)
        game = fresh
    }

    // MARK: Interface

    private func hud(_ now: Date) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                Button(action: onExit) { RoundIcon(symbol: "chevron.left") }
                    .accessibilityLabel(T("Retour au menu", "Back to menu"))
                Spacer(minLength: 0)
                VStack(spacing: 0) {
                    Text(T("Crêpes sautées", "Crêpe flip"))
                        .font(.round(14, .bold))
                        .foregroundStyle(Ink.dim)
                    Text("\(game.score)")
                        .font(.round(tight ? 38 : 48, .heavy))
                        .monospacedDigit()
                        .foregroundStyle(Ink.cream)
                        .accessibilityLabel(T("\(game.score) points", "\(game.score) points"))
                    Text(T("Record : \(max(scores.crepes, previousBest))", "Best: \(max(scores.crepes, previousBest))"))
                        .font(.round(13, .bold))
                        .foregroundStyle(Ink.dim)
                }
                Spacer(minLength: 0)
                Button(action: restart) { RoundIcon(symbol: "arrow.counterclockwise") }
                    .accessibilityLabel(T("Recommencer", "Restart"))
            }
            if let praise, now.timeIntervalSince(praiseAt) < 1.1, game.phase != .missed {
                let age = now.timeIntervalSince(praiseAt)
                Text(praise)
                    .font(.round(18, .heavy))
                    .foregroundStyle(Ink.night)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Ink.butter))
                    .opacity(min(1, (1.1 - age) / 0.3))
                    .offset(y: -CGFloat(age) * 14)
                    .padding(.top, 10)
            }
            Spacer(minLength: 0)
            if game.phase == .missed {
                missCard
            } else if game.catches == 0, game.phase == .resting {
                helpCard
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Ink.card.opacity(0.95)))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
    }

    private var helpCard: some View {
        card {
            VStack(spacing: 10) {
                Label(T("Fais sauter la crêpe !", "Flip the crêpe!"), systemImage: "arrow.up.circle.fill")
                    .font(.round(18, .heavy))
                    .foregroundStyle(Ink.butter)
                Text(Session.sensor.available
                     ? T("Un coup de poignet vers le haut la fait sauter. Incline ensuite l'appareil pour la ramener au-dessus de la poêle. Un grand coup : double tour.",
                         "A flick of the wrist upwards flips it. Then tilt the device to bring it back over the pan. A big flick: double flip.")
                     : T("Balaye l'écran vers le haut pour la faire sauter, puis fais glisser ton doigt pour incliner la poêle.",
                         "Swipe up on the screen to flip it, then drag your finger to tilt the pan."))
                    .font(.round(15, .semibold))
                    .foregroundStyle(Ink.cream)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if Session.sensor.available {
                    Label(T("Tiens bien ton appareil, à deux mains si besoin.", "Hold your device firmly, with both hands if needed."), systemImage: "hand.raised.fill")
                        .font(.round(13, .bold))
                        .foregroundStyle(Ink.dim)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var missCard: some View {
        let show = min(1, max(0, (game.sinceMiss - 0.5) / 0.3))
        let record = game.score > previousBest
        return card {
            VStack(spacing: 10) {
                Text(T("À côté !", "Missed!"))
                    .font(.round(20))
                    .foregroundStyle(Ink.cream)
                Text(T("\(game.score) points", "\(game.score) points"))
                    .font(.round(tight ? 30 : 40))
                    .monospacedDigit()
                    .foregroundStyle(Ink.butter)
                Text(record ? T("Nouveau record !", "New best!") : T("Record : \(previousBest)", "Best: \(previousBest)"))
                    .font(.round(14, .bold))
                    .foregroundStyle(record ? Ink.cream : Ink.dim)
                if let rank {
                    Label(T("Ton record est n° \(rank) mondial", "Your best ranks #\(rank) worldwide"), systemImage: "globe")
                        .font(.round(14, .bold))
                        .foregroundStyle(Ink.cream)
                        .multilineTextAlignment(.center)
                }
                Button(action: restart) {
                    Label(T("Rejouer", "Again"), systemImage: "arrow.counterclockwise").lineLimit(1).frame(maxWidth: .infinity)
                }
                .buttonStyle(ButterButton())
                HStack(spacing: 10) {
                    Button(action: onExit) {
                        Label(T("Menu", "Menu"), systemImage: "square.grid.2x2.fill").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ButterButton(filled: false))
                    Button {
                        Haptics.tap()
                        GameCenter.shared.show(CrepeView.board)
                    } label: {
                        Label(T("Classement", "Ranking"), systemImage: "trophy.fill").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ButterButton(filled: false))
                }
            }
        }
        .opacity(show)
        .offset(y: (1 - show) * 30)
        .allowsHitTesting(show > 0.9)
    }
}

/// La scène 3D du bonus : la crêpière, avec la crêpe à la place du beurre.
struct CrepeScene: UIViewRepresentable {
    let game: CrepeGame
    var panel: CGFloat = 0

    func makeCoordinator() -> Stage {
        Stage(level: Levels.all.first ?? Levels.fallback, ingredient: Ingredients.butter, crepe: true)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.cameraNode
        view.backgroundColor = UIColor(red: 0.03, green: 0.03, blue: 0.035, alpha: 1)
        view.contentScaleFactor = min(UIScreen.main.scale, 2)
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        view.isUserInteractionEnabled = false
        context.coordinator.crepeGame = game
        context.coordinator.sync(game)
        view.delegate = context.coordinator
        view.isPlaying = true
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.crepeGame = game
        context.coordinator.frame(size: view.bounds.size, panel: panel)
    }
}
