import SwiftUI
import UIKit

// MARK: - L'écran de jeu

/// Une poêle seule (avec ses étoiles), ou un contre-la-montre : plusieurs poêles enchaînées sur un seul chrono.
struct GameView: View {
    /// La poêle jouée (la première, en contre-la-montre) et son numéro dans le menu.
    let first: Level
    let index: Int
    let ingredient: Ingredient
    /// Le contre-la-montre en cours, s'il y en a un.
    let run: Course?
    let onExit: () -> Void
    let onNext: (() -> Void)?

    @Environment(Scores.self) private var scores
    @State private var game: Game
    /// Le capteur est partagé par tous les écrans de jeu : la position de repos se garde d'une poêle à l'autre.
    private var sensor: TiltSensor { Session.sensor }
    @State private var previousBest: Double?
    /// Contre-la-montre : la poêle en cours, le temps des poêles déjà finies, le rang mondial une fois arrivé.
    @State private var step = 0
    @State private var banked = 0.0
    @State private var rank: Int?
    /// Peu de hauteur à l'écran : les cartes se font plus petites.
    @State private var tight = false

    init(level: Level, index: Int, ingredient: Ingredient, run: Course? = nil, onExit: @escaping () -> Void, onNext: (() -> Void)?) {
        self.first = level
        self.index = index
        self.ingredient = ingredient
        self.run = run
        self.onExit = onExit
        self.onNext = onNext
        _game = State(initialValue: Game(level: level, ingredient: ingredient))
    }

    private var level: Level { game.level }
    private var total: Double { banked + game.time }
    private var lastStep: Bool { run.map { step + 1 >= $0.levels.count } ?? true }

    var body: some View {
        GeometryReader { geo in
            // Écran large (iPad couché, iPhone Duo déplié) : la poêle à gauche, le chrono et les boutons à droite.
            // Écran haut (iPhone, iPad debout) : la poêle au milieu, le chrono au-dessus, les boutons en dessous.
            let wide = geo.size.width > geo.size.height * 0.95 || Shot.wide
            let panel: CGFloat = wide ? min(0.46, max(0.34, 330 / max(1, geo.size.width))) : 0
            // La partie avance dans la boucle d'affichage 3D ; ici on ne rafraîchit que le chrono et les cartes.
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let now = timeline.date
                let _ = tick(now)
                ZStack {
                    PanScene(game: game, panel: panel)
                        .ignoresSafeArea()
                        .accessibilityLabel(T("La poêle", "The pan"))
                    // Sans capteur seulement, on incline la poêle en faisant glisser le doigt. Avec un capteur, un pouce
                    // posé sur l'écran (inévitable sur un grand écran tenu à deux mains) ne doit surtout pas prendre la main.
                    Color.clear
                        .contentShape(Rectangle())
                        .ignoresSafeArea()
                        .allowsHitTesting(!sensor.available)
                        .gesture(
                            DragGesture(minimumDistance: 6)
                                .onChanged { value in
                                    var x = Double(value.translation.width) / 90, y = Double(value.translation.height) / 90
                                    let m = hypot(x, y)
                                    if m > 1 { x /= m; y /= m }
                                    Session.touch = (x, y)
                                }
                                .onEnded { _ in Session.touch = nil }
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
                // Peu de hauteur (Duo déplié, iPhone couché) : des cartes plus compactes.
                tight = size.height < 560
                Session.screenChanged()
            }
        }
        .background(Ink.stove.ignoresSafeArea())
        .aimGate { !game.running }
        .onAppear {
            // Capteur, sons, vibrations, écran qui ne se met pas en veille et ne pivote pas : tout ce qui dure le temps du jeu.
            Session.enter()
            wire(game)
            switch Shot.route {
            // Captures d'écran : le robot joue d'un coup plusieurs secondes, à l'écart du fil principal pour ne pas
            // figer l'interface au lancement.
            case "play", "run":
                let played = game
                played.autopilot = true
                DispatchQueue.global(qos: .userInitiated).async { played.fastForward(seconds: Shot.seconds) }
            case "win":
                let played = game
                played.autopilot = true
                DispatchQueue.global(qos: .userInitiated).async { played.fastForward(seconds: 300) }
            case "runwin":
                // Capture de l'arrivée d'un contre-la-montre : on saute à la dernière poêle.
                if let run, let last = run.levels.last {
                    step = run.levels.count - 1
                    banked = 71.38
                    let fresh = Game(level: last, ingredient: ingredient)
                    wire(fresh)
                    game = fresh
                    fresh.autopilot = true
                    DispatchQueue.global(qos: .userInitiated).async { fresh.fastForward(seconds: 300) }
                }
            default:
                break
            }
        }
        .onDisappear {
            Session.leave()
        }
    }

    /// Le chrono en haut, puis en bas ce qui convient au moment : le départ, la partie, l'arrivée.
    private func hud(_ now: Date) -> some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 0)
            if game.finished {
                if let run {
                    if lastStep { runCard(run, now) } else { relay(run) }
                } else {
                    resultCard(now)
                }
            } else if game.running {
                playBar
            } else if run != nil, step > 0 {
                relay(run!)
            } else {
                readyCard
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    // MARK: Déroulement

    /// Branche les sons, les vibrations et la suite (record, poêle suivante) sur une partie.
    private func wire(_ game: Game) {
        // La partie tourne dans la boucle d'affichage : ses signaux reviennent ici sur le fil principal.
        game.onImpact = { strength in
            DispatchQueue.main.async {
                Haptics.bump(strength)
                Sound.play(.tock, volume: Float(min(1, 0.25 + strength / 2.5)))
            }
        }
        game.onQuarter = { _ in
            DispatchQueue.main.async {
                Haptics.step()
                Sound.play(.tick, volume: 0.6)
            }
        }
        game.onSet = { frozen in
            DispatchQueue.main.async {
                Haptics.snap()
                if frozen { Sound.play(.crack, volume: 0.8) }
            }
        }
        game.onFinish = { [weak game] time in
            Task { @MainActor in
                Sound.play(.win)
                Haptics.success()
                Haptics.buzz()
                guard let game else { return }
                finished(game, time: time)
            }
        }
    }

    private func finished(_ done: Game, time: Double) {
        guard done === game else { return }
        guard let run else {
            // Le record d'avant, pour dire à l'arrivée s'il est battu.
            previousBest = scores.time(done.level, ingredient)
            scores.record(done.level, ingredient, time: time)
            return
        }
        if lastStep {
            let whole = banked + time
            previousBest = scores.runBest(run)
            scores.recordRun(run, time: whole)
            GameCenter.shared.submit(whole, to: run.board)
            Task { @MainActor in
                // Le classement met un instant à tenir compte du score qu'on vient d'envoyer.
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                rank = await GameCenter.shared.rank(run.board)
            }
        } else {
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                advance(after: done)
            }
        }
    }

    /// Contre-la-montre : passe à la poêle suivante, qui démarre toute seule (la position de repos est gardée).
    private func advance(after done: Game) {
        guard let run, done === game, done.finished, step + 1 < run.levels.count else { return }
        banked += done.time
        step += 1
        Sound.play(.whoosh, volume: 0.7)
        let fresh = Game(level: run.levels[step], ingredient: ingredient)
        wire(fresh)
        game = fresh
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            if fresh === game { fresh.start() }
        }
    }

    /// Appelé à chaque rafraîchissement de l'interface : règle les ambiances sonores et le grondement sur la partie.
    private func tick(_ now: Date) {
        // Le feu ronronne tant qu'on est devant la poêle ; le grésillement suit la vitesse, plus fort sur la poêle sèche.
        let glide = min(1, game.speed / 1.6)
        Sound.level(.fire, game.finished ? 0.25 : 0.5)
        Sound.level(.sizzle, game.running ? Float(min(1, 0.16 + 0.5 * glide + 0.34 * game.fresh * glide)) : (game.finished ? 0.12 : 0.05))
        Session.rumble.set(game.running ? glide * (0.3 + 0.5 * game.fresh) : 0, dry: game.fresh)
    }

    private func begin() {
        Haptics.tap()
        Sound.play(.tap)
        sensor.calibrate()
        game.start()
    }

    /// Recommence la poêle ; en contre-la-montre, toute la série depuis le début.
    private func restart() {
        Haptics.tap()
        step = 0
        banked = 0
        rank = nil
        let fresh = Game(level: first, ingredient: ingredient)
        wire(fresh)
        game = fresh
    }

    // MARK: Haut de l'écran

    private var caption: String {
        if let run { return "\(run.name) · \(step + 1)/\(run.levels.count)" }
        return ingredient.id == "butter" ? "\(index + 1) · \(level.name)" : "\(index + 1) · \(level.name) · \(ingredient.name)"
    }

    private var topBar: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top) {
                Button(action: onExit) { RoundIcon(symbol: "chevron.left") }
                    .accessibilityLabel(T("Retour au menu", "Back to menu"))
                Spacer(minLength: 0)
                VStack(spacing: 0) {
                    Text(caption)
                        .font(.round(14, .bold))
                        .foregroundStyle(Ink.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(clockText(total))
                        .font(.round(tight ? 34 : 42, .heavy))
                        .monospacedDigit()
                        .foregroundStyle(Ink.cream)
                        .accessibilityLabel(T("Temps : \(clockText(total)) secondes", "Time: \(clockText(total)) seconds"))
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

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Ink.card.opacity(0.95)))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
    }

    /// Avant le départ : le conseil de la poêle et le bouton qui règle la position de repos.
    private var readyCard: some View {
        card {
            VStack(spacing: 12) {
                Text(run.map { T("\($0.levels.count) poêles d'affilée, un seul chrono. Pas de pause entre les poêles !",
                                 "\($0.levels.count) pans in a row, one clock. No break between pans!") } ?? level.tip)
                    .font(.round(16, .semibold))
                    .foregroundStyle(Ink.cream)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if run == nil, !ingredient.tip.isEmpty {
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
                AimButton()
            }
        }
    }

    /// Contre-la-montre, entre deux poêles : on annonce la suivante, elle part toute seule.
    private func relay(_ run: Course) -> some View {
        let coming = game.finished ? step + 2 : step + 1
        return Label(T("Poêle \(coming) sur \(run.levels.count)… prêt ?", "Pan \(coming) of \(run.levels.count)… ready?"), systemImage: "forward.fill")
            .font(.round(17, .bold))
            .foregroundStyle(Ink.night)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Capsule().fill(Ink.butter))
            .padding(.bottom, 24)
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
            HStack(alignment: .center, spacing: 12) {
                TiltDial(x: game.tiltX, y: game.tiltY)
                if let run {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(level.name).font(.round(13, .bold)).foregroundStyle(Ink.cream).lineLimit(1)
                        Text(scores.runBest(run).map { T("Record : \(clockText($0)) s", "Best: \(clockText($0)) s") } ?? T("Premier essai", "First try"))
                            .font(.round(13, .bold))
                            .foregroundStyle(Ink.dim)
                    }
                } else {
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
                }
                Spacer(minLength: 0)
                if sensor.available {
                    Button {
                        Haptics.tap()
                        sensor.calibrate()
                    } label: {
                        Label(T("Recentrer", "Recentre"), systemImage: "scope").lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .buttonStyle(ButterButton(filled: false))
                }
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
        return card {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { k in
                        let pop = k < earned ? starPop(k, since) : 1
                        Image(systemName: k < earned ? "star.fill" : "star")
                            .font(.system(size: tight ? 26 : 36, weight: .bold))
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
                    .font(.round(tight ? 30 : 40))
                    .monospacedDigit()
                    .foregroundStyle(Ink.butter)
                Text(isRecord ? T("Nouveau record !", "New best!")
                              : T("Record : \(clockText(previousBest ?? game.time)) s", "Best: \(clockText(previousBest ?? game.time)) s"))
                    .font(.round(14, .bold))
                    .foregroundStyle(isRecord ? Ink.cream : Ink.dim)
                if !tight {
                    HStack(spacing: 14) {
                        HStack(spacing: 5) { Stars(count: 3, size: 10); Text("\(Int(level.gold(ingredient))) s") }
                        HStack(spacing: 5) { Stars(count: 2, size: 10); Text("\(Int(level.silver(ingredient))) s") }
                    }
                    .font(.round(12, .bold))
                    .foregroundStyle(Ink.dim)
                }
                HStack(spacing: 10) {
                    Button(action: onExit) {
                        Image(systemName: "square.grid.2x2.fill").frame(minWidth: 24)
                    }
                    .buttonStyle(ButterButton(filled: false))
                    .accessibilityLabel(T("Menu", "Menu"))
                    Button(action: restart) {
                        Text(T("Rejouer", "Again")).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: onNext == nil ? .infinity : nil)
                    }
                    .buttonStyle(ButterButton(filled: onNext == nil))
                    if let onNext {
                        Button {
                            Haptics.tap()
                            onNext()
                        } label: {
                            Text(T("Suivante", "Next")).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(ButterButton())
                    }
                }
                .padding(.top, 4)
            }
        }
        .opacity(show)
        .offset(y: (1 - show) * 30)
        .allowsHitTesting(show > 0.9)
    }

    /// L'arrivée d'un contre-la-montre : le temps total, le record, le rang mondial.
    private func runCard(_ run: Course, _ now: Date) -> some View {
        let since = game.finishedAt.map { now.timeIntervalSince($0) } ?? 0
        let show = min(1, max(0, (since - 0.9) / 0.35))
        let isRecord = previousBest.map { total < $0 } ?? true
        return card {
            VStack(spacing: 10) {
                if !tight {
                    Image(systemName: "flag.checkered")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(Ink.butter)
                        .accessibilityHidden(true)
                }
                Text(T("\(run.name) : terminé !", "\(run.name): done!"))
                    .font(.round(20))
                    .foregroundStyle(Ink.cream)
                    .multilineTextAlignment(.center)
                Text(clockText(total) + " s")
                    .font(.round(tight ? 30 : 40))
                    .monospacedDigit()
                    .foregroundStyle(Ink.butter)
                Text(isRecord ? T("Nouveau record !", "New best!")
                              : T("Record : \(clockText(previousBest ?? total)) s", "Best: \(clockText(previousBest ?? total)) s"))
                    .font(.round(14, .bold))
                    .foregroundStyle(isRecord ? Ink.cream : Ink.dim)
                if let rank {
                    Label(T("Ton meilleur temps est n° \(rank) mondial", "Your best time ranks #\(rank) worldwide"), systemImage: "globe")
                        .font(.round(14, .bold))
                        .foregroundStyle(Ink.cream)
                        .multilineTextAlignment(.center)
                }
                Button {
                    Haptics.tap()
                    GameCenter.shared.show(run.board)
                } label: {
                    Label(T("Classement mondial", "World ranking"), systemImage: "trophy.fill").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                }
                .buttonStyle(ButterButton())
                HStack(spacing: 10) {
                    Button(action: onExit) {
                        Label(T("Menu", "Menu"), systemImage: "square.grid.2x2.fill").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ButterButton(filled: false))
                    Button(action: restart) {
                        Label(T("Rejouer", "Again"), systemImage: "arrow.counterclockwise").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ButterButton(filled: false))
                }
                .padding(.top, 4)
            }
        }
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
