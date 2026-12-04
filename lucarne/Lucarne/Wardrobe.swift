import SwiftUI
import UIKit

// MARK: - Le vestiaire

/// Le vestiaire : on y dépense les pièces gagnées à chaque partie. Trois rayons : les ballons, les buts, et les
/// tenues que porte le ballon. Toucher un article qu'on a le met ; toucher un article qu'on n'a pas l'achète et le met.
struct WardrobeView: View {
    @Environment(Scores.self) private var scores
    @Environment(\.dismiss) private var dismiss
    /// L'article qu'on vient de vouloir sans avoir assez de pièces : il le dit un instant.
    @State private var lacking: String?

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text(T("Vestiaire", "Locker room"))
                    .font(.round(26, .black))
                    .foregroundStyle(Ink.chalk)
                Label(T("\(pointsText(scores.coins)) pièces", "\(pointsText(scores.coins)) coins"), systemImage: "centsign.circle.fill")
                    .font(.round(18, .heavy))
                    .foregroundStyle(Ink.gold)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .padding(.top, 22)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    shelf(T("Ballons", "Balls"), Items.balls)
                    shelf(T("Buts (au football)", "Goals (football)"), Items.goals)
                    shelf(T("Tenues du ballon", "Outfits for the ball"), Items.outfits)
                    Text(T("Chaque partie rapporte des pièces : une pour cent points. Plus tu vas loin, plus tu en gagnes.",
                           "Every run earns coins: one per hundred points. The further you go, the more you earn."))
                        .font(.round(13, .semibold))
                        .foregroundStyle(Ink.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button {
                dismiss()
            } label: {
                Text(T("Terminé", "Done")).frame(maxWidth: .infinity)
            }
            .buttonStyle(PitchButton())
            .padding(.bottom, 10)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(Ink.deep.ignoresSafeArea())
        .presentationDetents([.large])
    }

    /// Un rayon : son nom, et ses articles côte à côte.
    private func shelf(_ title: String, _ items: [Item]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.round(15, .heavy))
                .foregroundStyle(Ink.chalk)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    ForEach(items) { item in tile(item) }
                }
            }
        }
    }

    private func tile(_ item: Item) -> some View {
        let owned = scores.owns(item)
        let worn = scores.wears(item)
        let short = lacking == item.id
        return Button {
            Haptics.tap()
            if scores.take(item) {
                Sound.play(owned ? .tap : .dodge, volume: 0.5)
                lacking = nil
            } else {
                Haptics.failure()
                lacking = item.id
            }
        } label: {
            VStack(spacing: 5) {
                picture(item)
                    .frame(width: 52, height: 52)
                    .opacity(owned ? 1 : 0.6)
                Text(item.name)
                    .font(.round(10, .heavy))
                    .foregroundStyle(worn ? Ink.gold : Ink.chalk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if owned {
                    Text(worn ? T("Choisi", "Selected") : T("À toi", "Yours"))
                        .font(.round(10, .heavy))
                        .foregroundStyle(worn ? Ink.gold : Ink.dim)
                } else if short {
                    Text(T("Encore \(pointsText(item.price - scores.coins))", "\(pointsText(item.price - scores.coins)) more"))
                        .font(.round(10, .heavy))
                        .foregroundStyle(Ink.alert)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Label(pointsText(item.price), systemImage: "centsign.circle.fill")
                        .font(.round(10, .heavy))
                        .foregroundStyle(scores.coins >= item.price ? Ink.gold : Ink.dim)
                        .lineLimit(1)
                }
            }
            .frame(width: 92)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Ink.card))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(worn ? Ink.gold : Ink.line, lineWidth: worn ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.name)
        .accessibilityValue(owned ? (worn ? T("Choisi", "Selected") : T("À toi", "Yours")) : T("\(item.price) pièces", "\(item.price) coins"))
    }

    /// L'image d'un article : la photo du ballon, le but dessiné dans ses couleurs, ou la tenue en dessin.
    @ViewBuilder
    private func picture(_ item: Item) -> some View {
        switch item.kind {
        case .ball:
            if let image = UIImage(named: "skin-" + item.code) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Circle().fill(Ink.chalk)
            }
        case .goal:
            let look = GoalLook.of(item.code)
            ZStack {
                GoalMark()
                    .fill(Color(hex: look.net).opacity(0.28))
                GoalMark()
                    .stroke(Color(hex: look.post), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            .padding(6)
        case .outfit:
            Text(WardrobeView.sign(item.code))
                .font(.system(size: 34))
        }
    }

    /// Le dessin d'une tenue.
    private static func sign(_ code: String) -> String {
        switch code {
        case "cap": return "🧢"
        case "shades": return "🕶️"
        case "hat": return "🎩"
        case "crown": return "👑"
        default: return "⚽️"
        }
    }
}

/// Un but vu de face : deux poteaux et la barre.
struct GoalMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.25))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.25))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return path
    }
}

/// Les couleurs d'un but : ses poteaux, ses filets, et s'il luit.
struct GoalLook {
    let post: UInt32
    let net: UInt32
    let glows: Bool

    static func of(_ code: String) -> GoalLook {
        switch code {
        case "night": return GoalLook(post: 0x20242C, net: 0x9AA3B2, glows: false)
        case "gold": return GoalLook(post: 0xE0B43A, net: 0xFFE9A8, glows: false)
        case "neon": return GoalLook(post: 0x39FF88, net: 0x9DFFC6, glows: true)
        case "fire": return GoalLook(post: 0xFF5A1F, net: 0xFFB36B, glows: true)
        default: return GoalLook(post: 0xF5F5F5, net: 0xFFFFFF, glows: false)
        }
    }
}
