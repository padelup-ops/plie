import SwiftUI

// MARK: - Le menu : le choix de l'ingrédient et le mur de poêles

struct MenuView: View {
    @Environment(Scores.self) private var scores
    @Environment(Store.self) private var store
    let ingredient: Ingredient
    let onPlay: (Int) -> Void
    let onPick: (Ingredient) -> Void
    let onRun: (Course) -> Void
    let onBonus: () -> Void
    @State private var notice: String?

    /// Trois poêles par rangée sur un iPhone, davantage sur un écran large (iPad, iPhone Duo déplié).
    private let columns = [GridItem(.adaptive(minimum: 100, maximum: 180), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                header
                races
                picker
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(Array(Levels.all.enumerated()), id: \.element.id) { index, level in
                        tile(index, level)
                    }
                }
                if !store.purchased {
                    Button {
                        Haptics.tap()
                        onPlay(Store.freePans)
                    } label: {
                        Label(T("Le Pass : tout débloquer", "The Pass: unlock everything"), systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ButterButton())
                }
                Text(T("Incline le téléphone comme une poêle. L'ingrédient glisse, fond, et nappe le fond. Plus vite tu nappes tout, plus tu gagnes d'étoiles.",
                       "Tilt your phone like a pan. The ingredient slides, melts and coats the bottom. The faster you coat it all, the more stars you earn."))
                    .font(.round(13, .medium))
                    .foregroundStyle(Ink.dim)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 28)
            .frame(maxWidth: 760)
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
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                         with: .radialGradient(Gradient(colors: [Color(hex: 0xFFE98A, opacity: 0.9), Color(hex: 0xE7A52A, opacity: 0.55), Color(hex: 0xE7A52A, opacity: 0)]),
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
            .frame(width: 84, height: 84)
            .accessibilityHidden(true)
            Text("ButterPanic")
                .font(.round(40, .black))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Ink.cream)
            Text(T("Incline. Fais fondre. Nappe tout.", "Tilt. Melt. Coat it all."))
                .font(.round(16, .semibold))
                .foregroundStyle(Ink.dim)
        }
    }

    /// Le contre-la-montre : des poêles enchaînées sur un seul chrono, avec un classement mondial.
    private var races: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(T("Défis", "Challenges"), systemImage: "stopwatch.fill")
                .font(.round(17, .heavy))
                .foregroundStyle(Ink.cream)
            ForEach(Courses.all) { course in
                let locked = !course.free && !store.purchased
                HStack(spacing: 10) {
                    Button {
                        Haptics.tap()
                        Sound.play(.tap)
                        onRun(course)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: locked ? "sparkles" : "play.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Ink.night)
                                .frame(width: 38, height: 38)
                                .background(Circle().fill(Ink.butter))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(course.name)
                                    .font(.round(15, .bold))
                                    .foregroundStyle(Ink.cream)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Text(detail(course, locked: locked))
                                    .font(.round(12, .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(locked ? Ink.butter : Ink.dim)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(T("Contre la montre : \(course.name), \(detail(course, locked: locked))",
                                          "Time attack: \(course.name), \(detail(course, locked: locked))"))
                    Button {
                        Haptics.tap()
                        if !GameCenter.shared.show(course.board) {
                            notice = T("Connecte-toi à Game Center dans l'app Réglages pour voir le classement.",
                                       "Sign in to Game Center in the Settings app to see the ranking.")
                        }
                    } label: {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Ink.butter)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.white.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(T("Classement : \(course.name)", "Ranking: \(course.name)"))
                }
            }
            // Le bonus : les crêpes sautées
            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    Sound.play(.tap)
                    onBonus()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Ink.night)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Ink.butter))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(T("Bonus : crêpes sautées", "Bonus: crêpe flip"))
                                .font(.round(15, .bold))
                                .foregroundStyle(Ink.cream)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text(scores.crepes > 0 ? T("Un coup de poignet et hop · record \(scores.crepes)", "A flick of the wrist · best \(scores.crepes)")
                                                   : T("Un coup de poignet vers le haut, et rattrape-la", "A flick of the wrist upwards, then catch it"))
                                .font(.round(12, .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Ink.dim)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(T("Bonus : crêpes sautées", "Bonus: crêpe flip"))
                Button {
                    Haptics.tap()
                    if !GameCenter.shared.show(CrepeView.board) {
                        notice = T("Connecte-toi à Game Center dans l'app Réglages pour voir le classement.",
                                   "Sign in to Game Center in the Settings app to see the ranking.")
                    }
                } label: {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Ink.butter)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(T("Classement des crêpes sautées", "Crêpe flip ranking"))
            }
            if let notice {
                Text(notice)
                    .font(.round(12, .semibold))
                    .foregroundStyle(Ink.butter)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
    }

    private func detail(_ course: Course, locked: Bool) -> String {
        let pans = T("\(course.levels.count) poêles d'affilée", "\(course.levels.count) pans in a row")
        if locked { return pans + T(" · Pass", " · Pass") }
        if let best = scores.runBest(course) { return pans + T(" · record \(clockText(best)) s", " · best \(clockText(best)) s") }
        return pans
    }

    /// Les ingrédients : chacun a sa physique et sa propre série d'étoiles.
    private var picker: some View {
        HStack(spacing: 8) {
            ForEach(Ingredients.all) { item in
                let chosen = item.id == ingredient.id
                let locked = !item.free && !store.purchased
                Button {
                    Haptics.tap()
                    onPick(item)
                } label: {
                    VStack(spacing: 5) {
                        ZStack {
                            Circle().fill(Color(code: item.piece))
                            Circle().fill(LinearGradient(colors: [Color.white.opacity(0.45), Color.white.opacity(0)], startPoint: .topLeading, endPoint: .center))
                            if locked {
                                Circle().fill(Color.black.opacity(0.45))
                                Image(systemName: "lock.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Ink.cream)
                            }
                        }
                        .frame(width: 30, height: 30)
                        Text(item.name)
                            .font(.round(12, .bold))
                            .foregroundStyle(chosen ? Ink.night : Ink.cream)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill").font(.system(size: 9, weight: .bold))
                            Text("\(scores.totalStars(item))/\(Levels.all.count * 3)").font(.round(11, .bold)).monospacedDigit()
                        }
                        .foregroundStyle(chosen ? Ink.night.opacity(0.75) : Ink.dim)
                    }
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(chosen ? Ink.butter : Color.white.opacity(0.07)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(chosen ? 0.4 : 0.1), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(locked ? T("\(item.name), dans le Pass", "\(item.name), in the Pass")
                                           : T("\(item.name), \(scores.totalStars(item)) étoiles", "\(item.name), \(scores.totalStars(item)) stars"))
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }

    private func tile(_ index: Int, _ level: Level) -> some View {
        let reached = scores.reached(index, ingredient)
        let paid = !store.allows(pan: index, ingredient)
        let best = scores.time(level, ingredient)
        // Une poêle du Pass reste touchable (elle ouvre la boutique) ; une poêle pas encore atteinte ne l'est pas.
        let dimmed = paid || !reached
        return Button {
            Haptics.tap()
            Sound.play(.tap)
            onPlay(index)
        } label: {
            VStack(spacing: 6) {
                Thumbnail(level: level, ingredient: ingredient, coated: best != nil)
                    .overlay {
                        if dimmed {
                            Image(systemName: paid ? "sparkles" : "lock.fill")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(paid ? Ink.butter : Ink.cream)
                                .padding(10)
                                .background(Circle().fill(Color.black.opacity(0.6)))
                        }
                    }
                Text("\(index + 1). \(level.name)")
                    .font(.round(12, .bold))
                    .foregroundStyle(Ink.cream)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.8)
                Stars(count: scores.stars(level, ingredient), size: 12)
                Text(best.map { clockText($0) + " s" } ?? (paid ? "Pass" : "–"))
                    .font(.round(12, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(paid ? Ink.butter : Ink.dim)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
            .opacity(dimmed ? 0.6 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!paid && !reached)
        .accessibilityLabel(paid ? T("Poêle \(index + 1) : \(level.name), dans le Pass", "Pan \(index + 1): \(level.name), in the Pass")
                            : (reached ? T("Poêle \(index + 1) : \(level.name)", "Pan \(index + 1): \(level.name)")
                               : T("Poêle \(index + 1), verrouillée : termine la précédente", "Pan \(index + 1), locked: finish the previous one")))
    }
}

// MARK: - La boutique : le Pass

struct PaywallView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: { RoundIcon(symbol: "xmark") }
                        .accessibilityLabel(T("Fermer", "Close"))
                }
                HStack(spacing: 10) {
                    ForEach(Ingredients.all) { item in
                        ZStack {
                            Circle().fill(Color(code: item.piece))
                            Circle().fill(LinearGradient(colors: [Color.white.opacity(0.45), Color.white.opacity(0)], startPoint: .topLeading, endPoint: .center))
                        }
                        .frame(width: 46, height: 46)
                    }
                }
                .accessibilityHidden(true)
                Text(T("Le Pass ButterPanic", "The ButterPanic Pass"))
                    .font(.round(30, .black))
                    .foregroundStyle(Ink.cream)
                Text(T("Un seul achat, pour toujours. Pas d'abonnement, pas de publicité.", "One purchase, forever. No subscription, no ads."))
                    .font(.round(15, .semibold))
                    .foregroundStyle(Ink.dim)
                    .multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 12) {
                    perk("frying.pan.fill", T("Les \(Levels.all.count) poêles : wok, gril, moule à savarin, réchaud bancal…",
                                              "All \(Levels.all.count) pans: wok, grill, ring mould, wobbly stove…"))
                    perk("drop.fill", T("Le miel, lent et collant", "Honey, slow and sticky"))
                    perk("snowflake", T("Le chocolat, qui fige dès qu'il s'arrête", "Chocolate, which sets as soon as it stops"))
                    perk("bolt.fill", T("L'huile, qui file et rebondit partout", "Oil, which shoots off and bounces everywhere"))
                    perk("stopwatch.fill", T("Le grand service : les \(Levels.all.count) poêles d'affilée, avec classement mondial",
                                             "The full service: all \(Levels.all.count) pans in a row, with a world ranking"))
                    perk("star.fill", T("\(Levels.all.count * 3 * Ingredients.all.count) étoiles à décrocher",
                                        "\(Levels.all.count * 3 * Ingredients.all.count) stars to earn"))
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.06)))

                Button {
                    Task { await store.buy() }
                } label: {
                    Text(store.busy ? T("Un instant…", "One moment…")
                         : (store.price.map { T("Débloquer tout · \($0)", "Unlock everything · \($0)") } ?? T("Débloquer tout", "Unlock everything")))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ButterButton())
                .disabled(store.busy)

                Button(T("Restaurer l'achat", "Restore purchase")) { Task { await store.restore() } }
                    .font(.round(15, .bold))
                    .foregroundStyle(Ink.cream)
                    .frame(minHeight: 44)
                    .disabled(store.busy)

                if let message = store.message {
                    Text(message)
                        .font(.round(13, .semibold))
                        .foregroundStyle(Ink.butter)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(20)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(Ink.stove.ignoresSafeArea())
        .presentationDetents([.large])
        .onDisappear { store.message = nil }
    }

    private func perk(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Ink.butter)
                .frame(width: 24)
            Text(text)
                .font(.round(15, .semibold))
                .foregroundStyle(Ink.cream)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
