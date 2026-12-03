import SwiftUI
import UIKit

// MARK: - L'accueil

/// L'accueil : derrière, une partie jouée par le robot ; devant, le titre, le record, le bouton Jouer et les ballons.
struct MenuView: View {
    @Environment(Scores.self) private var scores
    @Environment(Shop.self) private var shop
    let onPlay: () -> Void
    /// Revoir le tutoriel.
    let onLearn: () -> Void
    @State private var settings = false
    /// La carte Lucarne Pro (ouverte d'emblée pour sa capture d'écran).
    @State private var pro = Shot.route == "pro"

    /// La partie de démonstration qui tourne en fond.
    @State private var demo = Play(bot: Bot(every: 18, horizon: 70), loops: true)

    var body: some View {
        ZStack {
            PitchScene(play: demo, theme: scores.runs, skin: scores.skin, sport: scores.sport)
                .id(scores.skin + scores.sport.rawValue)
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
                    if Sport.offered.count > 1 { sports }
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
                    HStack(spacing: 10) {
                        Button {
                            Haptics.tap()
                            onLearn()
                        } label: {
                            Label(T("Comment jouer", "How to play"), systemImage: "hand.draw.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PitchButton(filled: false))
                        Button {
                            Haptics.tap()
                            settings = true
                        } label: {
                            Label(T("Réglages", "Settings"), systemImage: "slider.horizontal.3").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PitchButton(filled: false))
                    }
                    if !shop.owned {
                        Button {
                            Haptics.tap()
                            pro = true
                        } label: {
                            Label(T("Lucarne Pro · jouer sans pub", "Lucarne Pro · play without ads"), systemImage: "star.circle.fill")
                                .font(.round(15, .heavy))
                                .foregroundStyle(Ink.gold)
                                .frame(maxWidth: .infinity, minHeight: 34)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 34)
            .padding(.bottom, 14)
            .frame(maxWidth: 560)
        }
        .background(Ink.night.ignoresSafeArea())
        .sheet(isPresented: $settings) {
            SettingsView(onLearn: {
                settings = false
                onLearn()
            })
        }
        .sheet(isPresented: $pro) { ProView() }
        .onAppear {
            // La partie de démonstration joue le sport choisi la dernière fois.
            if demo.now.sport != scores.sport { demo = Play(bot: Bot(every: 18, horizon: 70), loops: true, sport: scores.sport) }
        }
        .task { await shop.start() }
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
            Text(MenuView.motto(scores.sport))
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.chalk.opacity(0.9))
                .multilineTextAlignment(.center)
                .shadow(color: .black.opacity(0.7), radius: 5, y: 1)
                .padding(.top, 2)
        }
    }

    /// La phrase d'accroche du sport choisi.
    private static func motto(_ sport: Sport) -> String {
        switch sport {
        case .foot: return T("Esquive les tacles, file au but, et ne sors jamais du terrain.", "Dodge the tackles, run for goal, and never leave the pitch.")
        case .basket: return T("Esquive les défenseurs, file au panier, et ne sors jamais du terrain.", "Dodge the defenders, drive to the hoop, and never leave the court.")
        case .gridiron: return T("Esquive les plaquages, fonce dans l'en-but, et ne sors jamais du terrain.", "Dodge the tackles, charge into the end zone, and never leave the field.")
        case .tennis, .pickle: return T("Saute le filet, passe les raquettes, et ne sors jamais du court.", "Jump the net, get past the rackets, and never leave the court.")
        }
    }

    /// Le choix du sport : le même ballon à diriger, une autre cible et un autre décor.
    private var sports: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Sport.offered) { sport in
                    let chosen = scores.sport == sport
                    Button {
                        guard !chosen else { return }
                        Haptics.tap()
                        Sound.play(.tap, volume: 0.5)
                        scores.choose(sport)
                        // La partie de démonstration change de sport avec lui.
                        demo = Play(bot: Bot(every: 18, horizon: 70), loops: true, sport: sport)
                    } label: {
                        Label(sport.name, systemImage: sport.symbol)
                            .font(.round(15, .heavy))
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(chosen ? Ink.night : Ink.chalk)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(chosen ? AnyShapeStyle(Ink.gold) : AnyShapeStyle(Ink.card.opacity(0.9))))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(chosen ? Color.clear : Ink.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(sport.name)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }
    }

    /// Le record de points (avec son rang) et le meilleur niveau atteint.
    private var records: some View {
        HStack(spacing: 10) {
            record("star.fill", pointsText(scores.best), T("record · ", "best · ") + Rank.of(scores.best).name)
            record("flag.checkered", "\(scores.bestGoals + 1)", T("meilleur niveau atteint", "best level reached"))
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
                                Label(shortPoints(skin.cost), systemImage: "star.fill")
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
                                              : T("\(pointsText(skin.cost)) points en tout pour l'obtenir", "\(pointsText(skin.cost)) points in total to unlock"))
                }
            }
        }
    }

    /// 15 000 s'écrit « 15 k » sous un ballon verrouillé.
    private func shortPoints(_ count: Int) -> String { "\(count / 1000) k" }
}

// MARK: - Les réglages

/// Les réglages : la vitesse du ballon, le tutoriel à revoir, Lucarne Pro et les choix de publicité.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Shop.self) private var shop
    @Environment(Ads.self) private var ads
    let onLearn: () -> Void
    @State private var pro = false
    @State private var copied = false

    /// En version d'essai seulement : l'identifiant publicitaire de l'appareil, à copier dans AdMob (« Appareils de test »)
    /// pour que les essais ne comptent pas comme de vraies publicités.
    private var testDevice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(T("Appareil de test AdMob (version d'essai)", "AdMob test device (trial build)"))
                .font(.round(13, .heavy))
                .foregroundStyle(Ink.gold)
            if let id = Ads.deviceID {
                Text(id)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Ink.chalk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .textSelection(.enabled)
                Button {
                    Haptics.tap()
                    UIPasteboard.general.string = id
                    copied = true
                } label: {
                    Label(copied ? T("Copié", "Copied") : T("Copier l'identifiant", "Copy the identifier"),
                          systemImage: copied ? "checkmark" : "doc.on.doc").frame(maxWidth: .infinity)
                }
                .buttonStyle(PitchButton(filled: false))
            } else {
                Text(T("Pour l'afficher, autorise le suivi pour Lucarne : Réglages de l'iPhone > Confidentialité et sécurité > Suivi.",
                       "To show it, allow tracking for Lucarne: iPhone Settings > Privacy & Security > Tracking."))
                    .font(.round(13, .semibold))
                    .foregroundStyle(Ink.dim)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Ink.card))
    }

    var body: some View {
        VStack(spacing: 18) {
            Text(T("Réglages", "Settings"))
                .font(.round(26, .black))
                .foregroundStyle(Ink.chalk)
                .padding(.top, 22)
            VStack(alignment: .leading, spacing: 10) {
                PaceSlider()
                Text(T("Règle à quelle vitesse le ballon répond à ton doigt et jusqu'où il accélère. Les adversaires, eux, ne changent pas.",
                       "Sets how fast the ball answers your finger and how far it speeds up. The opponents stay the same."))
                    .font(.round(13, .semibold))
                    .foregroundStyle(Ink.dim)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Ink.card))
            Button {
                Haptics.tap()
                onLearn()
            } label: {
                Label(T("Revoir le tutoriel", "Replay the tutorial"), systemImage: "hand.draw.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(PitchButton(filled: false))
            Button {
                Haptics.tap()
                pro = true
            } label: {
                Label(shop.owned ? T("Lucarne Pro · activé", "Lucarne Pro · active") : T("Lucarne Pro · sans pub", "Lucarne Pro · no ads"),
                      systemImage: shop.owned ? "checkmark.seal.fill" : "star.circle.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(PitchButton(filled: false))
            if ads.hasChoices && !shop.owned {
                // Là où la loi le demande, le joueur peut revenir sur ce qu'il a accepté pour les publicités.
                Button {
                    Haptics.tap()
                    ads.showChoices()
                } label: {
                    Label(T("Mes choix de publicité", "Ad privacy choices"), systemImage: "hand.raised.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(PitchButton(filled: false))
            }
            if Ads.trial { testDevice }
            Button {
                dismiss()
            } label: {
                Text(T("Terminé", "Done")).frame(maxWidth: .infinity)
            }
            .buttonStyle(PitchButton())
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .background(Ink.deep.ignoresSafeArea())
        .presentationDetents([.large])
        .sheet(isPresented: $pro) { ProView() }
    }
}
