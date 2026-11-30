import SwiftUI
import UIKit

// MARK: - L'écran de jeu

/// Une partie. Le doigt glisse : le ballon roule dans ce sens. Le doigt touche : le ballon saute.
/// On marque autant de buts que possible ; la partie s'arrête quand le ballon sort du terrain.
struct GameView: View {
    let onExit: () -> Void

    @Environment(Scores.self) private var scores
    @State private var play = Play()
    /// Le stade de cette partie (on en change à chaque partie).
    @State private var stadium = 0
    @State private var round = 0
    @State private var paused = false
    /// Le glissement en cours : d'où il part, où est le doigt.
    @State private var dragFrom: CGPoint?
    @State private var dragTo: CGPoint?
    /// De combien le doigt s'est éloigné de son point de départ pendant ce geste (un doigt qui n'a pas bougé : un saut).
    @State private var dragMoved: CGFloat = 0
    /// Les gestes réussis qui défilent sous le score.
    @State private var feed: [Line] = []
    @State private var lineCount = 0
    /// Le grand mot au milieu de l'écran (« BUT ! »).
    @State private var banner: String?
    @State private var bannerCount = 0
    /// La partie est finie : son état à la sortie du ballon.
    @State private var outcome: Match?
    @State private var record = false

    /// Un geste réussi, affiché un instant.
    private struct Line: Identifiable {
        let id: Int
        let text: String
        let gain: Int
    }

    var body: some View {
        // La partie avance dans la boucle d'affichage 3D ; ici on ne rafraîchit que le score et les cartes.
        TimelineView(.animation(minimumInterval: 1.0 / 20)) { _ in
            let match = play.now
            ZStack {
                PitchScene(play: play, theme: stadium, skin: scores.skin)
                    .id(round * 10 + stadium % 10)
                    .ignoresSafeArea()
                    .accessibilityLabel(T("Le terrain", "The pitch"))
                // Les coins s'assombrissent un peu, comme à travers un objectif.
                RadialGradient(colors: [.clear, .black.opacity(0.34)], center: .center, startRadius: 220, endRadius: 640)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                // Quand on arme une frappe : deux bandes noires, comme au cinéma.
                VStack(spacing: 0) {
                    Color.black.frame(height: match.state == .aim ? 64 : 0)
                    Spacer(minLength: 0)
                    Color.black.frame(height: match.state == .aim ? 64 : 0)
                }
                .ignoresSafeArea()
                .animation(.easeOut(duration: 0.25), value: match.state == .aim)
                .allowsHitTesting(false)
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .gesture(swipe)
                    .accessibilityHidden(true)
                trail
                if let banner {
                    Text(banner)
                        .font(.round(62, .black))
                        .foregroundStyle(Ink.gold)
                        .shadow(color: .black.opacity(0.55), radius: 8, y: 3)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                        .id(bannerCount)
                        .offset(y: -70)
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
            stadium = scores.runs
            UIApplication.shared.isIdleTimerDisabled = true
            Sound.ambience(0.22)
            wire(play)
            switch Shot.route {
            case "play":
                play.fastForward(seconds: Shot.seconds)
                play.halt(true)
            case "aim":
                // La frappe en train d'être armée : le robot amène le ballon dans la surface, et on vise la lucarne.
                play.fastForward(seconds: 90, untilAim: true)
                play.halt(true)
                let ball = play.now
                let corner = (ball.x > 0 ? -1.0 : 1.0) * (Match.goal - 0.9)
                play.pull = (angle: atan2(corner - ball.x, Match.length - ball.y), power: 0.88)
            case "over":
                play.fastForward(seconds: 600, bot: Bot(every: 30, horizon: 70))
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
                dragTo = value.location
                if play.now.state == .aim {
                    // Dans la surface, le doigt qui tire en arrière arme la frappe : la scène montre où elle ira.
                    dragFrom = value.startLocation
                    play.stick = nil
                    play.pull = GameView.strike(value.translation)
                    return
                }
                play.pull = nil
                // Ailleurs, le doigt posé est une manette : on le pousse dans un sens, le ballon roule dans ce sens.
                // Un petit déplacement suffit pour la pleine vitesse, et la manette suit le doigt s'il s'éloigne.
                var from = dragFrom ?? value.startLocation
                var dx = value.location.x - from.x, dy = value.location.y - from.y
                var far = hypot(dx, dy)
                let reach: CGFloat = 30
                if far > reach {
                    from.x += dx * (far - reach) / far
                    from.y += dy * (far - reach) / far
                    dx = value.location.x - from.x
                    dy = value.location.y - from.y
                    far = reach
                }
                dragFrom = from
                dragMoved = max(dragMoved, hypot(value.translation.width, value.translation.height))
                if far > 5 {
                    if play.stick == nil { Haptics.push() }
                    play.stick = (dx: Double(dx / far), dy: Double(-dy / far), power: Double(min(1, (far - 5) / (reach - 5))))
                }
            }
            .onEnded { value in
                let moved = dragMoved
                dragFrom = nil
                dragTo = nil
                dragMoved = 0
                play.stick = nil
                play.pull = nil
                guard !paused, outcome == nil else { return }
                if play.now.state == .aim {
                    if let shot = GameView.strike(value.translation) { play.send(.shoot(angle: shot.angle, power: shot.power)) }
                    return
                }
                // Un doigt qui touche sans glisser : le ballon saute.
                if moved < 12 {
                    play.send(.jump)
                    return
                }
                // Un coup de doigt vif : le ballon part d'un seul élan dans ce sens, d'autant plus fort que le doigt allait vite.
                let fast = hypot(Double(value.velocity.width), Double(value.velocity.height))
                if fast > 260 {
                    play.send(.swipe(dx: Double(value.velocity.width) / fast, dy: -Double(value.velocity.height) / fast,
                                     power: min(1, (fast - 260) / 900)))
                }
            }
    }

    /// La frappe que donne un doigt tiré en arrière, comme un lance-pierre : elle part à l'opposé du doigt,
    /// d'autant plus fort qu'il a tiré loin. Rien si le doigt a à peine bougé.
    private static func strike(_ pull: CGSize) -> (angle: Double, power: Double)? {
        let far = hypot(Double(pull.width), Double(pull.height))
        guard far >= 24 else { return nil }
        // Tirer vers le bas de l'écran, c'est frapper vers le but ; on ne frappe jamais vers l'arrière.
        let forward = max(Double(pull.height), far * 0.35)
        return (atan2(-Double(pull.width), forward), min(1, (far - 24) / 190))
    }

    /// La manette sous le doigt (un rond, et le trait vers le doigt), ou l'élastique de la frappe qu'on arme.
    private var trail: some View {
        Canvas { ctx, _ in
            guard let from = dragFrom, let to = dragTo else { return }
            let far = hypot(to.x - from.x, to.y - from.y)
            guard far >= 5 else { return }
            var path = Path()
            path.move(to: from)
            path.addLine(to: to)
            let strength = min(1, far / 30)
            ctx.stroke(Path(ellipseIn: CGRect(x: from.x - 30, y: from.y - 30, width: 60, height: 60)),
                       with: .color(Color.white.opacity(0.14)), lineWidth: 2)
            ctx.stroke(path, with: .color(Color.white.opacity(0.2 + 0.3 * strength)), style: StrokeStyle(lineWidth: 5 + 5 * strength, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: to.x - 11, y: to.y - 11, width: 22, height: 22)), with: .color(Color.white.opacity(0.75)))
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    // MARK: Ce qui s'affiche par-dessus le terrain

    private func hud(_ match: Match) -> some View {
        VStack(spacing: 0) {
            topBar(match)
            if outcome == nil { tricks }
            Spacer(minLength: 0)
            if let outcome {
                resultCard(outcome)
            } else if match.state == .ready, !paused {
                readyCard
            } else if match.state == .aim, !paused {
                aimCard(match)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    /// En haut : les supporters gagnés, les buts, l'équipe d'en face.
    private func topBar(_ match: Match) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Image(systemName: "person.3.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Ink.gold)
                    Text(fansText(match.fans))
                        .font(.round(26, .black))
                        .foregroundStyle(Ink.chalk)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                HStack(spacing: 6) {
                    Image(systemName: "soccerball")
                        .font(.system(size: 12, weight: .bold))
                    Text(goalsText(match.goals))
                    Circle()
                        .fill(Color(hex: match.team.kit))
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                    Text(match.team.name)
                        .lineLimit(1)
                }
                .font(.round(13, .heavy))
                .foregroundStyle(Ink.chalk.opacity(0.85))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.42)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(T("\(match.fans) supporters, \(match.goals) buts, contre \(match.team.name)",
                                  "\(match.fans) fans, \(match.goals) goals, against \(match.team.name)"))
            Spacer(minLength: 0)
            Button {
                Haptics.tap()
                setPaused(true)
            } label: { RoundIcon(symbol: "pause.fill") }
                .accessibilityLabel(T("Pause", "Pause"))
                .opacity(outcome == nil ? 1 : 0)
        }
    }

    /// Les derniers gestes réussis, sous le score.
    private var tricks: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(feed) { line in
                HStack(spacing: 6) {
                    Text(line.text)
                        .foregroundStyle(Ink.chalk)
                    Text("+" + fansText(line.gain))
                        .foregroundStyle(Ink.gold)
                        .monospacedDigit()
                }
                .font(.round(14, .heavy))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.4)))
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 6)
        .allowsHitTesting(false)
    }

    private var readyCard: some View {
        VStack(spacing: 8) {
            Text(T("Marque tant que tu peux !", "Score while you can!"))
                .font(.round(24, .black))
                .foregroundStyle(Ink.chalk)
                .multilineTextAlignment(.center)
            Text(T("Ils dégagent en touche : rattrape-toi avant la ligne. Si tu sors du terrain, c'est fini. Dans la surface, tu armes ta frappe.",
                   "They boot you into touch: pull back before the line. Leave the pitch and it's over. In the box, you wind up a shot."))
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.dim)
                .multilineTextAlignment(.center)
            HStack(spacing: 14) {
                Label(T("Glisse : rouler", "Drag: roll"), systemImage: "hand.draw.fill")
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

    /// Dans la surface : la consigne de la frappe, et la jauge de sa puissance pendant qu'on l'arme.
    private func aimCard(_ match: Match) -> some View {
        let power = play.pull?.power ?? 0
        // Au-delà de cette force, la frappe passe au-dessus de la barre : la jauge vire au rouge.
        let tooHard = power > 0.92
        return VStack(spacing: 8) {
            Text(T("À toi de frapper !", "Your shot!"))
                .font(.round(22, .black))
                .foregroundStyle(Ink.gold)
            Text(T("Tire le doigt en arrière, vise, relâche.", "Pull your finger back, aim, let go."))
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.chalk)
                .multilineTextAlignment(.center)
            GeometryReader { geo in
                Capsule()
                    .fill(Color.white.opacity(0.2))
                    .overlay(alignment: .leading) {
                        Capsule().fill(tooHard ? Ink.alert : Ink.grass).frame(width: geo.size.width * CGFloat(power))
                    }
            }
            .frame(height: 8)
            .accessibilityLabel(T("Puissance", "Power"))
            .accessibilityValue("\(Int(power * 100)) %")
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Ink.gold.opacity(0.5), lineWidth: 1))
        .padding(.bottom, 58)
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    /// La fin de partie : les supporters gagnés, les buts, et le détail des gestes.
    private func resultCard(_ match: Match) -> some View {
        let done = Trick.allCases.filter { (match.tricks[$0] ?? 0) > 0 && $0 != .goal }
        return VStack(spacing: 10) {
            Text(T("Sortie de terrain !", "Out of play!"))
                .font(.round(20, .heavy))
                .foregroundStyle(Ink.dim)
            HStack(spacing: 10) {
                Image(systemName: "person.3.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Ink.gold)
                Text(fansText(match.fans))
                    .font(.round(46, .black))
                    .foregroundStyle(Ink.chalk)
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            Text(record ? T("Nouveau record de supporters !", "New fan record!") : T("supporters · record \(fansText(scores.best))", "fans · best \(fansText(scores.best))"))
                .font(.round(14, .heavy))
                .foregroundStyle(record ? Ink.gold : Ink.dim)
            HStack(spacing: 8) {
                Image(systemName: "soccerball")
                Text(goalsText(match.goals))
            }
            .font(.round(20, .black))
            .foregroundStyle(Ink.chalk)
            if !done.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 6) {
                    ForEach(done, id: \.self) { trick in
                        HStack(spacing: 4) {
                            Text(trick.name)
                                .foregroundStyle(Ink.chalk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Spacer(minLength: 2)
                            Text("×\(match.tricks[trick] ?? 0)")
                                .foregroundStyle(Ink.grass)
                                .monospacedDigit()
                        }
                        .font(.round(13, .heavy))
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.07)))
                    }
                }
            }
            if let next = scores.nextSkin {
                Text(T("Encore \(fansText(next.fans - scores.total)) supporters pour le ballon « \(next.name) »",
                       "\(fansText(next.fans - scores.total)) more fans for the “\(next.name)” ball"))
                    .font(.round(12, .semibold))
                    .foregroundStyle(Ink.dim)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    onExit()
                } label: { Image(systemName: "house.fill").frame(width: 30) }
                    .buttonStyle(PitchButton(filled: false))
                    .accessibilityLabel(T("Accueil", "Home"))
                ShareLink(item: T("J'ai réuni \(fansText(match.fans)) supporters et marqué \(match.goals) buts dans Lucarne. Le ballon, c'est moi.",
                                  "I won over \(fansText(match.fans)) fans and scored \(match.goals) goals in Lucarne. I am the ball.")) {
                    Image(systemName: "square.and.arrow.up").frame(width: 30)
                }
                .buttonStyle(PitchButton(filled: false))
                .accessibilityLabel(T("Partager", "Share"))
                Button {
                    Haptics.tap()
                    restart()
                } label: {
                    Label(T("Rejouer", "Play again"), systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
                }
                .buttonStyle(PitchButton())
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.7)))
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
                } label: { Label(T("Accueil", "Home"), systemImage: "house.fill").frame(maxWidth: .infinity) }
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

    /// Une nouvelle partie, dans le stade suivant.
    private func restart() {
        let fresh = Play()
        wire(fresh)
        withAnimation(.easeOut(duration: 0.2)) {
            outcome = nil
            banner = nil
            feed = []
        }
        paused = false
        record = false
        stadium = scores.runs
        round += 1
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
        case .land:
            Haptics.bump()
            Sound.play(.bounce, volume: 0.5)
        case .post:
            Haptics.hit()
            Sound.play(.post, volume: 0.8)
        case .kick, .tackle, .caught, .shot:
            Haptics.hit()
            Sound.play(.kick, volume: 0.9)
        case .aim:
            Haptics.dodge()
            Sound.play(.tap)
        case .thrown:
            Sound.play(.kick, volume: 0.5)
        case .slide, .dive:
            Sound.play(.slide, volume: 0.5)
        case .trick(let trick, let gain):
            if trick != .goal {
                Haptics.dodge()
                Sound.play(.dodge, volume: 0.6)
            }
            say(trick.name, gain)
        case .goal:
            Haptics.success()
            Haptics.buzz()
            Sound.play(.cheer)
            shout(T("BUT !", "GOAL!"))
        case .kickoff:
            Sound.play(.whistle, volume: 0.6)
        case .out:
            Haptics.failure()
            Sound.play(.whistle)
            Sound.play(.groan, volume: 0.8)
            finish(match)
        }
    }

    /// Ajoute un geste à la liste qui défile sous le score.
    private func say(_ text: String, _ gain: Int) {
        lineCount += 1
        let mine = lineCount
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            feed.append(Line(id: mine, text: text, gain: gain))
            if feed.count > 4 { feed.removeFirst(feed.count - 4) }
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_700_000_000)
            withAnimation(.easeOut(duration: 0.25)) { feed.removeAll { $0.id == mine } }
        }
    }

    private func shout(_ text: String) {
        bannerCount += 1
        let mine = bannerCount
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { banner = text }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            if bannerCount == mine {
                withAnimation(.easeOut(duration: 0.25)) { banner = nil }
            }
        }
    }

    private func finish(_ match: Match) {
        guard outcome == nil else { return }
        record = scores.record(fans: match.fans, goals: match.goals)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { outcome = match }
    }
}
