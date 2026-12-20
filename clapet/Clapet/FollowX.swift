import SwiftUI

// MARK: - Foldly sur X
//
// Le compte X de Foldly (@foldly_app, ouvert en décembre 2026) : les nouveautés, et le moyen le plus rapide de joindre
// le développeur. Une carte sur l'accueil, qu'on ferme d'une croix (elle ne revient pas), et une ligne dans les
// Réglages qui reste.

enum FollowXRule {
    static let handle = "@foldly_app"
    static let url = URL(string: "https://x.com/foldly_app")!
    static let hiddenKey = "followXHidden"
    static var hidden: Bool {
        get { UserDefaults.standard.bool(forKey: hiddenKey) }
        set { UserDefaults.standard.set(newValue, forKey: hiddenKey) }
    }
}

/// Le logo de X : deux traits croisés, le plus épais descendant vers la droite.
struct XMark: View {
    var size: CGFloat = 34

    var body: some View {
        Canvas { ctx, box in
            let m = box.width * 0.27
            let r = CGRect(origin: .zero, size: box).insetBy(dx: m, dy: m)
            var thick = Path()
            thick.move(to: CGPoint(x: r.minX, y: r.minY))
            thick.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            ctx.stroke(thick, with: .color(.white), style: StrokeStyle(lineWidth: box.width * 0.105, lineCap: .butt))
            var thin = Path()
            thin.move(to: CGPoint(x: r.maxX, y: r.minY))
            thin.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            ctx.stroke(thin, with: .color(.white), style: StrokeStyle(lineWidth: box.width * 0.045, lineCap: .butt))
        }
        .frame(width: size, height: size)
        .background(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(Color.black))
        .overlay(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// La carte d'accueil.
struct FollowXPromo: View {
    var onOpen: () -> Void
    var onHide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                XMark()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Follow Foldly on X").font(.headline)
                    Text("News, what's coming next, and the fastest way to reach me.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.dfFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Not now"))
            }
            Button(action: onOpen) {
                Label { Text(verbatim: FollowXRule.handle) } icon: { Image(systemName: "arrow.up.right") }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.dfAccent)
            .foregroundStyle(Color.dfOnAccent)
        }
    }
}
