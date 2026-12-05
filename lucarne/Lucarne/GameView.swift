import SwiftUI
import UIKit

// MARK: - L'écran de jeu

/// Une partie. Le doigt balaie l'écran : le ballon le suit. Le doigt touche : le ballon saute.
/// On marque autant de buts que possible ; la partie s'arrête quand le ballon sort du terrain.
struct GameView: View {
    /// Le sport de cette partie (le tutoriel n'existe qu'au football).
    var sport = Sport.foot
    /// La partie commence par le tutoriel : on apprend les gestes en jouant, sans adversaire qui bouge.
    var teach = false
    let onExit: () -> Void

    @Environment(Scores.self) private var scores
    @Environment(Shop.self) private var shop
    @Environment(Ads.self) private var ads
    @State private var play = Play()
    /// La carte Lucarne Pro, ouverte depuis la fin de partie.
    @State private var pro = false
    /// L'éclair orange qui couvre l'écran quand une frappe de feu s'écrase dans le but (de 1 à 0).
    @State private var flash = 0.0
    /// Une frappe de feu est en vol (pour savoir quand couper le bruit des flammes).
    @State private var burning = false
    /// Le stade de cette partie (on en change à chaque partie).
    @State private var stadium = 0
    @State private var round = 0
    @State private var paused = false
    /// Ce qui vient de se passer, écrit en grand au-dessus de l'action : les gestes réussis et les faits de jeu.
    @State private var feed: [Line] = []
    @State private var lineCount = 0
    /// Le grand mot au milieu de l'écran (« BUT ! »).
    @State private var banner: String?
    @State private var bannerCount = 0
    /// La partie est finie : son état à la sortie du ballon.
    @State private var outcome: Match?
    @State private var record = false
    /// L'étape du tutoriel en cours : 0 rouler, 1 sauter, 2 aller dans la surface, 3 frapper, 4 c'est fini. Rien : pas de tutoriel.
    @State private var lesson: Int?

    /// Un geste réussi, affiché un instant.
    private struct Line: Identifiable {
        let id: Int
        let text: String
        /// Les points gagnés (0 : un simple fait de jeu, sans points).
        let gain: Int
    }

    var body: some View {
        // La partie avance dans la boucle d'affichage 3D ; ici on ne rafraîchit que le score et les cartes.
        TimelineView(.animation(minimumInterval: 1.0 / 20)) { _ in
            let match = play.now
            ZStack {
                PitchScene(play: play, theme: stadium, skin: scores.skin, sport: sport,
                           goal: scores.goalStyle, outfit: scores.outfit, overhead: scores.overhead)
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
                Pad(handle: touch)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
                Color(hex: 0xFF7A1A)
                    .opacity(flash * 0.42)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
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
                if let lesson, !paused, lesson == 0 || lesson == 1 || (lesson == 3 && match.state == .aim) {
                    Finger(move: lesson)
                        .id(lesson)
                        .offset(y: 110)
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
            // La vitesse du ballon réglée par le joueur, et le tutoriel s'il est demandé.
            // Pour le tournage, c'est le robot qui joue, en vrai et à vitesse normale.
            // (En match, on affronte l'équipe qui suit la dernière battue.)
            let first = Shot.route == "film" ? Play(bot: Bot(every: 10, horizon: 70), pace: scores.pace, sport: sport, rank: opponent)
                                             : Play(pace: scores.pace, calm: teach, sport: sport, rank: opponent)
            if Shot.route == "film" || (Shot.route != nil && Shot.level > 1) { first.stage(level: Shot.level, gauge: Shot.gauge) }
            wire(first)
            play = first
            lesson = teach ? 0 : nil
            switch Shot.route {
            case "play":
                first.fastForward(seconds: Shot.seconds)
                first.halt(true)
            case "aim":
                // La frappe en train d'être armée : le robot amène le ballon dans la surface, et on vise la lucarne.
                first.fastForward(seconds: 90, untilAim: true)
                first.halt(true)
                let ball = first.now
                if sport == .basket {
                    // Au basket : un tir dosé pour retomber dans l'anneau.
                    first.pull = (angle: atan2(-ball.x, Match.hoopY - ball.y), power: (hypot(ball.x, Match.hoopY - ball.y) - 3) / 21)
                } else {
                    let corner = (ball.x > 0 ? -1.0 : 1.0) * (Match.goal - 0.9)
                    first.pull = (angle: atan2(corner - ball.x, Match.length - ball.y), power: 0.88)
                }
            case "over":
                // La fin de partie : le robot joue le temps demandé, puis on arrête là (il ne sort presque jamais de lui-même).
                first.fastForward(seconds: max(20, Shot.seconds), bot: Bot(every: 20, horizon: 60))
                finish(first.now)
            default:
                break
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            Sound.silence()
        }
        .sheet(isPresented: $pro) { ProView() }
        .onReceive(Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()) { _ in
            // Le tutoriel avance quand le joueur a fait ce qu'on lui montre.
            guard let step = lesson else { return }
            let match = play.now
            if step == 0, hypot(match.x, match.y - match.startY) > 7 { teachNext(1) }
            if step < 3, match.state == .aim { teachNext(3) }
        }
        .onReceive(Timer.publish(every: 0.07, on: .main, in: .common).autoconnect()) { _ in
            // Tant que la frappe de feu vole, le téléphone vibre sans arrêt. Quand elle s'arrête (but, poteau, sortie),
            // les flammes se taisent.
            let match = play.now
            if match.blaze, match.state == .play, !paused {
                Haptics.hit()
                burning = true
            } else if burning {
                burning = false
                Sound.stop(.fire)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            if outcome == nil, play.now.state == .play { setPaused(true) }
        }
    }

    // MARK: Le geste

    /// Ce que fait chaque doigt posé sur l'écran. Les doigts sont suivis un par un : pendant qu'un doigt balaie pour
    /// faire rouler le ballon, un autre peut toucher pour le faire sauter. Rend vrai si ce mouvement a poussé le ballon.
    private func touch(_ event: Pad.Event) -> Bool {
        switch event {
        case .move(let from, let to, let lasted, let travel, let far, let first, let spent):
            guard !paused, outcome == nil else { return false }
            if play.now.state == .aim {
                // Dans la surface, le doigt qui tire en arrière arme la frappe : la scène montre où elle ira.
                if first { play.pull = GameView.strike(travel, sport) }
                return false
            }
            play.pull = nil
            // Ailleurs, un coup de doigt fait rouler le ballon : tant que le doigt file d'un trait, chaque mouvement lui
            // donne un élan dans son sens, d'autant plus fort que le doigt va loin. Il part dès les premiers points.
            // Un seul coup par doigt posé : dès qu'il ralentit, s'arrête ou change de sens, il ne compte plus tant
            // qu'il ne s'est pas levé. Les tout premiers points ne comptent pas (c'est peut-être un toucher, pour sauter).
            guard !spent, far >= 16, let push = GameView.sweep(from: from, to: to, lasted: lasted) else { return false }
            play.send(.nudge(dx: push.dx, dy: push.dy))
            return true
        case .end(let travel, let far, let struck, let first, let held, let bend, let run):
            if first { play.pull = nil }
            guard !paused, outcome == nil else { return false }
            let match = play.now
            if match.state == .aim {
                if first, let shot = GameView.strike(travel, sport) { play.send(.shoot(angle: shot.angle, power: shot.power)) }
                return false
            }
            // Un coup de pouce très vif vers le but : c'est une frappe, d'où qu'on soit, sans que le jeu s'arrête.
            if lesson == nil, let shot = GameView.flickShot(travel, lasted: run, bend: bend, in: match) {
                play.send(.shoot(angle: shot.angle, power: shot.power))
                // Un geste courbe donne de l'effet à la frappe.
                if abs(shot.spin) > 2 { play.send(.nudge(dx: shot.spin / 1.2, dy: 0)) }
                return false
            }
            // Un doigt qui touche sans glisser : le ballon saute, même si un autre doigt est en train de le faire rouler.
            // Un toucher donné dans le feu de l'action glisse toujours un peu : bref et court, c'est un saut quand même.
            let short = hypot(Double(travel.width), Double(travel.height)) < 30
            if (!struck && far < 20) || (held < 0.22 && short) { play.send(.jump) }
            return false
        case .cancel(let first):
            if first { play.pull = nil }
            return false
        }
    }

    /// La frappe que donne un grand coup de pouce très vif vers le but : au moins 150 points d'un trait, à plus de
    /// 1 400 points par seconde (comptés depuis que le doigt s'est mis à bouger : s'il s'est posé un instant avant de
    /// partir, ça ne le ralentit pas), et dirigé vers le but ou vers le haut de l'écran. Un geste plus court ou moins
    /// vif fait seulement rouler le ballon. Elle part dans le sens du geste ; s'il vise à peu près le but, elle est
    /// cadrée, plus ou moins à gauche ou à droite selon le geste. Plus le geste est long, plus elle part fort et haut
    /// (trop long, elle passe au-dessus). Un geste courbe lui donne de l'effet. Rien si le ballon ne peut pas être frappé.
    private static func flickShot(_ travel: CGSize, lasted: Double, bend: Double, in match: Match) -> (angle: Double, power: Double, spin: Double)? {
        guard match.state == .play, !match.held, match.aimRest <= 0, match.stun <= 0 else { return nil }
        let side = Double(travel.width), up = -Double(travel.height)
        let far = hypot(side, up)
        guard far >= 150, far / max(0.03, lasted) >= 1400, up >= far * 0.5 else { return nil }
        var angle = atan2(side, up)
        // Au basket, passé le panier (dans le public, derrière lui), le geste vers le haut ne tire pas : on y arme son tir.
        if match.sport == .basket, match.y > Match.hoopY - 1 { return nil }
        if match.sport == .basket {
            // Au basket : vers le panier. Bien visé, le tir retombe près de l'anneau ; la longueur du geste dose la
            // distance (240 points pour tomber juste, plus long c'est trop long, plus court c'est trop court).
            let hoopward = atan2(-match.x, Match.hoopY - match.y)
            let off = angle - hoopward
            guard abs(off) <= 0.79 || abs(angle) <= 0.61 else { return nil }
            if abs(off) <= 0.44 { angle = atan2(off / 0.44 * 1.6 - match.x, Match.hoopY - match.y) }
            let reach = hypot(match.x, Match.hoopY - match.y) * (1 + (far - 240) / 900)
            return (angle, max(0, min(1, (reach - 3) / 21)), max(-Match.curve, min(Match.curve, bend * 40)))
        }
        // Depuis une aile, le but n'est pas droit devant : le geste compte s'il va vers le but (à quarante-cinq degrés
        // près) ou vers le haut de l'écran (à trente-cinq degrés près).
        let goalward = atan2(-match.x, Match.length - match.y)
        let off = angle - goalward
        guard abs(off) <= 0.79 || abs(angle) <= 0.61 else { return nil }
        // L'aide à la visée : à moins de vingt-cinq degrés de l'axe du but, le geste choisit un point entre les poteaux.
        let span = 0.44
        if abs(off) <= span {
            angle = atan2(off / span * (Match.goal - 0.6) - match.x, Match.length - match.y)
        }
        return (angle, max(0.45, min(1, 0.45 + (far - 150) / 300)), max(-Match.curve, min(Match.curve, bend * 40)))
    }

    /// L'élan que donne un mouvement du doigt, en mètres par seconde : un cinquième de mètre par seconde pour chaque
    /// point parcouru (un balayage de cent points lance le ballon à fond). Un doigt qui traîne lentement ne donne
    /// rien : il faut un vrai geste.
    private static func sweep(from: CGPoint, to: CGPoint, lasted: Double) -> (dx: Double, dy: Double)? {
        let dx = Double(to.x - from.x), dy = Double(to.y - from.y)
        let far = hypot(dx, dy)
        guard far > 0.2 else { return nil }
        // La vitesse du doigt, en points par seconde : en dessous de 120 rien, au-dessus de 320 tout.
        let fast = far / max(0.004, lasted)
        let weight = min(1, max(0, (fast - 120) / 200))
        guard weight > 0 else { return nil }
        let push = min(far, 60) * 0.2 * weight
        // Vers le haut de l'écran, c'est vers le but.
        return (dx / far * push, -dy / far * push)
    }

    /// La frappe que donne un doigt tiré en arrière, comme un lance-pierre : elle part à l'opposé du doigt,
    /// d'autant plus fort qu'il a tiré loin. Rien si le doigt a à peine bougé.
    private static func strike(_ pull: CGSize, _ sport: Sport = .foot) -> (angle: Double, power: Double)? {
        let far = hypot(Double(pull.width), Double(pull.height))
        guard far >= 24 else { return nil }
        // Au basket, le tir part à l'opposé du doigt, dans tous les sens : le panier peut être de côté, ou derrière
        // quand on tire depuis le public. La force dose la distance : on garde toute la course du doigt pour les
        // quinze premiers mètres.
        if sport == .basket { return (atan2(-Double(pull.width), Double(pull.height)), min(1, (far - 24) / 190) * 0.6) }
        // Tirer vers le bas de l'écran, c'est frapper vers le but ; on ne frappe jamais vers l'arrière.
        let forward = max(Double(pull.height), far * 0.35)
        return (atan2(-Double(pull.width), forward), min(1, (far - 24) / 190))
    }

    /// En match : le rang de l'équipe à affronter, celle qui suit la dernière battue.
    private var opponent: Int { sport.versus ? scores.bestGoals : 0 }

    /// Le chrono d'un match : « 0:47 ».
    private static func clockText(_ left: Double) -> String {
        let seconds = Int(max(0, left).rounded(.up))
        return "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)"
    }

    /// La pastille d'une équipe : son maillot, et son short en bas.
    private func disc(_ shirt: UInt32, _ shorts: UInt32) -> some View {
        Circle()
            .fill(Color(hex: shirt))
            .frame(width: 22, height: 22)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color(hex: shorts)).frame(height: 8)
            }
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5))
    }

    // MARK: Ce qui s'affiche par-dessus le terrain

    private func hud(_ match: Match) -> some View {
        VStack(spacing: 0) {
            topBar(match)
            if let lesson, !paused {
                lessonCard(lesson)
            } else if outcome == nil {
                tricks
            } else if let moment = play.highlight {
                replayChip(moment)
            }
            Spacer(minLength: 0)
            if let outcome {
                resultCard(outcome)
            } else if lesson == 4, !paused {
                graduateCard
            } else if match.state == .ready, !paused, lesson == nil {
                readyCard
            } else if match.state == .aim, !paused {
                aimCard(match)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    /// En haut : le score du match (tes buts, puis ceux de l'équipe d'en face, qui n'en marque jamais),
    /// le nom de cette équipe, et en petit les points gagnés.
    private func topBar(_ match: Match) -> some View {
        let seconds = Int(match.clock.rounded(.up))
        let spoken: String = match.versus
            ? T("Toi \(match.goals), \(match.team.name) \(match.against). Il reste \(seconds) secondes. \(match.points) points",
                "You \(match.goals), \(match.team.name) \(match.against). \(seconds) seconds left. \(match.points) points")
            : T("Niveau \(match.level). Toi \(match.goals), \(match.team.name) 0, \(match.points) points",
                "Level \(match.level). You \(match.goals), \(match.team.name) 0, \(match.points) points")
        return HStack(alignment: .top, spacing: 10) {
            Color.clear.frame(width: 44, height: 44)
            Spacer(minLength: 0)
            VStack(spacing: 4) {
                HStack(spacing: 12) {
                    if match.versus {
                        // En match : nos couleurs à gauche, les leurs à droite.
                        disc(0xE5343A, 0xF4F4F4)
                    } else {
                        Image(systemName: sport.symbol)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Ink.chalk)
                    }
                    Text("\(sport == .basket ? match.tally : match.goals)")
                        .font(.round(32, .black))
                        .foregroundStyle(Ink.chalk)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("–")
                        .font(.round(24, .black))
                        .foregroundStyle(Ink.dim)
                    Text("\(match.against)")
                        .font(.round(32, .black))
                        .foregroundStyle(Ink.chalk)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    disc(match.team.kit, match.team.shorts)
                }
                .padding(.horizontal, 18)
                .frame(height: 50)
                .background(Capsule().fill(Color.black.opacity(0.5)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                HStack(spacing: 6) {
                    // Le niveau et les points gardent toute leur place ; c'est le nom de l'équipe qui se raccourcit.
                    if match.versus {
                        // En match, le chrono à la place du niveau ; il rougit dans les dix dernières secondes.
                        Label(GameView.clockText(match.clock), systemImage: "timer")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(match.clock <= 10 ? Ink.alert : Ink.gold)
                            .monospacedDigit()
                            .fixedSize()
                    } else {
                        Text(T("Niveau \(match.level)", "Level \(match.level)"))
                            .foregroundStyle(Ink.gold)
                            .fixedSize()
                    }
                    Text("·")
                    Text(match.team.name)
                        .truncationMode(.tail)
                    Text("·")
                    Image(systemName: "star.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Ink.gold)
                    Text(pointsText(match.points))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .fixedSize()
                }
                .lineLimit(1)
                .font(.round(12, .heavy))
                .foregroundStyle(Ink.chalk.opacity(0.9))
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.black.opacity(0.36)))
                if lesson == nil { fireGauge(match.gauge) }
                if lesson == nil, outcome == nil { twistChips(match) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            Spacer(minLength: 0)
            Button {
                Haptics.tap()
                setPaused(true)
            } label: { RoundIcon(symbol: "pause.fill") }
                .accessibilityLabel(T("Pause", "Pause"))
                .opacity(outcome == nil ? 1 : 0)
        }
    }

    // MARK: Le tutoriel

    /// La consigne de l'étape en cours, en haut de l'écran pour laisser le bas au pouce.
    /// Les cinq cartes du tutoriel d'un sport : rouler, sauter, où aller, comment marquer, et le mot de la fin.
    /// (Sans blocage du jeu, la quatrième n'apparaît pas : on passe de la troisième au mot de la fin en marquant.)
    private static func lessons(_ sport: Sport) -> [(String, String)] {
        let roll = (T("Donne un coup de doigt", "Flick your finger"),
                    T("Le ballon part dans le sens de ton geste. Plus le geste est long, plus il va vite. Lève le doigt entre deux coups : un doigt qui reste posé ne fait plus rien.",
                      "The ball goes the way you flick. The longer the flick, the faster it goes. Lift your finger between two flicks: a finger that stays down does nothing more."))
        let known = T("Tu connais tous les gestes.", "You know every move.")
        switch sport {
        case .foot, .match:
            return [roll,
                    (T("Touche l'écran", "Tap the screen"), T("Sans glisser : le ballon saute. C'est comme ça qu'on passe par-dessus un tacle.", "Without dragging: the ball jumps. That's how you clear a sliding tackle.")),
                    (T("File vers le but", "Head for goal"), T("Entre dans la surface, devant le but.", "Roll into the box, in front of the goal.")),
                    (T("Arme ta frappe", "Wind up your shot"), T("Tire le doigt vers l'arrière, vise, puis relâche.", "Pull your finger back, aim, then let go.")),
                    (T("But !", "Goal!"), known)]
        case .basket:
            return [roll,
                    (T("Touche l'écran", "Tap the screen"), T("Sans glisser : le ballon saute. C'est comme ça qu'on passe par-dessus un défenseur qui plonge.", "Without dragging: the ball jumps. That's how you clear a diving defender.")),
                    (T("File vers le panier", "Drive to the hoop"), T("Passe la ligne à trois points, le grand arc autour du panier.", "Get inside the three-point line, the big arc around the hoop.")),
                    (T("Dose ton tir", "Judge your shot"), T("Tire le doigt vers l'arrière : plus tu tires, plus le tir est long. Quand la cible est verte sur l'anneau, relâche.", "Pull your finger back: the further you pull, the longer the shot. When the target turns green on the ring, let go.")),
                    (T("Panier !", "Basket!"), known)]
        }
    }

    private func lessonCard(_ step: Int) -> some View {
        let lines = GameView.lessons(sport)
        let line = lines[max(0, min(lines.count - 1, step))]
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { k in
                    Capsule()
                        .fill(k < step ? Ink.grass : (k == step ? Ink.gold : Color.white.opacity(0.25)))
                        .frame(width: k == step ? 22 : 10, height: 5)
                }
                Spacer(minLength: 0)
                if step < 4 {
                    Button(T("Passer", "Skip")) {
                        Haptics.tap()
                        graduate()
                    }
                    .font(.round(13, .heavy))
                    .foregroundStyle(Ink.dim)
                }
            }
            Text(line.0)
                .font(.round(22, .black))
                .foregroundStyle(Ink.gold)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(line.1)
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.chalk)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.black.opacity(0.62)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Ink.gold.opacity(0.45), lineWidth: 1))
        .padding(.top, 8)
        .animation(.easeOut(duration: 0.2), value: step)
    }

    /// La fin du tutoriel : ce qui change dans une vraie partie, et le bouton pour y aller.
    private var graduateCard: some View {
        VStack(spacing: 10) {
            Text(T("À toi de jouer !", "Your turn!"))
                .font(.round(26, .black))
                .foregroundStyle(Ink.chalk)
            Text(T("En vrai, ils te courent après, taclent, et dégagent. Marque tant que tu peux.",
                   "For real, they chase you, tackle, and clear the ball. Score while you can."))
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.dim)
                .multilineTextAlignment(.center)
            Button {
                Haptics.tap()
                graduate()
            } label: {
                Label(T("Jouer", "Play"), systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(PitchButton())
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// Passe à une étape du tutoriel (jamais en arrière).
    private func teachNext(_ step: Int) {
        guard let now = lesson, step > now else { return }
        Haptics.success()
        Sound.play(.dodge, volume: 0.6)
        withAnimation(.easeOut(duration: 0.25)) { lesson = step }
    }

    /// Le tutoriel est fini (ou passé) : on ne le remontrera plus, et la vraie partie commence.
    private func graduate() {
        scores.learned()
        lesson = nil
        restart()
    }

    /// Pendant le ralenti de fin de partie : quel temps fort on revoit.
    private func replayChip(_ moment: (index: Int, count: Int, trick: Trick, level: Int)) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "play.circle.fill")
                .foregroundStyle(Ink.gold)
            Text(T("Temps forts \(moment.index)/\(moment.count)", "Highlights \(moment.index)/\(moment.count)"))
                .foregroundStyle(Ink.gold)
            Text("·")
            Text(moment.trick.title(in: sport) + (sport.versus ? "" : T(", niveau \(moment.level)", ", level \(moment.level)")))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .font(.round(14, .heavy))
        .foregroundStyle(Ink.chalk)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .overlay(Capsule().strokeBorder(Ink.gold.opacity(0.45), lineWidth: 1))
        .padding(.top, 8)
        .allowsHitTesting(false)
    }

    /// Ce qui vient de se passer, écrit en grand au-dessus de l'action : « Tacle esquivé ! », « Saute-mouton ! »...
    private var tricks: some View {
        VStack(spacing: 2) {
            ForEach(feed) { line in
                HStack(spacing: 8) {
                    Text(line.text)
                        .foregroundStyle(line.gain > 0 ? Ink.chalk : Ink.chalk.opacity(0.85))
                    if line.gain > 0 {
                        Text("+" + pointsText(line.gain))
                            .foregroundStyle(Ink.gold)
                            .monospacedDigit()
                    }
                }
                .font(.round(line.gain > 0 ? 25 : 21, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .shadow(color: .black.opacity(0.75), radius: 5, y: 2)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 14)
        .allowsHitTesting(false)
    }

    /// Le but du jeu, en deux phrases, selon le sport.
    private static func pitch(_ sport: Sport) -> String {
        let after = T(" L'équipe d'en face revient plus nombreuse et plus rapide. Va le plus loin possible. Si tu sors du terrain, c'est fini.",
                      " The other team comes back bigger and faster. Go as far as you can. Leave the field and it's over.")
        switch sport {
        case .foot: return T("Chaque but te fait monter d'un niveau.", "Every goal takes you up a level.") + after
        case .match: return T("Sept contre sept, soixante secondes. Tes coéquipiers, en rouge, font écran, récupèrent les ballons perdus et te relaient vers l'avant ; ceux d'en face te frappent vers ton but. Marque plus qu'eux : une sortie n'arrête plus le jeu.",
                              "Seven a side, sixty seconds. Your teammates, in red, screen for you, win back lost balls and pass you forward; the others kick you at your own goal. Outscore them: going out no longer ends the game.")
        case .basket: return T("Chaque panier te fait monter d'un niveau. Ici, pas de sortie : les panneaux et le public te renvoient. Mais les claques des défenseurs sont de plus en plus fortes : freine le ballon en l'air, sinon il traverse les gradins et c'est fini.",
                               "Every basket takes you up a level. No out of bounds here: the boards and the crowd send you back. But the defenders swat harder and harder: slow the ball down in the air, or it flies out through the stands and it's over.")
        }
    }

    /// Ce qu'il faut savoir en plus, selon le sport.
    private static func tips(_ sport: Sport) -> String {
        switch sport {
        case .foot: return T("Un geste courbe, ou un balayage de côté pendant le vol, donne de l'effet. La jauge de feu rend tes frappes plus fortes ; pleine, c'est la frappe de feu.",
                             "A curved flick, or a sideways sweep during the flight, adds curl. The fire gauge makes your shots stronger; when full, it's the fire shot.")
        case .match: return T("Quand ils te frappent vers ton but, tu réponds encore un peu au doigt : balaie de côté pour sortir du cadre. Gagne pour affronter l'équipe suivante.",
                              "When they kick you at your goal, you still answer the finger a little: sweep sideways to miss the frame. Win to face the next team.")
        case .basket: return T("À l'intérieur de la ligne à trois points, le jeu se fige : dose ton tir pour qu'il retombe dans l'anneau. Le jeu ne s'arrête pas après un panier. Un saut dans le panier, c'est un dunk.",
                               "Inside the three-point line the game freezes: judge your shot so it drops through the ring. Play doesn't stop after a basket. Jump into the hoop for a dunk.")
        }
    }

    /// La jauge de feu : elle se remplit au fil de la partie et des gestes réussis, et rend les frappes plus fortes.
    /// Pleine, elle annonce la frappe de feu.
    /// Les défis du niveau en cours, sous la jauge : leur nom, et pour le vent le sens où il souffle.
    @ViewBuilder
    private func twistChips(_ match: Match) -> some View {
        let twists = match.calm || match.versus ? [] : Twist.at(match.round)
        if !twists.isEmpty {
            HStack(spacing: 6) {
                ForEach(twists, id: \.rawValue) { twist in
                    HStack(spacing: 4) {
                        Image(systemName: twist.symbol)
                            .font(.system(size: 11, weight: .bold))
                        Text(twist.name(in: sport))
                        if twist == .wind || twist == .gale {
                            Image(systemName: match.wind >= 0 ? "arrow.right" : "arrow.left")
                                .font(.system(size: 10, weight: .black))
                        }
                    }
                    .font(.round(11, .heavy))
                    .foregroundStyle(Ink.chalk)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color(hex: 0x2D6CDF).opacity(0.8)))
                }
            }
        }
    }

    /// Annonce les défis du niveau qui commence : leur nom en grand, et ce qu'ils changent.
    private func announce(_ match: Match) {
        let twists = Twist.at(match.goals)
        for twist in twists { say(twist.name(in: sport) + T(" !", "!"), 0) }
        // Un seul défi : on dit aussi ce qu'il change (à deux, les noms suffisent, on les a déjà rencontrés).
        if twists.count == 1 { say(twists[0].hint, 0) }
    }

    private func fireGauge(_ level: Double) -> some View {
        let full = level >= 1
        return HStack(spacing: 6) {
            Image(systemName: "flame.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(full ? Color(hex: 0xFF7A1A) : Ink.gold)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.16))
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: 0xFFD75E), Color(hex: 0xFF7A1A), Color(hex: 0xFF3B1F)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, 96 * min(1, level)))
            }
            .frame(width: 96, height: 7)
            if full {
                Text(T("FEU !", "FIRE!"))
                    .font(.round(12, .black))
                    .foregroundStyle(Color(hex: 0xFF7A1A))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.black.opacity(full ? 0.6 : 0.36)))
        .overlay(Capsule().strokeBorder(Color(hex: 0xFF7A1A).opacity(full ? 0.9 : 0), lineWidth: 1.5))
        .animation(.easeOut(duration: 0.2), value: full)
    }

    private var readyCard: some View {
        VStack(spacing: 8) {
            Text(sport.versus ? T("Bats \(Team.at(opponent).name) !", "Beat \(Team.at(opponent).name)!") : T("Marque tant que tu peux !", "Score while you can!"))
                .font(.round(24, .black))
                .foregroundStyle(Ink.chalk)
                .multilineTextAlignment(.center)
            Text(GameView.pitch(sport))
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.dim)
                .multilineTextAlignment(.center)
            HStack(spacing: 14) {
                Label(T("Coup de doigt : rouler", "Flick: roll"), systemImage: "hand.draw.fill")
                Label(T("Touche : sauter", "Tap: jump"), systemImage: "hand.tap.fill")
            }
            .font(.round(14, .heavy))
            .foregroundStyle(Ink.gold)
            .padding(.top, 2)
            Label(sport == .basket ? T("Grand coup de pouce vif vers le panier : tir", "Long sharp flick at the hoop: shoot")
                                   : T("Grand coup de pouce vif vers le but : frappe", "Long sharp flick at goal: shoot"), systemImage: "scope")
                .font(.round(14, .heavy))
                .foregroundStyle(Ink.gold)
            Text(GameView.tips(sport))
                .font(.round(13, .semibold))
                .foregroundStyle(Ink.dim)
                .multilineTextAlignment(.center)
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
            Text(sport == .basket ? T("À toi de tirer !", "Your shot!") : T("À toi de frapper !", "Your shot!"))
                .font(.round(22, .black))
                .foregroundStyle(Ink.gold)
            Text(sport == .basket ? T("Tire le doigt en arrière : plus tu tires, plus le tir est long. Vise l'anneau, relâche.",
                                      "Pull your finger back: the further you pull, the longer the shot. Aim at the ring, let go.")
                                  : T("Tire le doigt en arrière, vise, relâche.", "Pull your finger back, aim, let go."))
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

    /// La fin de partie : les points, le rang atteint, les buts, et le détail des gestes.
    private func resultCard(_ match: Match) -> some View {
        let done = Trick.allCases.filter { (match.tricks[$0] ?? 0) > 0 && $0 != .goal }
        // En match : gagné ou non, le score des deux équipes, et la suite.
        let won = match.versus && match.goals > match.against
        let tally: String = match.versus ? "\(match.goals) – \(match.against) · " + match.team.name
                                         : goalsText(match.goals, sport) + " · " + T("niveau \(match.level)", "level \(match.level)")
        let next: String = won ? T("Prochain adversaire : \(Team.at(match.rank + 1).name)", "Next opponent: \(Team.at(match.rank + 1).name)")
                               : T("Il faut gagner pour passer à l'équipe suivante.", "Win to move on to the next team.")
        let boast: String = match.versus
            ? T("\(match.goals) – \(match.against) contre \(match.team.name), \(pointsText(match.points)) points dans Lucarne. Le ballon, c'est moi.",
                "\(match.goals) – \(match.against) against \(match.team.name), \(pointsText(match.points)) points in Lucarne. I am the ball.")
            : T("\(pointsText(match.points)) points, \(goalsText(match.goals, sport)), niveau \(match.level) dans Lucarne. Le ballon, c'est moi.",
                "\(pointsText(match.points)) points, \(goalsText(match.goals, sport)), level \(match.level) in Lucarne. I am the ball.")
        return VStack(spacing: 10) {
            Text(GameView.verdict(match))
                .font(.round(20, .heavy))
                .foregroundStyle(won ? Ink.gold : Ink.dim)
            HStack(spacing: 10) {
                Image(systemName: "star.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Ink.gold)
                Text(pointsText(match.points))
                    .font(.round(46, .black))
                    .foregroundStyle(Ink.chalk)
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            Text(Rank.of(match.points).name)
                .font(.round(17, .black))
                .foregroundStyle(Ink.night)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(Capsule().fill(Ink.gold))
            Text(record ? T("Nouveau record !", "New best!") : T("points · record \(pointsText(scores.best))", "points · best \(pointsText(scores.best))"))
                .font(.round(14, .heavy))
                .foregroundStyle(record ? Ink.gold : Ink.dim)
            HStack(spacing: 8) {
                Image(systemName: sport.symbol)
                Text(tally)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .font(.round(20, .black))
            .foregroundStyle(Ink.chalk)
            if match.versus {
                // Gagné : l'équipe suivante attend. Sinon, la revanche.
                Text(next)
                    .font(.round(13, .heavy))
                    .foregroundStyle(Ink.dim)
                    .multilineTextAlignment(.center)
            }
            if !done.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 6) {
                    ForEach(done, id: \.self) { trick in
                        HStack(spacing: 4) {
                            Text(trick.title(in: sport))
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
            if let higher = Rank.after(match.points) {
                Text(T("Encore \(pointsText(higher.from - match.points)) points pour le rang « \(higher.name) »",
                       "\(pointsText(higher.from - match.points)) more points for the “\(higher.name)” rank"))
                    .font(.round(12, .semibold))
                    .foregroundStyle(Ink.dim)
                    .multilineTextAlignment(.center)
            }
            // Les pièces gagnées : une pour cent points, à dépenser au vestiaire.
            Label(T("+\(pointsText(Items.coins(for: match.points))) pièces pour le vestiaire", "+\(pointsText(Items.coins(for: match.points))) coins for the locker room"),
                  systemImage: "centsign.circle.fill")
                .font(.round(13, .heavy))
                .foregroundStyle(Ink.gold)
            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    onExit()
                } label: { Image(systemName: "house.fill").frame(width: 30) }
                    .buttonStyle(PitchButton(filled: false))
                    .accessibilityLabel(T("Accueil", "Home"))
                ShareLink(item: boast) {
                    Image(systemName: "square.and.arrow.up").frame(width: 30)
                }
                .buttonStyle(PitchButton(filled: false))
                .accessibilityLabel(T("Partager", "Share"))
                Button {
                    Haptics.tap()
                    // Entre deux parties, de temps en temps, une publicité (jamais avec Lucarne Pro) : la partie repart après.
                    ads.between(pro: shop.owned) { restart() }
                } label: {
                    Label(won ? T("Match suivant", "Next match") : T("Rejouer", "Play again"),
                          systemImage: won ? "arrow.right" : "arrow.counterclockwise").frame(maxWidth: .infinity)
                }
                .buttonStyle(PitchButton())
            }
            .padding(.top, 4)
            if !shop.owned {
                Button {
                    Haptics.tap()
                    pro = true
                } label: {
                    Label(T("Jouer sans pub : Lucarne Pro", "Play without ads: Lucarne Pro"), systemImage: "star.circle.fill")
                        .font(.round(13, .heavy))
                        .foregroundStyle(Ink.gold)
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// Le mot de la fin : comment la partie s'est terminée (en match : gagné, perdu ou nul).
    private static func verdict(_ match: Match) -> String {
        if match.versus {
            if match.goals > match.against { return T("Victoire !", "You win!") }
            return match.goals == match.against ? T("Match nul", "Draw") : T("Défaite", "Defeat")
        }
        return match.sport == .basket ? T("Claqué hors de la salle !", "Swatted out of the arena!") : T("Sortie de terrain !", "Out of play!")
    }

    private var pauseCard: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(spacing: 12) {
                Text(T("Pause", "Paused"))
                    .font(.round(28, .black))
                    .foregroundStyle(Ink.chalk)
                PaceSlider { pace in play.tune(pace: pace) }
                    .padding(.bottom, 4)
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

    /// Une nouvelle partie, dans le stade suivant (ou le tutoriel, repris au début).
    private func restart() {
        // Le murmure du public, coupé le temps d'une publicité, reprend avec la partie.
        Sound.ambience(0.22)
        let fresh = Play(pace: scores.pace, calm: lesson != nil, sport: sport, rank: opponent)
        if lesson != nil { lesson = 0 }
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
            if lesson == 1 { teachNext(2) }
        case .land:
            Haptics.bump()
            Sound.play(.bounce, volume: 0.5)
        case .post:
            Haptics.hit()
            Sound.play(.post, volume: 0.8)
            if lesson == nil { say(sport == .basket ? T("Rebond !", "Off the boards!") : T("Poteau !", "Off the post!"), 0) }
        case .kick, .tackle, .caught, .shot:
            Haptics.hit()
            Sound.play(.kick, volume: 0.9)
            // Les faits de jeu s'écrivent aussi au-dessus de l'action.
            if lesson == nil {
                switch event {
                case .kick: say(sport == .basket ? T("Claqué !", "Swatted!") : (match.versus ? T("Long ballon !", "Long ball!") : T("Dégagé !", "Cleared!")), 0)
                case .tackle: say(T("Taclé !", "Tackled!"), 0)
                // (En match, il y a deux gardiens : le nôtre est celui de notre moitié de terrain.)
                case .caught: say(sport == .basket ? T("Capté sous le panier !", "Caught under the hoop!")
                                  : (match.versus && match.y < Match.length / 2 ? T("Arrêt de ton gardien !", "Your keeper saves!") : T("Capté par le gardien !", "Caught by the keeper!")), 0)
                default: break
                }
            }
        case .aim:
            Haptics.dodge()
            Sound.play(.tap)
        case .thrown:
            Sound.play(.kick, volume: 0.5)
        case .pass:
            // La passe d'un coéquipier (ses points s'écrivent avec le geste).
            Haptics.bump()
            Sound.play(.kick, volume: 0.6)
        case .strike:
            Haptics.hit()
            Sound.play(.kick, volume: 1)
            say(T("Ils frappent ! Dévie-toi !", "They shoot! Swerve!"), 0)
        case .screen:
            // Un coéquipier met à terre un adversaire qui nous pressait.
            Haptics.bump()
            Sound.play(.slide, volume: 0.5)
            say(T("Écran d'un coéquipier !", "Teammate's screen!"), 0)
        case .recovered:
            // Un coéquipier a repris un ballon perdu (sa relance suit : c'est une passe).
            say(T("Ballon récupéré !", "Ball won back!"), 0)
        case .restart:
            Sound.play(.whistle, volume: 0.4)
            say(T("Remise en jeu", "Restart"), 0)
        case .conceded:
            Haptics.failure()
            Sound.play(.groan, volume: 0.8)
            shout(T("BUT ENCAISSÉ", "GOAL AGAINST"))
        case .whistle:
            // Le coup de sifflet final : gagné ou pas, le match est fini.
            Sound.play(.whistle)
            if match.goals > match.against {
                Haptics.success()
                Sound.play(.cheer)
            } else {
                Haptics.failure()
            }
            finish(match)
        case .slide, .dive:
            Sound.play(.slide, volume: 0.5)
        case .trick(let trick, let gain):
            if trick == .fire {
                // La frappe de feu est au fond des filets : le coup sourd, l'écran qui s'embrase, le téléphone qui vibre.
                Sound.stop(.fire)
                Sound.play(.boom, volume: 1)
                Haptics.buzz()
                flash = 1
                withAnimation(.easeOut(duration: 0.55)) { flash = 0 }
            }
            if trick != .goal {
                Haptics.dodge()
                Sound.play(.dodge, volume: 0.6)
            }
            say(trick.title(in: sport) + T(" !", "!"), gain)
        case .blaze:
            Haptics.buzz()
            Sound.play(.kick, volume: 1)
            Sound.play(.fire, volume: 1)
            shout(T("FRAPPE DE FEU !", "FIRE SHOT!"))
        case .knock:
            Haptics.hit()
            Sound.play(.kick, volume: 1)
            say(T("Renversé !", "Bowled over!"), 0)
        case .curl:
            Haptics.dodge()
            say(T("Quel effet !", "What a curl!"), 0)
        case .crowd:
            Haptics.bump()
            Sound.play(.bounce, volume: 0.7)
            say(T("Dans le public !", "Into the crowd!"), 0)
        case .goal:
            Haptics.success()
            Haptics.buzz()
            Sound.play(.cheer)
            switch sport {
            case .foot, .match: shout(T("BUT !", "GOAL!"))
            case .basket:
                shout(T("PANIER !", "BASKET!"))
                // Au basket le jeu continue : le niveau monte sans engagement.
                if lesson == nil {
                    say(T("Niveau \(match.level)", "Level \(match.level)"), 0)
                    announce(match)
                }
            }
            if lesson != nil { teachNext(4) }
        case .kickoff:
            Sound.play(.whistle, volume: 0.6)
            // Chaque but fait monter d'un niveau : l'équipe d'en face revient plus forte.
            if lesson == nil, match.versus {
                shout(T("Engagement", "Kick-off"))
            } else if lesson == nil {
                shout(T("Niveau \(match.level)", "Level \(match.level)"))
                announce(match)
            }
        case .out:
            Haptics.failure()
            Sound.play(.whistle)
            Sound.play(.groan, volume: 0.8)
            finish(match)
        }
    }

    /// Écrit en grand, au-dessus de l'action, ce qui vient de se passer (avec les points gagnés s'il y en a).
    private func say(_ text: String, _ gain: Int) {
        lineCount += 1
        let mine = lineCount
        withAnimation(.spring(response: 0.28, dampingFraction: 0.6)) {
            feed.append(Line(id: mine, text: text, gain: gain))
            if feed.count > 3 { feed.removeFirst(feed.count - 3) }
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
        guard outcome == nil, lesson == nil else { return }
        // (En match, ce qu'on garde, ce sont les équipes battues : une de plus si on a gagné.)
        record = scores.record(points: match.points, goals: match.versus ? (match.goals > match.against ? match.rank + 1 : 0) : match.goals, in: sport)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { outcome = match }
        // Derrière la carte de fin, le terrain rejoue les temps forts de la partie.
        let done = play
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if done === play, outcome != nil { done.startReplay() }
        }
    }
}

// MARK: - La main qui montre le geste

/// Une main dessinée qui refait en boucle le geste à apprendre : 0 un coup de doigt vers le haut, 1 toucher, 3 tirer vers le bas puis relâcher.
struct Finger: View {
    let move: Int
    @State private var on = false

    var body: some View {
        ZStack {
            // La trace du geste : un trait pour le coup de doigt, un rond pour le toucher.
            if move == 1 {
                Circle()
                    .strokeBorder(Color.white.opacity(on ? 0 : 0.7), lineWidth: 3)
                    .frame(width: on ? 96 : 30, height: on ? 96 : 30)
            } else {
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 8, height: 120)
            }
            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 56, weight: .bold))
                .foregroundStyle(Ink.chalk)
                .shadow(color: .black.opacity(0.6), radius: 8, y: 3)
                .offset(x: 16, y: 26)
                .offset(y: move == 0 ? (on ? -60 : 60) : (move == 3 ? (on ? 60 : -60) : 0))
                .scaleEffect(move == 1 ? (on ? 0.84 : 1.04) : 1)
        }
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(move == 1 ? .easeInOut(duration: 0.5).repeatForever(autoreverses: true)
                                    : (move == 0 ? Animation.easeOut(duration: 0.32).delay(0.55) : Animation.easeInOut(duration: 1.0).delay(0.2)).repeatForever(autoreverses: false)) {
                on = true
            }
        }
    }
}

// MARK: - Les doigts sur l'écran

/// La surface de jeu qui suit chaque doigt séparément (un geste SwiftUI n'en suit qu'un à la fois : avec lui, on ne
/// pouvait pas faire sauter le ballon d'un doigt pendant qu'un autre le faisait rouler).
struct Pad: UIViewRepresentable {
    enum Event {
        /// Un doigt a bougé : d'où à où, en combien de temps, son déplacement depuis qu'il s'est posé, le plus loin
        /// qu'il soit allé de son point de départ, s'il est le premier des doigts posés, et si son coup est fini
        /// (il a déjà poussé le ballon, puis a ralenti ou changé de sens : il ne compte plus avant de s'être levé).
        case move(from: CGPoint, to: CGPoint, lasted: Double, travel: CGSize, far: CGFloat, first: Bool, spent: Bool)
        /// Un doigt s'est levé : son déplacement, le plus loin qu'il soit allé, s'il a poussé le ballon, s'il était
        /// le premier posé, combien de temps il est resté sur l'écran, de combien son geste a tourné (en radians,
        /// vers la droite si positif), et combien de temps a duré son mouvement (sans le temps passé posé avant de partir).
        case end(travel: CGSize, far: CGFloat, struck: Bool, first: Bool, held: Double, bend: Double, run: Double)
        /// Le système a repris la main (appel, geste du système) : ce doigt ne compte plus.
        case cancel(first: Bool)
    }

    /// Rend vrai si le mouvement a poussé le ballon (ce doigt ne fera alors pas sauter en se levant).
    let handle: (Event) -> Bool

    func makeUIView(context: Context) -> PadView {
        let view = PadView()
        view.handle = handle
        return view
    }

    func updateUIView(_ view: PadView, context: Context) { view.handle = handle }
}

final class PadView: UIView {
    var handle: ((Pad.Event) -> Bool)?

    private struct Track {
        let start: CGPoint
        let began: TimeInterval
        var last: CGPoint
        var time: TimeInterval
        var far: CGFloat = 0
        var struck = false
        /// Où était le doigt après ses quarante premiers points : la suite du geste dit s'il a tourné.
        var early: CGPoint?
        /// L'instant où le doigt s'est mis à bouger (il a pu rester posé un moment avant).
        var moved: TimeInterval?
        /// Le sens dans lequel ce doigt a donné son coup au ballon, et si ce coup est fini.
        var heading: CGVector?
        var spent = false
        let order: Int
    }

    private var tracks: [ObjectIdentifier: Track] = [:]
    private var count = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) n'est pas utilisé") }

    /// De combien le geste a tourné entre son début et sa fin (en radians, vers la droite si positif).
    private static func bend(_ track: Track, to spot: CGPoint) -> Double {
        guard let early = track.early, hypot(spot.x - early.x, spot.y - early.y) >= 30 else { return 0 }
        // Les caps sont comptés depuis le haut de l'écran, dans le sens des aiguilles d'une montre.
        let first = atan2(Double(early.x - track.start.x), -Double(early.y - track.start.y))
        let last = atan2(Double(spot.x - early.x), -Double(spot.y - early.y))
        var turn = last - first
        if turn > .pi { turn -= 2 * .pi }
        if turn < -.pi { turn += 2 * .pi }
        return turn
    }

    /// Le doigt posé le premier parmi ceux qui sont encore là (c'est lui qui arme la frappe).
    private func isFirst(_ track: Track) -> Bool { !tracks.values.contains { $0.order < track.order } }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            count += 1
            let spot = touch.location(in: self)
            tracks[ObjectIdentifier(touch)] = Track(start: spot, began: touch.timestamp, last: spot, time: touch.timestamp, order: count)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let key = ObjectIdentifier(touch)
            guard var track = tracks[key] else { continue }
            let spot = touch.location(in: self)
            track.far = max(track.far, hypot(spot.x - track.start.x, spot.y - track.start.y))
            if track.early == nil, track.far >= 40 { track.early = spot }
            // Le mouvement commence à l'image d'avant celle où le doigt a quitté sa place.
            if track.moved == nil, track.far >= 6 { track.moved = track.time }
            // Un seul coup par doigt posé : une fois le ballon poussé, le coup dure tant que le doigt file dans le même
            // sens. Dès qu'il ralentit, s'arrête ou tourne, c'est fini jusqu'à ce qu'il se lève.
            let dx = spot.x - track.last.x, dy = spot.y - track.last.y
            let step = hypot(dx, dy), lasted = touch.timestamp - track.time
            if let heading = track.heading, !track.spent, step > 0.2 {
                let fast = Double(step) / max(0.004, lasted)
                if fast < 110 || (dx * heading.dx + dy * heading.dy) / step < 0.5 { track.spent = true }
            }
            let travel = CGSize(width: spot.x - track.start.x, height: spot.y - track.start.y)
            let hit = handle?(.move(from: track.last, to: spot, lasted: lasted, travel: travel,
                                    far: track.far, first: isFirst(track), spent: track.spent)) ?? false
            if hit, track.heading == nil {
                let whole = max(1, hypot(travel.width, travel.height))
                track.heading = CGVector(dx: travel.width / whole, dy: travel.height / whole)
            }
            track.struck = track.struck || hit
            track.last = spot
            track.time = touch.timestamp
            tracks[key] = track
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let key = ObjectIdentifier(touch)
            guard let track = tracks[key] else { continue }
            let spot = touch.location(in: self)
            let first = isFirst(track)
            tracks[key] = nil
            _ = handle?(.end(travel: CGSize(width: spot.x - track.start.x, height: spot.y - track.start.y),
                             far: max(track.far, hypot(spot.x - track.start.x, spot.y - track.start.y)), struck: track.struck, first: first,
                             held: touch.timestamp - track.began, bend: PadView.bend(track, to: spot),
                             run: touch.timestamp - (track.moved ?? track.began)))
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let key = ObjectIdentifier(touch)
            guard let track = tracks[key] else { continue }
            let first = isFirst(track)
            tracks[key] = nil
            _ = handle?(.cancel(first: first))
        }
    }
}
