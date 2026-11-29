import SwiftUI
import UIKit

// MARK: - L'écran de jeu

struct GameView: View {
    let level: Level
    let index: Int
    let ingredient: Ingredient
    let onExit: () -> Void
    let onNext: (() -> Void)?

    @Environment(Scores.self) private var scores
    @State private var game: Game
    @State private var sensor = TiltSensor()
    @State private var drag: CGSize?
    @State private var previousBest: Double?

    init(level: Level, index: Int, ingredient: Ingredient, onExit: @escaping () -> Void, onNext: (() -> Void)?) {
        self.level = level
        self.index = index
        self.ingredient = ingredient
        self.onExit = onExit
        self.onNext = onNext
        _game = State(initialValue: Game(level: level, ingredient: ingredient))
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            let now = timeline.date
            let _ = tick(now)
            ZStack {
                PanScene(game: game, now: now)
                    .ignoresSafeArea()
                    .accessibilityLabel(T("La poêle", "The pan"))
                // Sans capteur (ou pour s'entraîner), on incline la poêle en faisant glisser le doigt.
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .gesture(
                        DragGesture(minimumDistance: 6)
                            .onChanged { drag = $0.translation }
                            .onEnded { _ in drag = nil }
                    )
                    .accessibilityHidden(true)

                VStack(spacing: 0) {
                    topBar
                    Spacer(minLength: 0)
                    if game.finished {
                        resultCard(now)
                    } else if game.running {
                        playBar
                    } else {
                        readyCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 10)
            }
        }
        .background(Ink.stove.ignoresSafeArea())
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            sensor.start()
            Sound.startSizzle()
            wire(game)
            switch Shot.route {
            case "play":
                game.autopilot = true
                game.fastForward(seconds: 10)
            case "win":
                game.autopilot = true
                game.fastForward(seconds: 300)
            default:
                break
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            sensor.stop()
            Sound.stopSizzle()
        }
    }

    // MARK: Déroulement

    /// Branche les sons, les vibrations et l'enregistrement du record sur une partie.
    private func wire(_ game: Game) {
        previousBest = scores.time(level, ingredient)
        game.onImpact = { strength in
            Haptics.bump(strength)
            Sound.play(.tock, volume: Float(min(1, 0.25 + strength / 2.5)))
        }
        let played = self.level
        let melted = self.ingredient
        let board = self.scores
        game.onFinish = { time in
            Sound.play(.win)
            Haptics.success()
            DispatchQueue.main.async { board.record(played, melted, time: time) }
        }
    }

    /// Appelé à chaque image : lit l'inclinaison et fait avancer la physique.
    private func tick(_ now: Date) {
        var tilt = sensor.value
        if let drag {
            var x = Double(drag.width) / 90, y = Double(drag.height) / 90
            let m = hypot(x, y)
            if m > 1 { x /= m; y /= m }
            tilt = (x, y)
        }
        game.advance(now: now, tilt: tilt)
        Sound.sizzle(game.running ? Float(min(1, game.speed / 1.6)) * 0.7 : 0)
    }

    private func begin() {
        Haptics.tap()
        Sound.play(.tap)
        sensor.calibrate()
        game.start()
    }

    private func restart() {
        Haptics.tap()
        let fresh = Game(level: level, ingredient: ingredient)
        wire(fresh)
        game = fresh
    }

    // MARK: Haut de l'écran

    private var topBar: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top) {
                Button(action: onExit) { RoundIcon(symbol: "chevron.left") }
                    .accessibilityLabel(T("Retour au menu", "Back to menu"))
                Spacer(minLength: 0)
                VStack(spacing: 0) {
                    Text(ingredient.id == "butter" ? "\(index + 1) · \(level.name)" : "\(index + 1) · \(level.name) · \(ingredient.name)")
                        .font(.round(14, .bold))
                        .foregroundStyle(Ink.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(clockText(game.time))
                        .font(.round(42, .heavy))
                        .monospacedDigit()
                        .foregroundStyle(Ink.cream)
                        .accessibilityLabel(T("Temps : \(clockText(game.time)) secondes", "Time: \(clockText(game.time)) seconds"))
                }
                Spacer(minLength: 0)
                Button(action: restart) { RoundIcon(symbol: "arrow.counterclockwise") }
                    .accessibilityLabel(T("Recommencer", "Restart"))
            }
            HStack(spacing: 10) {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Rectangle()
                        .fill(LinearGradient(colors: [Ink.butterDeep, Ink.butter], startPoint: .leading, endPoint: .trailing))
                        .scaleEffect(x: max(0.001, game.coverage), y: 1, anchor: .leading)
                }
                .frame(height: 10)
                .clipShape(Capsule())
                Text("\(Int(game.coverage * 100)) %")
                    .font(.round(15, .bold))
                    .monospacedDigit()
                    .foregroundStyle(Ink.cream)
                    .frame(width: 52, alignment: .trailing)
            }
            .padding(.horizontal, 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(T("Poêle nappée à \(Int(game.coverage * 100)) %", "Pan \(Int(game.coverage * 100)) % coated"))
        }
    }

    // MARK: Bas de l'écran

    /// Avant le départ : le conseil de la poêle et le bouton qui règle la position de repos.
    private var readyCard: some View {
        VStack(spacing: 12) {
            Text(level.tip)
                .font(.round(16, .semibold))
                .foregroundStyle(Ink.cream)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !ingredient.tip.isEmpty {
                Text(ingredient.tip)
                    .font(.round(14, .semibold))
                    .foregroundStyle(Ink.butter)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(sensor.available
                 ? T("Tiens ton téléphone comme tu veux jouer : cette position sera « la poêle à plat ».",
                     "Hold your phone the way you want to play: this position becomes “pan held flat”.")
                 : T("Pas de capteur ici : fais glisser ton doigt sur la poêle pour l'incliner.",
                     "No motion sensor here: drag your finger on the pan to tilt it."))
                .font(.round(13, .medium))
                .foregroundStyle(Ink.dim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: begin) {
                Text(T("C'est parti !", "Let's go!")).frame(maxWidth: .infinity)
            }
            .buttonStyle(ButterButton())
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Ink.card.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
    }

    /// Pendant la partie : le niveau à bulle, les temps à battre, le bouton pour recentrer.
    private var playBar: some View {
        VStack(spacing: 10) {
            if game.isSet {
                Label(T("Figé ! Incline d'un coup sec.", "Set! Give it a sharp tilt."), systemImage: "snowflake")
                    .font(.round(15, .bold))
                    .foregroundStyle(Ink.night)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Ink.butter))
            }
            playRow
        }
    }

    private var playRow: some View {
        HStack(alignment: .center, spacing: 12) {
            TiltDial(x: game.tiltX, y: game.tiltY)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Stars(count: 3, size: 11)
                    Text("\(Int(level.gold(ingredient))) s").font(.round(13, .bold)).foregroundStyle(Ink.cream)
                }
                HStack(spacing: 6) {
                    Stars(count: 2, size: 11)
                    Text("\(Int(level.silver(ingredient))) s").font(.round(13, .bold)).foregroundStyle(Ink.dim)
                }
            }
            Spacer(minLength: 0)
            if sensor.available {
                Button {
                    Haptics.tap()
                    sensor.calibrate()
                } label: {
                    Label(T("Recentrer", "Recentre"), systemImage: "scope")
                }
                .buttonStyle(ButterButton(filled: false))
            }
        }
    }

    /// Après la dernière goutte : le temps, les étoiles, la suite.
    private func resultCard(_ now: Date) -> some View {
        let since = game.finishedAt.map { now.timeIntervalSince($0) } ?? 0
        let show = min(1, max(0, (since - 0.9) / 0.35))
        let earned = level.stars(for: game.time, with: ingredient)
        let isRecord = previousBest.map { game.time < $0 } ?? true
        let title = earned == 3 ? T("Nappage parfait !", "Perfect coat!") : (earned == 2 ? T("Bien beurrée !", "Nicely buttered!") : T("C'est nappé.", "Coated."))
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { k in
                    let pop = k < earned ? starPop(k, since) : 1
                    Image(systemName: k < earned ? "star.fill" : "star")
                        .font(.system(size: 36, weight: .bold))
                        .foregroundStyle(k < earned ? Ink.butter : Color.white.opacity(0.2))
                        .scaleEffect(starScale(pop))
                        .opacity(pop)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(T("\(earned) étoiles sur 3", "\(earned) of 3 stars"))
            Text(title)
                .font(.round(20))
                .foregroundStyle(Ink.cream)
            Text(clockText(game.time) + " s")
                .font(.round(40))
                .monospacedDigit()
                .foregroundStyle(Ink.butter)
            Text(isRecord ? T("Nouveau record !", "New best!")
                          : T("Record : \(clockText(previousBest ?? game.time)) s", "Best: \(clockText(previousBest ?? game.time)) s"))
                .font(.round(14, .bold))
                .foregroundStyle(isRecord ? Ink.cream : Ink.dim)
            HStack(spacing: 14) {
                HStack(spacing: 5) { Stars(count: 3, size: 10); Text("\(Int(level.gold(ingredient))) s") }
                HStack(spacing: 5) { Stars(count: 2, size: 10); Text("\(Int(level.silver(ingredient))) s") }
            }
            .font(.round(12, .bold))
            .foregroundStyle(Ink.dim)
            HStack(spacing: 10) {
                Button(action: onExit) {
                    Image(systemName: "square.grid.2x2.fill").frame(minWidth: 24)
                }
                .buttonStyle(ButterButton(filled: false))
                .accessibilityLabel(T("Menu", "Menu"))
                Button(action: restart) {
                    Text(T("Rejouer", "Again")).lineLimit(1).frame(maxWidth: onNext == nil ? .infinity : nil)
                }
                .buttonStyle(ButterButton(filled: onNext == nil))
                if let onNext {
                    Button {
                        Haptics.tap()
                        onNext()
                    } label: {
                        Text(T("Suivante", "Next")).lineLimit(1).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ButterButton())
                }
            }
            .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Ink.card.opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
        .opacity(show)
        .offset(y: (1 - show) * 30)
        .allowsHitTesting(show > 0.9)
    }
}

/// Les étoiles gagnées arrivent l'une après l'autre : avancement de 0 à 1, puis taille avec un petit rebond.
private func starPop(_ k: Int, _ since: Double) -> Double {
    min(1, max(0, (since - 1.15 - Double(k) * 0.22) / 0.25))
}

private func starScale(_ pop: Double) -> CGFloat {
    CGFloat(0.3 + 0.7 * pop + 0.25 * sin(pop * Double.pi))
}

/// Un petit niveau à bulle : il montre l'inclinaison que le jeu a comprise.
struct TiltDial: View {
    let x: Double
    let y: Double

    var body: some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.08))
            Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
            Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1).frame(width: 16, height: 16)
            Circle().fill(Ink.butter).frame(width: 12, height: 12)
                .offset(x: x * 15, y: y * 15)
        }
        .frame(width: 46, height: 46)
        .accessibilityHidden(true)
    }
}
