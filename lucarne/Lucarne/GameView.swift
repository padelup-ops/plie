import SwiftUI
import UIKit

// MARK: - L'écran de jeu

/// Un match de coupe ou un défi. Le doigt glisse : le ballon roule dans ce sens. Le doigt touche : le ballon saute.
struct GameView: View {
    let level: Level
    let onExit: () -> Void
    let onNext: (() -> Void)?

    @Environment(Scores.self) private var scores
    @State private var play: Play
    @State private var paused = false
    /// Le glissement en cours : d'où il part, où est le doigt.
    @State private var dragFrom: CGPoint?
    @State private var dragTo: CGPoint?
    /// Le mot qui s'affiche un instant au milieu de l'écran (« BUT ! », « Esquive ! »).
    @State private var banner: String?
    @State private var bannerColor = Ink.gold
    @State private var bannerCount = 0
    /// La partie est finie : son résultat.
    @State private var outcome: Match?
    @State private var record = false

    init(level: Level, onExit: @escaping () -> Void, onNext: (() -> Void)?) {
        self.level = level
        self.onExit = onExit
        self.onNext = onNext
        _play = State(initialValue: Play(level: level))
    }

    var body: some View {
        // La partie avance dans la boucle d'affichage 3D ; ici on ne rafraîchit que le score, le chrono et les cartes.
        TimelineView(.animation(minimumInterval: 1.0 / 20)) { _ in
            let match = play.now
            ZStack {
                PitchScene(play: play, skin: scores.skin)
                    .ignoresSafeArea()
                    .accessibilityLabel(T("Le terrain", "The pitch"))
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .gesture(swipe)
                    .accessibilityHidden(true)
                trail
                if let banner {
                    Text(banner)
                        .font(.round(banner.count > 8 ? 34 : 58, .black))
                        .foregroundStyle(bannerColor)
                        .shadow(color: .black.opacity(0.55), radius: 8, y: 3)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                        .id(bannerCount)
                        .offset(y: -90)
                        .allowsHitTesting(false)
                }
                hud(match)
                    .frame(maxWidth: 560)
                if paused { pauseCard }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Ink.night.ignoresSafeArea())
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            Sound.ambience(0.22)
            wire(play)
            switch Shot.route {
            case "play":
                play.fastForward(seconds: Shot.seconds)
                play.halt(true)
            case "win":
                play.fastForward(seconds: 400)
                finish(play.now)
            default:
                break
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            Sound.silence()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            if outcome == nil, play.now.state == .play { setPaused(true) }
        }
    }

    // MARK: Le geste

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !paused, outcome == nil else { return }
                dragFrom = value.startLocation
                dragTo = value.location
            }
            .onEnded { value in
                dragFrom = nil
                dragTo = nil
                guard !paused, outcome == nil else { return }
                let dx = Double(value.translation.width), dy = Double(value.translation.height)
                let far = hypot(dx, dy)
                if far < 14 {
                    play.send(.jump)
                } else {
                    // Vers le haut de l'écran, c'est vers le but. Plus le doigt glisse loin, plus l'élan est fort.
                    play.send(.swipe(dx: dx / far, dy: -dy / far, power: min(1, (far - 14) / 150)))
                }
            }
    }

    /// Le trait qui suit le doigt pendant qu'il glisse.
    private var trail: some View {
        Canvas { ctx, _ in
            guard let from = dragFrom, let to = dragTo else { return }
            let far = hypot(to.x - from.x, to.y - from.y)
            guard far >= 14 else { return }
            var path = Path()
            path.move(to: from)
            path.addLine(to: to)
            let strength = min(1, (far - 14) / 150)
            ctx.stroke(path, with: .color(Color.white.opacity(0.25 + 0.35 * strength)), style: StrokeStyle(lineWidth: 5 + 7 * strength, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: to.x - 9, y: to.y - 9, width: 18, height: 18)), with: .color(Color.white.opacity(0.8)))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    // MARK: Ce qui s'affiche par-dessus le terrain

    private func hud(_ match: Match) -> some View {
        VStack(spacing: 0) {
            topBar(match)
            Spacer(minLength: 0)
            if let outcome {
                resultCard(outcome)
            } else if match.state == .ready, !paused {
                readyCard
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func topBar(_ match: Match) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                Haptics.tap()
                setPaused(true)
            } label: { RoundIcon(symbol: "pause.fill") }
                .accessibilityLabel(T("Pause", "Pause"))
                .opacity(outcome == nil ? 1 : 0)
            Spacer(minLength: 0)
            if level.duel { scoreboard(match) } else { stopwatch(match) }
            Spacer(minLength: 0)
            Button {
                Haptics.tap()
                restart()
            } label: { RoundIcon(symbol: "arrow.counterclockwise") }
                .accessibilityLabel(T("Recommencer", "Restart"))
                .opacity(outcome == nil ? 1 : 0)
        }
    }

    /// Le tableau d'affichage d'un match : toi, le score, l'équipe d'en face, et les minutes qui passent.
    private func scoreboard(_ match: Match) -> some View {
        let minute = min(90, Int(match.clock / max(1, match.duration) * 90))
        return VStack(spacing: 5) {
            HStack(spacing: 10) {
                Image(systemName: "soccerball")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Ink.chalk)
                Text("\(match.mine)")
                    .font(.round(26, .black))
                    .foregroundStyle(Ink.chalk)
                    .contentTransition(.numericText())
                Text(":")
                    .font(.round(20, .black))
                    .foregroundStyle(Ink.dim)
                Text("\(match.theirs)")
                    .font(.round(26, .black))
                    .foregroundStyle(Ink.chalk)
                    .contentTransition(.numericText())
                jersey(level, size: 20)
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(Capsule().fill(Color.black.opacity(0.45)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
            HStack(spacing: 6) {
                Text("\(minute)'")
                    .font(.round(13, .heavy))
                    .foregroundStyle(Ink.chalk)
                    .monospacedDigit()
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 84, height: 5)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Ink.gold).frame(width: 84 * CGFloat(minute) / 90, height: 5)
                    }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.black.opacity(0.35)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("Toi \(match.mine), \(level.name) \(match.theirs), \(minute)e minute", "You \(match.mine), \(level.name) \(match.theirs), minute \(minute)"))
    }

    /// Le chrono d'un défi, avec les étoiles encore à portée.
    private func stopwatch(_ match: Match) -> some View {
        let within = match.clock <= (level.gold ?? 0) ? 3 : (match.clock <= (level.silver ?? 0) ? 2 : 1)
        return HStack(spacing: 10) {
            Text(clockText(match.clock))
                .font(.round(24, .black))
                .foregroundStyle(Ink.chalk)
                .monospacedDigit()
            Stars(count: within, size: 13)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }

    private var readyCard: some View {
        VStack(spacing: 8) {
            Text(level.name)
                .font(.round(24, .black))
                .foregroundStyle(Ink.chalk)
                .multilineTextAlignment(.center)
            Text(level.tip ?? (level.duel
                 ? T("Marque plus de buts qu'eux avant la 90e minute. Ils essaient de te renvoyer dans ton propre but !",
                     "Score more goals than them before the 90th minute. They try to boot you into your own goal!")
                 : T("File jusqu'au but le plus vite possible.", "Get to the goal as fast as you can.")))
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.dim)
                .multilineTextAlignment(.center)
            HStack(spacing: 14) {
                Label(T("Glisse : rouler", "Swipe: roll"), systemImage: "hand.draw.fill")
                Label(T("Touche : sauter", "Tap: jump"), systemImage: "hand.tap.fill")
            }
            .font(.round(14, .heavy))
            .foregroundStyle(Ink.gold)
            .padding(.top, 2)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .allowsHitTesting(false)
    }

    private func resultCard(_ match: Match) -> some View {
        let won = level.duel ? match.mine > match.theirs : true
        let stars = level.duel ? Level.stars(margin: match.mine - match.theirs) : level.stars(time: match.clock)
        let title = !level.duel ? T("But !", "Goal!")
            : (won ? T("Victoire !", "You win!") : (match.mine == match.theirs ? T("Match nul", "It's a draw") : T("Défaite", "You lose")))
        return VStack(spacing: 10) {
            Text(title)
                .font(.round(30, .black))
                .foregroundStyle(won ? Ink.gold : Ink.chalk)
            if level.duel {
                HStack(spacing: 12) {
                    Image(systemName: "soccerball").font(.system(size: 22, weight: .bold)).foregroundStyle(Ink.chalk)
                    Text("\(match.mine) - \(match.theirs)")
                        .font(.round(40, .black))
                        .foregroundStyle(Ink.chalk)
                    jersey(level, size: 26)
                }
                Text(level.name)
                    .font(.round(15, .semibold))
                    .foregroundStyle(Ink.dim)
            } else {
                Text(clockText(match.clock) + " s")
                    .font(.round(40, .black))
                    .foregroundStyle(Ink.chalk)
                    .monospacedDigit()
            }
            Stars(count: stars, size: 26)
            Group {
                if record, won {
                    Text(T("Nouveau record !", "New best!")).foregroundStyle(Ink.gold)
                } else if level.duel, !won {
                    Text(T("Il faut gagner pour passer au match suivant.", "Win to move on to the next match.")).foregroundStyle(Ink.dim)
                } else if level.duel, match.dodges > 0 {
                    Text(T("\(match.dodges) tacles esquivés de justesse", "\(match.dodges) tackles dodged by a whisker")).foregroundStyle(Ink.dim)
                } else if !level.duel, stars < 3, let gold = level.gold {
                    Text(T("Trois étoiles sous \(clockText(gold)) s", "Three stars under \(clockText(gold)) s")).foregroundStyle(Ink.dim)
                }
            }
            .font(.round(14, .semibold))
            .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    onExit()
                } label: { Image(systemName: "list.bullet").frame(width: 30) }
                    .buttonStyle(PitchButton(filled: false))
                    .accessibilityLabel(T("Menu", "Menu"))
                Button {
                    Haptics.tap()
                    restart()
                } label: {
                    Label(T("Rejouer", "Again"), systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
                }
                .buttonStyle(PitchButton(filled: !(won && onNext != nil)))
                if won, let onNext {
                    Button {
                        Haptics.tap()
                        onNext()
                    } label: {
                        Label(T("Suivant", "Next"), systemImage: "forward.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PitchButton())
                }
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.66)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var pauseCard: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(spacing: 12) {
                Text(T("Pause", "Paused"))
                    .font(.round(28, .black))
                    .foregroundStyle(Ink.chalk)
                Button {
                    Haptics.tap()
                    setPaused(false)
                } label: { Label(T("Reprendre", "Resume"), systemImage: "play.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(PitchButton())
                Button {
                    Haptics.tap()
                    restart()
                } label: { Label(T("Recommencer", "Restart"), systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                    .buttonStyle(PitchButton(filled: false))
                Button {
                    Haptics.tap()
                    onExit()
                } label: { Label(T("Quitter", "Quit"), systemImage: "list.bullet").frame(maxWidth: .infinity) }
                    .buttonStyle(PitchButton(filled: false))
            }
            .padding(20)
            .frame(maxWidth: 320)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Ink.deep))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Ink.line, lineWidth: 1))
            .padding(24)
        }
    }

    // MARK: Déroulement

    private func setPaused(_ on: Bool) {
        paused = on
        play.halt(on)
    }

    private func restart() {
        let fresh = Play(level: level)
        wire(fresh)
        withAnimation(.easeOut(duration: 0.2)) {
            outcome = nil
            banner = nil
        }
        paused = false
        record = false
        play = fresh
    }

    /// Branche les sons, les vibrations et la fin de partie sur une partie.
    private func wire(_ play: Play) {
        // La partie tourne dans la boucle d'affichage : ses signaux reviennent ici sur le fil de l'interface.
        play.onEvents = { [weak play] events, match in
            guard let play, play === self.play else { return }
            for event in events { react(event, match) }
        }
    }

    private func react(_ event: Match.Event, _ match: Match) {
        switch event {
        case .swipe:
            Haptics.push()
            Sound.play(.swoosh, volume: 0.35)
        case .jump:
            Haptics.bump()
            Sound.play(.jump, volume: 0.5)
        case .land, .bump:
            Haptics.bump()
            Sound.play(.bounce, volume: 0.5)
        case .post:
            Haptics.hit()
            Sound.play(.post, volume: 0.8)
        case .boost:
            Sound.play(.boost, volume: 0.6)
        case .kick, .tackle, .caught:
            Haptics.hit()
            Sound.play(.kick, volume: 0.9)
        case .thrown:
            Sound.play(.kick, volume: 0.5)
        case .slide, .dive:
            Sound.play(.slide, volume: 0.5)
        case .dodge:
            Haptics.dodge()
            Sound.play(.dodge, volume: 0.7)
            show(T("Esquive !", "Dodged!"), Ink.chalk)
        case .goal:
            Haptics.success()
            Haptics.buzz()
            Sound.play(.cheer)
            if level.duel {
                show(T("BUT !", "GOAL!"), Ink.gold)
            } else {
                finish(match)
            }
        case .conceded:
            Haptics.failure()
            Sound.play(.groan)
            show(T("But pour eux…", "They score…"), Ink.alert)
        case .kickoff:
            Sound.play(.whistle, volume: 0.6)
        case .whistle:
            Sound.play(.whistle)
            finish(match)
        }
    }

    private func show(_ text: String, _ color: Color) {
        bannerCount += 1
        let mine = bannerCount
        bannerColor = color
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { banner = text }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            if bannerCount == mine {
                withAnimation(.easeOut(duration: 0.25)) { banner = nil }
            }
        }
    }

    private func finish(_ match: Match) {
        guard outcome == nil else { return }
        if level.duel {
            record = scores.record(match: level, mine: match.mine, theirs: match.theirs)
            if match.mine > match.theirs { Haptics.success() } else { Haptics.failure() }
        } else {
            record = scores.record(drill: level, time: match.clock)
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { outcome = match }
    }
}

/// Le maillot d'une équipe : un rond aux couleurs du maillot et du short.
func jersey(_ level: Level, size: CGFloat) -> some View {
    Circle()
        .fill(Color(code: level.kit))
        .frame(width: size, height: size)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(code: level.shorts)).frame(height: size * 0.34)
        }
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5))
        .accessibilityHidden(true)
}
