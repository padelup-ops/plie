import SwiftUI
import UIKit

// MARK: - Le menu

/// Le menu : derrière, un match joué par le robot ; devant, la coupe, les défis et les ballons à choisir.
struct MenuView: View {
    @Environment(Scores.self) private var scores
    @Environment(Store.self) private var store
    let onPlay: (Level) -> Void
    let onPass: () -> Void

    @State private var tab = Shot.route == "drills" ? 1 : 0
    /// Le match de démonstration qui tourne en fond.
    @State private var demo = Play(level: Levels.cup.count > 5 ? Levels.cup[5] : Levels.cup[0], bot: Bot(every: 18, horizon: 50), loops: true)

    private let columns = [GridItem(.adaptive(minimum: 104, maximum: 190), spacing: 10)]

    var body: some View {
        ZStack {
            PitchScene(play: demo, skin: scores.skin)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            LinearGradient(stops: [.init(color: Ink.night.opacity(0.15), location: 0), .init(color: Ink.night.opacity(0.55), location: 0.2),
                                   .init(color: Ink.night.opacity(0.94), location: 0.46), .init(color: Ink.night, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    header
                    tabs
                    if tab == 0 { cup } else { drills }
                    balls
                    if !store.purchased {
                        Button {
                            Haptics.tap()
                            onPass()
                        } label: {
                            Label(T("Le Pass : tout débloquer", "The Pass: unlock everything"), systemImage: "sparkles")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PitchButton())
                    }
                    Text(T("Glisse le doigt pour rouler, touche l'écran pour sauter. Ce qui est debout se contourne, ce qui est à terre se saute.",
                           "Swipe to roll, tap to jump. Go around whatever stands, jump over whatever lies down."))
                        .font(.round(13, .medium))
                        .foregroundStyle(Ink.dim)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
                .padding(.horizontal, 16)
                .padding(.top, 26)
                .padding(.bottom, 28)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Ink.night.ignoresSafeArea())
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("Lucarne")
                .font(.round(52, .black))
                .foregroundStyle(Ink.chalk)
                .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
            Text(T("Le ballon, c'est toi.", "You are the ball."))
                .font(.round(18, .bold))
                .foregroundStyle(Ink.gold)
                .shadow(color: .black.opacity(0.5), radius: 6, y: 2)
            HStack(spacing: 6) {
                Image(systemName: "star.fill").foregroundStyle(Ink.gold)
                Text("\(scores.totalStars) / \(Levels.maxStars)")
                    .foregroundStyle(Ink.chalk)
                    .monospacedDigit()
            }
            .font(.round(15, .heavy))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.black.opacity(0.4)))
            .padding(.top, 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(T("\(scores.totalStars) étoiles sur \(Levels.maxStars)", "\(scores.totalStars) of \(Levels.maxStars) stars"))
        }
        .padding(.bottom, 70)
    }

    private var tabs: some View {
        HStack(spacing: 8) {
            tabButton(0, T("La coupe", "The cup"), "trophy.fill")
            tabButton(1, T("Les défis", "Drills"), "flag.checkered")
        }
    }

    private func tabButton(_ index: Int, _ title: String, _ symbol: String) -> some View {
        Button {
            Haptics.tap()
            Sound.play(.tap, volume: 0.5)
            withAnimation(.easeInOut(duration: 0.2)) { tab = index }
        } label: {
            Label(title, systemImage: symbol)
                .font(.round(16, .heavy))
                .foregroundStyle(tab == index ? Ink.night : Ink.chalk)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(tab == index ? Ink.gold : Color.white.opacity(0.09)))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.white.opacity(tab == index ? 0.4 : 0.14), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tab == index ? .isSelected : [])
    }

    // MARK: La coupe

    private var cup: some View {
        VStack(spacing: 9) {
            ForEach(Array(Levels.cup.enumerated()), id: \.element.id) { index, team in
                let open = scores.reached(team)
                let paid = !store.allows(team)
                Button {
                    Haptics.tap()
                    Sound.play(.tap, volume: 0.5)
                    if paid { onPass() } else if open { onPlay(team) }
                } label: {
                    HStack(spacing: 12) {
                        Text("\(index + 1)")
                            .font(.round(15, .black))
                            .foregroundStyle(Ink.dim)
                            .frame(width: 22)
                        jersey(team, size: 36)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(team.name)
                                .font(.round(17, .heavy))
                                .foregroundStyle(Ink.chalk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text(caption(team))
                                .font(.round(12, .semibold))
                                .foregroundStyle(Ink.dim)
                        }
                        Spacer(minLength: 4)
                        if paid {
                            Image(systemName: "sparkles").font(.system(size: 17, weight: .bold)).foregroundStyle(Ink.gold)
                        } else if !open {
                            Image(systemName: "lock.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.dim)
                        } else {
                            Stars(count: scores.stars(team), size: 13)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 62)
                    .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Ink.card.opacity(0.92)))
                    .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Ink.line, lineWidth: 1))
                    .opacity(open || paid ? 1 : 0.55)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(team.name)
                .accessibilityValue(paid ? T("Dans le Pass", "In the Pass") : (open ? T("\(scores.stars(team)) étoiles sur 3", "\(scores.stars(team)) of 3 stars") : T("Verrouillé", "Locked")))
            }
        }
    }

    /// Sous le nom d'une équipe : le meilleur score contre elle, ou sa taille.
    private func caption(_ team: Level) -> String {
        if let best = scores.results[team.id] { return T("Meilleur match : \(best)", "Best match: \(best)") }
        let players = team.actors.filter { $0.kind == .player }.count
        return T("\(players) joueurs et un gardien", "\(players) players and a keeper")
    }

    // MARK: Les défis

    private var drills: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(0..<Theme.all.count, id: \.self) { world in
                let list = Levels.drills.filter { $0.world == world }
                if !list.isEmpty {
                    Text(Theme.all[world].name)
                        .font(.round(16, .heavy))
                        .foregroundStyle(Ink.chalk)
                        .padding(.top, world == 0 ? 0 : 4)
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(list) { drill in tile(drill) }
                    }
                }
            }
        }
    }

    private func tile(_ drill: Level) -> some View {
        let open = scores.reached(drill)
        let paid = !store.allows(drill)
        let number = (Levels.drills.firstIndex { $0.id == drill.id } ?? 0) + 1
        return Button {
            Haptics.tap()
            Sound.play(.tap, volume: 0.5)
            if paid { onPass() } else if open { onPlay(drill) }
        } label: {
            VStack(spacing: 5) {
                HStack {
                    Text("\(number)")
                        .font(.round(20, .black))
                        .foregroundStyle(Color(hex: Theme.all[max(0, min(Theme.all.count - 1, drill.world))].grassA))
                    Spacer(minLength: 0)
                    if paid {
                        Image(systemName: "sparkles").font(.system(size: 14, weight: .bold)).foregroundStyle(Ink.gold)
                    } else if !open {
                        Image(systemName: "lock.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Ink.dim)
                    }
                }
                Text(drill.name)
                    .font(.round(13, .heavy))
                    .foregroundStyle(Ink.chalk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .topLeading)
                HStack {
                    Stars(count: scores.stars(drill), size: 11)
                    Spacer(minLength: 0)
                    if let time = scores.times[drill.id] {
                        Text(clockText(time))
                            .font(.round(11, .heavy))
                            .foregroundStyle(Ink.dim)
                            .monospacedDigit()
                    }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Ink.card.opacity(0.92)))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Ink.line, lineWidth: 1))
            .opacity(open || paid ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(drill.name)
        .accessibilityValue(paid ? T("Dans le Pass", "In the Pass") : (open ? T("\(scores.stars(drill)) étoiles sur 3", "\(scores.stars(drill)) of 3 stars") : T("Verrouillé", "Locked")))
    }

    // MARK: Les ballons

    private var balls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(T("Ton ballon", "Your ball"))
                .font(.round(16, .heavy))
                .foregroundStyle(Ink.chalk)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Skins.all) { skin in
                        let owned = scores.owns(skin)
                        let chosen = scores.skin == skin.id
                        Button {
                            Haptics.tap()
                            if owned {
                                Sound.play(.tap, volume: 0.5)
                                scores.pick(skin)
                            }
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    if let picture = UIImage(named: "skin-" + skin.id) {
                                        Image(uiImage: picture)
                                            .resizable()
                                            .scaledToFit()
                                            .saturation(owned ? 1 : 0)
                                            .opacity(owned ? 1 : 0.4)
                                    }
                                    if !owned {
                                        Image(systemName: "lock.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Ink.chalk)
                                    }
                                }
                                .frame(width: 58, height: 58)
                                if owned {
                                    Text(skin.name)
                                        .font(.round(11, .heavy))
                                        .foregroundStyle(chosen ? Ink.gold : Ink.dim)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                } else {
                                    Label("\(skin.stars)", systemImage: "star.fill")
                                        .font(.round(11, .heavy))
                                        .foregroundStyle(Ink.gold)
                                }
                            }
                            .frame(width: 92)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Ink.card.opacity(0.92)))
                            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(chosen ? Ink.gold : Ink.line, lineWidth: chosen ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(skin.name)
                        .accessibilityValue(owned ? (chosen ? T("Choisi", "Selected") : "") : T("\(skin.stars) étoiles pour l'obtenir", "\(skin.stars) stars to unlock"))
                    }
                }
            }
        }
    }
}

// MARK: - La boutique

/// Le Pass : un seul achat, qui ouvre toute la coupe et tous les défis.
struct PaywallView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(Ink.gold)
                    .padding(.top, 26)
                Text(T("Le Pass Lucarne", "The Lucarne Pass"))
                    .font(.round(30, .black))
                    .foregroundStyle(Ink.chalk)
                Text(T("Un seul achat. Tout le jeu, pour toujours.", "One purchase. The whole game, forever."))
                    .font(.round(16, .semibold))
                    .foregroundStyle(Ink.dim)
                    .multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 12) {
                    perk("trophy.fill", T("Les \(Levels.cup.count) équipes de la coupe, jusqu'aux Invaincus", "All \(Levels.cup.count) cup teams, up to The Unbeaten"))
                    perk("flag.checkered", T("Les \(Levels.drills.count) défis, dans les quatre stades", "All \(Levels.drills.count) drills, in all four stadiums"))
                    perk("heart.fill", T("Pas de publicité, pas d'abonnement", "No ads, no subscription"))
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Ink.card))
                Button {
                    Task { await store.buy() }
                } label: {
                    Group {
                        if store.busy {
                            ProgressView().tint(Ink.night)
                        } else if let price = store.price {
                            Text(T("Débloquer pour \(price)", "Unlock for \(price)"))
                        } else {
                            Text(T("Débloquer", "Unlock"))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PitchButton())
                .disabled(store.busy)
                Button(T("Restaurer mes achats", "Restore purchases")) {
                    Task { await store.restore() }
                }
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.dim)
                .disabled(store.busy)
                if let message = store.message {
                    Text(message)
                        .font(.round(14, .semibold))
                        .foregroundStyle(Ink.alert)
                        .multilineTextAlignment(.center)
                }
                Button(T("Plus tard", "Not now")) { dismiss() }
                    .font(.round(15, .semibold))
                    .foregroundStyle(Ink.dim)
                    .padding(.bottom, 20)
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(Ink.deep.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private func perk(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Ink.grass)
                .frame(width: 22)
            Text(text)
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.chalk)
        }
    }
}
