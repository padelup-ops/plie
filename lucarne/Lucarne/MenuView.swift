import SwiftUI
import UIKit

// MARK: - L'accueil

/// L'accueil : derrière, une partie jouée par le robot ; devant, le titre, le record, le bouton Jouer et les ballons.
struct MenuView: View {
    @Environment(Scores.self) private var scores
    let onPlay: () -> Void

    /// La partie de démonstration qui tourne en fond.
    @State private var demo = Play(bot: Bot(every: 20, horizon: 50), loops: true)

    var body: some View {
        ZStack {
            PitchScene(play: demo, theme: scores.runs, skin: scores.skin)
                .id(scores.skin)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            LinearGradient(stops: [.init(color: Ink.night.opacity(0.72), location: 0), .init(color: Ink.night.opacity(0.18), location: 0.3),
                                   .init(color: Ink.night.opacity(0.2), location: 0.5), .init(color: Ink.night.opacity(0.93), location: 0.78),
                                   .init(color: Ink.night, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Spacer(minLength: 12)
                VStack(spacing: 14) {
                    records
                    Button {
                        Haptics.tap()
                        Sound.play(.whistle, volume: 0.5)
                        onPlay()
                    } label: {
                        Text(T("Jouer", "Play"))
                            .font(.round(26, .black))
                            .frame(maxWidth: .infinity, minHeight: 64)
                    }
                    .buttonStyle(PitchButton())
                    balls
                    Text(T("Glisse pour rouler · Touche pour sauter", "Swipe to roll · Tap to jump"))
                        .font(.round(13, .semibold))
                        .foregroundStyle(Ink.dim)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 34)
            .padding(.bottom, 14)
            .frame(maxWidth: 560)
        }
        .background(Ink.night.ignoresSafeArea())
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("Lucarne")
                .font(.round(60, .black))
                .foregroundStyle(Ink.chalk)
                .shadow(color: .black.opacity(0.6), radius: 12, y: 4)
            Text(T("Le ballon, c'est toi.", "You are the ball."))
                .font(.round(20, .heavy))
                .foregroundStyle(Ink.gold)
                .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
            Text(T("Esquive les tacles, file au but, et ne sors jamais du terrain.", "Dodge the tackles, run for goal, and never leave the pitch."))
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.chalk.opacity(0.9))
                .multilineTextAlignment(.center)
                .shadow(color: .black.opacity(0.7), radius: 5, y: 1)
                .padding(.top, 2)
        }
    }

    /// Le record de supporters et de buts.
    private var records: some View {
        HStack(spacing: 10) {
            record("person.3.fill", fansText(scores.best), T("record de supporters", "fan record"))
            record("soccerball", "\(scores.bestGoals)", T("buts en une partie", "goals in one run"))
        }
    }

    private func record(_ symbol: String, _ value: String, _ caption: String) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Ink.gold)
                Text(value)
                    .font(.round(22, .black))
                    .foregroundStyle(Ink.chalk)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text(caption)
                .font(.round(11, .semibold))
                .foregroundStyle(Ink.dim)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Ink.card.opacity(0.9)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Ink.line, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(value + " " + caption)
    }

    // MARK: Les ballons

    private var balls: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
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
                        VStack(spacing: 5) {
                            ZStack {
                                if let picture = UIImage(named: "skin-" + skin.id) {
                                    Image(uiImage: picture)
                                        .resizable()
                                        .scaledToFit()
                                        .saturation(owned ? 1 : 0)
                                        .opacity(owned ? 1 : 0.35)
                                }
                                if !owned {
                                    Image(systemName: "lock.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.chalk)
                                }
                            }
                            .frame(width: 50, height: 50)
                            if owned {
                                Text(skin.name)
                                    .font(.round(10, .heavy))
                                    .foregroundStyle(chosen ? Ink.gold : Ink.dim)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            } else {
                                Label(shortFans(skin.fans), systemImage: "person.3.fill")
                                    .font(.round(10, .heavy))
                                    .foregroundStyle(Ink.gold)
                                    .lineLimit(1)
                            }
                        }
                        .frame(width: 84)
                        .padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Ink.card.opacity(0.9)))
                        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(chosen ? Ink.gold : Ink.line, lineWidth: chosen ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(skin.name)
                    .accessibilityValue(owned ? (chosen ? T("Choisi", "Selected") : "")
                                              : T("\(fansText(skin.fans)) supporters en tout pour l'obtenir", "\(fansText(skin.fans)) fans in total to unlock"))
                }
            }
        }
    }

    /// 15 000 s'écrit « 15 k » sous un ballon verrouillé.
    private func shortFans(_ count: Int) -> String { "\(count / 1000) k" }
}
