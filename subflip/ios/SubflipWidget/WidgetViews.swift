// Ce que le widget dessine : ce qui reste à payer ce mois-ci et les prochains paiements.
//
// Rien ici ne dépend de l'écran d'accueil de l'iPhone : les mêmes vues se dessinent sur un Mac
// (tools/widget_render.swift), ce qui permet de les regarder sans téléphone.

import SwiftUI
import WidgetKit
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Vrai si le téléphone est en français : les rares textes que la fiche de l'app ne porte pas suivent sa langue.
let french = Locale.preferredLanguages.first?.hasPrefix("fr") ?? false

enum WidgetShape {
    case small
    case medium
}

/// Le fond du widget : blanc, ou gris très sombre quand le téléphone est en sombre.
func widgetPaper(_ scheme: ColorScheme) -> Color {
    scheme == .dark ? Color(red: 0.11, green: 0.11, blue: 0.118) : Color.white
}

/// Les dessins des services, livrés avec le widget dans le dossier « tiles ».
enum Tiles {
    static var directory: URL? = Bundle.main.resourceURL?.appendingPathComponent("tiles", isDirectory: true)

    static func image(_ service: String) -> Image? {
        guard let directory = Tiles.directory else { return nil }
        let path = directory.appendingPathComponent(service + ".png").path
        #if canImport(UIKit)
        guard let image = UIImage(contentsOfFile: path) else { return nil }
        return Image(uiImage: image)
        #else
        guard let image = NSImage(contentsOfFile: path) else { return nil }
        return Image(nsImage: image)
        #endif
    }
}

extension Color {
    /// Une couleur écrite « #rrggbb ».
    init(hex: String) {
        let value = UInt64(hex.hasPrefix("#") ? String(hex.dropFirst()) : hex, radix: 16) ?? 0
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

/// Le widget, dans sa petite ou sa moyenne case, tel qu'il est le jour `today`.
struct SubflipWidgetView: View {
    let data: WidgetData
    let today: Int
    let month: Int
    let shape: WidgetShape

    var body: some View {
        switch data.state(today: today) {
        case .setup:
            MessageView(text: french ? "Ouvrez Subflip pour préparer ce widget" : "Open Subflip to set up this widget")
        case .stale:
            MessageView(text: data.text("stale"))
        case .locked:
            LockedView(text: data.text("lock"), button: data.text("unlock"))
        case .ready:
            if shape == .small {
                SmallView(data: data, today: today, month: month)
            } else {
                MediumView(data: data, today: today, month: month)
            }
        }
    }
}

/// La petite case : le montant en haut, les prochains paiements en bas.
struct SmallView: View {
    let data: WidgetData
    let today: Int
    let month: Int

    var body: some View {
        GeometryReader { box in
            // Deux paiements quand la hauteur le permet (serrés sur les petits écrans), sinon un seul.
            let compact = box.size.height < 120
            let rows = data.rows(today: today, count: box.size.height >= 112 ? 2 : 1)
            VStack(alignment: .leading, spacing: 0) {
                AmountView(caption: data.text("left"), amount: data.amount(today: today, month: month), size: 26)
                Spacer(minLength: compact ? 2 : 4)
                if rows.isEmpty {
                    NoteView(text: data.text(data.empty ? "empty" : "none"))
                } else {
                    RowsView(rows: rows, priced: false, compact: compact)
                }
            }
            .frame(width: box.size.width, height: box.size.height, alignment: .topLeading)
        }
    }
}

/// La case moyenne : le montant à gauche, les prochains paiements et leur prix à droite.
struct MediumView: View {
    let data: WidgetData
    let today: Int
    let month: Int

    var body: some View {
        GeometryReader { box in
            let rows = data.rows(today: today, count: max(1, min(4, Int((box.size.height + 4) / 36))))
            // Le montant prend la place qu'il lui faut, sans dépasser 40 % de la case : le reste va aux paiements.
            Columns(share: 0.4, spacing: 14) {
                AmountView(caption: data.text("left"), amount: data.amount(today: today, month: month), size: 28)
                if rows.isEmpty {
                    NoteView(text: data.text(data.empty ? "empty" : "none"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    // Les prix s'affichent quand chaque ligne a la place d'écrire son jour et son prix en entier ;
                    // sinon ils laissent leur place aux noms. Un jour n'est jamais coupé.
                    ViewThatFits(in: .horizontal) {
                        RowsView(rows: rows, priced: true)
                        RowsView(rows: rows, priced: false)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(width: box.size.width, height: box.size.height)
        }
    }
}

/// Deux colonnes côte à côte, centrées en hauteur : la première prend la largeur de son contenu, sans dépasser
/// une part de la case ; la seconde prend le reste.
struct Columns: Layout {
    var share: CGFloat
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let first = subviews.first else { return }
        let wanted = first.sizeThatFits(ProposedViewSize(width: nil, height: bounds.height)).width
        let left = min(wanted, bounds.width * share)
        first.place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: left, height: bounds.height)
        )
        let rest = max(0, bounds.width - left - spacing)
        for subview in subviews.dropFirst() {
            subview.place(
                at: CGPoint(x: bounds.minX + left + spacing, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(width: rest, height: bounds.height)
            )
        }
    }
}

/// Les prochains paiements, l'un sous l'autre.
struct RowsView: View {
    let rows: [WidgetRow]
    let priced: Bool
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            ForEach(rows) { row in
                RowView(row: row, priced: priced, compact: compact)
            }
        }
    }
}

/// « Reste ce mois-ci », puis le montant.
struct AmountView: View {
    let caption: String
    let amount: String
    let size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(caption)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(amount)
                .font(.system(size: size, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }
}

/// Un paiement : la tuile, le nom et le jour, puis le prix quand la case est assez large pour lui.
struct RowView: View {
    let row: WidgetRow
    let priced: Bool
    var compact = false

    var body: some View {
        HStack(spacing: 8) {
            TileView(row: row, size: compact ? 26 : 28)
            VStack(alignment: .leading, spacing: 1) {
                // Le nom se raccourcit s'il le faut : il ne réclame que la place de quelques lettres, et prend
                // toute celle qui reste.
                Text(row.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .frame(minWidth: 0, idealWidth: 44, maxWidth: .infinity, alignment: .leading)
                Text(row.when)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            if priced {
                Text(row.price)
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .frame(height: compact ? 30 : 32)
    }
}

/// La tuile d'un abonnement : le dessin de son service, ou son initiale sur sa couleur.
struct TileView: View {
    let row: WidgetRow
    let size: CGFloat
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        if let service = row.service, let image = Tiles.image(service) {
            drawing(image.resizable().interpolation(.high))
        } else {
            // Sur un écran d'accueil teinté, tout ce qui est opaque prend la même teinte : la tuile s'éclaircit
            // pour que son initiale reste lisible.
            let tinted = mode != .fullColor
            RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                .fill(tinted ? Color.primary.opacity(0.2) : Color(hex: row.color))
                .frame(width: size, height: size)
                .overlay(
                    Text(row.letter)
                        .font(.system(size: size * (row.letter.count > 1 ? 0.40 : 0.52), weight: .bold))
                        .foregroundColor(tinted ? Color.primary : Color(hex: row.ink))
                )
        }
    }

    @ViewBuilder
    private func drawing(_ image: Image) -> some View {
        if #available(iOS 18.0, macOS 15.0, *) {
            // Sur un écran d'accueil teinté, le dessin garde ses couleurs au lieu de devenir un carré uni.
            image.widgetAccentedRenderingMode(.fullColor).frame(width: size, height: size)
        } else {
            image.frame(width: size, height: size)
        }
    }
}

/// Une phrase à la place des paiements : aucun abonnement, ou plus rien à venir.
struct NoteView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Le widget sans Subflip Pro : il dit qu'il en fait partie, et ouvre l'app sur la feuille d'achat.
struct LockedView: View {
    let text: String
    let button: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        // Sur un écran d'accueil teinté, un bouton plein avalerait son texte : il devient translucide.
        let tinted = mode != .fullColor
        VStack(spacing: 10) {
            Text(text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
            Text(button)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(tinted ? Color.primary : (scheme == .dark ? Color.black : Color.white))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.primary.opacity(tinted ? 0.2 : 1)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Le widget quand il n'a rien à montrer : l'app n'a pas encore été ouverte, ou pas depuis très longtemps.
struct MessageView: View {
    let text: String

    var body: some View {
        VStack(spacing: 4) {
            Text("Subflip")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
