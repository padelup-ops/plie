import SwiftUI

private let lumen = Color(red: 1.0, green: 0.824, blue: 0.247)
private let ink = Color(red: 0.043, green: 0.051, blue: 0.071)
private let danger = Color(red: 1.0, green: 0.353, blue: 0.29)

// Les mêmes couleurs que le radar du téléphone : drone, chenille, essaim, boss, tir, orbe de soin.
private let kinds: [Color] = [
    Color(red: 0.298, green: 0.788, blue: 1.0),
    Color(red: 0.714, green: 1.0, blue: 0.353),
    Color(red: 1.0, green: 0.616, blue: 0.247),
    danger,
    Color(red: 1.0, green: 0.478, blue: 0.247),
    Color(red: 0.427, green: 1.0, blue: 0.604)
]

// Deux phrases, dans les neuf langues du jeu.
private enum Words {
    static let wait = [
        "fr": "Lance une partie sur ton iPhone", "en": "Start a game on your iPhone",
        "es": "Empieza una partida en tu iPhone", "de": "Starte ein Spiel auf deinem iPhone",
        "ru": "Начните игру на iPhone", "ar": "ابدأ مباراة على iPhone",
        "ja": "iPhoneでゲームを開始", "zh": "在 iPhone 上开始游戏", "ko": "iPhone에서 게임을 시작하세요"
    ]
    static let lost = [
        "fr": "Signal perdu", "en": "Signal lost", "es": "Señal perdida", "de": "Signal verloren",
        "ru": "Сигнал потерян", "ar": "انقطعت الإشارة", "ja": "信号が途切れました", "zh": "信号中断", "ko": "신호 끊김"
    ]

    static func pick(_ table: [String: String]) -> String {
        let code = String((Locale.preferredLanguages.first ?? "en").prefix(2))
        return table[code] ?? table["en"] ?? ""
    }
}

struct RadarScreen: View {
    @EnvironmentObject var link: PhoneLink

    var body: some View {
        ZStack {
            ink.ignoresSafeArea()
            if link.state.playing {
                RadarView(state: link.state)
                    .opacity(link.live ? 1 : 0.3)
                if !link.live {
                    VStack(spacing: 4) {
                        Image(systemName: "iphone.slash")
                            .font(.system(size: 24, weight: .bold))
                        Text(Words.pick(Words.lost))
                            .font(.system(size: 13, weight: .semibold))
                            .multilineTextAlignment(.center)
                    }
                    .foregroundColor(.white)
                }
            } else {
                WaitingView()
            }
        }
    }
}

// Écran d'attente : le viseur de l'app, et quoi faire.
struct WaitingView: View {
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(Color.white, lineWidth: 5).frame(width: 46, height: 46)
                Image(systemName: "bolt.fill")
                    .font(.system(size: 22, weight: .black))
                    .foregroundColor(lumen)
            }
            Text(Words.pick(Words.wait))
                .font(.system(size: 14, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundColor(.white)
                .padding(.horizontal, 8)
        }
    }
}

// Le radar : le haut, c'est là où regarde le téléphone.
struct RadarView: View {
    let state: RadarState

    private var clock: String {
        let s = max(0, state.t)
        return "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)"
    }

    var body: some View {
        ZStack {
            Canvas { context, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) / 2 - 7
                let disc = CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: disc), with: .color(Color.white.opacity(0.06)))
                context.stroke(Path(ellipseIn: disc), with: .color(Color.white.opacity(0.25)), lineWidth: 1)
                let inner = radius * 0.55
                context.stroke(Path(ellipseIn: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2)),
                               with: .color(Color.white.opacity(0.18)), lineWidth: 1)

                // cône de vision
                var cone = Path()
                cone.move(to: c)
                cone.addArc(center: c, radius: radius, startAngle: Angle(radians: -Double.pi / 2 - 0.5),
                            endAngle: Angle(radians: -Double.pi / 2 + 0.5), clockwise: false)
                cone.closeSubpath()
                context.fill(cone, with: .color(lumen.opacity(0.18)))

                // les ennemis
                for p in state.b where p.count >= 3 {
                    let angle = CGFloat(p[0]) * CGFloat.pi / 180
                    let reach = CGFloat(max(0, min(100, p[1]))) / 100 * (radius - 6)
                    let x = c.x + sin(angle) * reach
                    let y = c.y - cos(angle) * reach
                    let kind = max(0, min(kinds.count - 1, p[2]))
                    let dot: CGFloat = kind == 3 ? 6 : (kind == 2 || kind == 4 ? 2.5 : 4)
                    context.fill(Path(ellipseIn: CGRect(x: x - dot, y: y - dot, width: dot * 2, height: dot * 2)), with: .color(kinds[kind]))
                    if p.count >= 4 && p[3] == 1 {
                        let ring = dot + 3
                        context.stroke(Path(ellipseIn: CGRect(x: x - ring, y: y - ring, width: ring * 2, height: ring * 2)),
                                       with: .color(danger), lineWidth: 1.5)
                    }
                }

                // le joueur, au centre
                var me = Path()
                me.move(to: CGPoint(x: c.x, y: c.y - 7))
                me.addLine(to: CGPoint(x: c.x + 5, y: c.y + 5))
                me.addLine(to: CGPoint(x: c.x - 5, y: c.y + 5))
                me.closeSubpath()
                context.fill(me, with: .color(lumen))

                // la vie : un arc autour du radar
                let share = Double(max(0, min(100, state.hp))) / 100
                if share > 0 {
                    var life = Path()
                    life.addArc(center: c, radius: radius + 4, startAngle: Angle(degrees: -90),
                                endAngle: Angle(degrees: -90 + 360 * share), clockwise: false)
                    let tone = share > 0.5 ? Color.green : (share > 0.25 ? lumen : danger)
                    context.stroke(life, with: .color(tone), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                }
            }
            // Le radar monte dans la bande de l'heure (elle est dans le coin, le cercle n'y touche pas) et s'arrête
            // au-dessus de la ligne du score : vérifié sur les captures du simulateur, grande et petite montre.
            .padding(.top, -18)
            .padding(.bottom, 26)

            // en bas : le temps (ou la vague) à gauche, le score à droite
            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    if state.t >= 0 {
                        Text(clock)
                            .foregroundColor(state.t <= 10 ? danger : .white)
                    } else if !state.l.isEmpty {
                        Text("#" + state.l)
                            .foregroundColor(.white)
                    }
                    Spacer()
                    Text(state.sc)
                        .foregroundColor(lumen)
                }
                .font(.system(size: 17, weight: .heavy, design: .rounded).monospacedDigit())
                // l'écran a des coins arrondis : au ras des bords, le premier chiffre serait rogné
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }

            if state.a == 0 {
                Image(systemName: "bolt.slash.fill")
                    .font(.system(size: 34, weight: .black))
                    .foregroundColor(danger)
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }
}
