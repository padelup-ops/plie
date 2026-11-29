import SwiftUI

// MARK: - Le menu : le mur de poêles

struct MenuView: View {
    @Environment(Scores.self) private var scores
    let onPlay: (Int) -> Void

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(Array(Levels.all.enumerated()), id: \.element.id) { index, level in
                        tile(index, level)
                    }
                }
                Text(T("Incline le téléphone comme une poêle. Le beurre glisse, fond, et nappe le fond. Plus vite tu nappes tout, plus tu gagnes d'étoiles.",
                       "Tilt your phone like a pan. The butter slides, melts and coats the bottom. The faster you coat it all, the more stars you earn."))
                    .font(.round(13, .medium))
                    .foregroundStyle(Ink.dim)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 28)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(
            RadialGradient(colors: [Ink.stoveLight, Ink.stove, Color(hex: 0x0C0D0F)], center: UnitPoint(x: 0.5, y: 0.12), startRadius: 10, endRadius: 700)
                .ignoresSafeArea()
        )
    }

    private var header: some View {
        VStack(spacing: 6) {
            Canvas { ctx, size in
                // Le logo : une noisette de beurre et sa flaque.
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = min(size.width, size.height) * 0.46
                ctx.fill(Painter.disc(c, r), with: .radialGradient(Gradient(colors: [Color(hex: 0xFFE98A, opacity: 0.9), Color(hex: 0xE7A52A, opacity: 0.55), Color(hex: 0xE7A52A, opacity: 0)]),
                                                                  center: c, startRadius: r * 0.2, endRadius: r))
                var pat = ctx
                pat.translateBy(x: c.x, y: c.y)
                pat.rotate(by: .degrees(-14))
                let half = r * 0.44
                let top = CGRect(x: -half, y: -half, width: half * 2, height: half * 2)
                pat.fill(Path(roundedRect: top.offsetBy(dx: half * 0.04, dy: half * 0.2), cornerRadius: half * 0.28), with: .color(Color(hex: 0xDDAA2C)))
                pat.fill(Path(roundedRect: top, cornerRadius: half * 0.28),
                         with: .linearGradient(Gradient(colors: [Color(hex: 0xFFF6BE), Color(hex: 0xFFDE66)]),
                                               startPoint: CGPoint(x: -half, y: -half), endPoint: CGPoint(x: half, y: half)))
                pat.fill(Path(roundedRect: CGRect(x: -half * 0.72, y: -half * 0.74, width: half * 0.95, height: half * 0.26), cornerRadius: half * 0.13),
                         with: .color(Color.white.opacity(0.6)))
            }
            .frame(width: 92, height: 92)
            .accessibilityHidden(true)
            Text("Noisette")
                .font(.round(44, .black))
                .foregroundStyle(Ink.cream)
            Text(T("Incline. Fais fondre. Nappe tout.", "Tilt. Melt. Coat it all."))
                .font(.round(16, .semibold))
                .foregroundStyle(Ink.dim)
            HStack(spacing: 6) {
                Image(systemName: "star.fill").foregroundStyle(Ink.butter)
                Text("\(scores.totalStars) / \(Levels.all.count * 3)").monospacedDigit().foregroundStyle(Ink.cream)
            }
            .font(.round(15, .bold))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.white.opacity(0.09)))
            .padding(.top, 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(T("\(scores.totalStars) étoiles sur \(Levels.all.count * 3)", "\(scores.totalStars) of \(Levels.all.count * 3) stars"))
        }
    }

    private func tile(_ index: Int, _ level: Level) -> some View {
        let open = scores.unlocked(index)
        let best = scores.best[level.id]
        return Button {
            Haptics.tap()
            Sound.play(.tap)
            onPlay(index)
        } label: {
            VStack(spacing: 6) {
                Canvas { ctx, size in
                    let spot = Painter.Spot(c: CGPoint(x: size.width / 2, y: size.height / 2), k: min(size.width, size.height) * 0.41)
                    Painter.pan(&ctx, level: level, spot: spot, handle: false)
                    if best != nil { Painter.gold(&ctx, level: level, spot: spot) }
                    for bump in level.obstacles {
                        Painter.bump(&ctx, bump, at: (bump.x, bump.y), level: level, spot: spot, turn: 0)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if !open {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Ink.cream)
                            .padding(10)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                    }
                }
                Text("\(index + 1). \(level.name)")
                    .font(.round(12, .bold))
                    .foregroundStyle(Ink.cream)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.8)
                Stars(count: scores.stars(level), size: 12)
                Text(best.map { clockText($0) + " s" } ?? "–")
                    .font(.round(12, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Ink.dim)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
            .opacity(open ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!open)
        .accessibilityLabel(open ? T("Poêle \(index + 1) : \(level.name)", "Pan \(index + 1): \(level.name)")
                                 : T("Poêle \(index + 1), verrouillée : termine la précédente", "Pan \(index + 1), locked: finish the previous one"))
    }
}
