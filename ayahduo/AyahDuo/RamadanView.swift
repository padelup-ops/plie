import SwiftUI

// Le calendrier du Ramadan : trente lanternes, une par jour. La séance du jour allume la lanterne ; une lanterne
// manquée peut se rattraper jusqu'à la fin de l'Aïd, et une lanterne éteinte ne retire rien à personne.
// Les lanternes pendent à des guirlandes, cinq par ficelle.
// Les dates viennent du calendrier d'Umm al-Qura ; le parent les ajuste selon l'observation de la lune.

struct RamadanView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav

    var body: some View {
        let now = Clock.now
        let season = Ramadan.season(store.state.settings, now)
        let phase = Ramadan.phase(season, now)
        ZStack(alignment: .bottom) {
            NightSky(moon: true).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 22) {
                    RamadanTitle(season: season, phase: phase)
                        .padding(.horizontal, 24)
                    if store.state.settings.ramadanOff {
                        Text(tr("The Ramadan calendar is switched off. A parent can switch it back on.", "Le calendrier du Ramadan est éteint. Un parent peut le rallumer."))
                            .font(Look.font(16, .semibold)).foregroundStyle(Color.white.opacity(0.8))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 24)
                            .padding(.top, 20)
                    } else if let child = store.child {
                        LanternGrid(season: season, phase: phase, child: child)
                        BadgeRow(season: season, child: child)
                            .padding(.horizontal, 20)
                        Text(tr("A parent can adjust the dates to the moon sighting.", "Un parent peut ajuster les dates selon l'observation de la lune."))
                            .font(Look.font(13, .medium)).foregroundStyle(Color.white.opacity(0.55))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 24)
                    }
                }
                .padding(.top, 14)
                .padding(.bottom, nav.lanternDay == nil ? 24 : 300)
            }
            if let day = nav.lanternDay, let child = store.child, !store.state.settings.ramadanOff {
                LanternSheet(day: day, season: season, child: child)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.3), value: nav.lanternDay)
    }
}

struct RamadanTitle: View {
    @Environment(FamilyStore.self) private var store
    var season: Season
    var phase: Phase

    private var line: String {
        switch phase {
        case .before(let n):
            return n == 1 ? tr("Starts tomorrow", "Commence demain")
                : tr("In \(n) days · starts on \(Say.date(season.start))", "Dans \(n) jours · commence le \(Say.date(season.start))")
        case .day(let n): return tr("Day \(n) of \(season.days)", "Jour \(n) sur \(season.days)")
        case .eid: return tr("Eid Mubarak!", "Aïd Moubarak !")
        case .after: return tr("See you next Ramadan", "Au prochain Ramadan")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let child = store.child {
                HStack(spacing: 8) {
                    EmblemView(emblem: child.emblem, tint: child.tint, size: 34)
                    Text(child.name).font(Look.font(16, .bold)).foregroundStyle(.white)
                }
                .padding(.bottom, 6)
            }
            // L'année s'écrit telle quelle : ce n'est pas un nombre à séparer par milliers.
            Text("Ramadan " + String(season.year)).font(Look.display(40)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            Text(line).font(Look.font(17, .bold)).foregroundStyle(Look.saffron).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Le croissant est en haut à droite : le titre lui laisse sa place.
        .padding(.trailing, 64)
    }
}

/// Une guirlande : la ficelle qui pend d'un bord à l'autre de l'écran.
struct GarlandString: Shape {
    var sag: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.minY + 2 * sag))
        return p
    }
}

struct LanternGrid: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    var season: Season
    var phase: Phase
    var child: Child

    private let sag: CGFloat = 14
    private let string = Color.white.opacity(0.28)

    var body: some View {
        // Cinq lanternes par guirlande ; la dernière guirlande d'un mois de 29 jours en porte quatre.
        let days = max(1, season.days)
        let rows = stride(from: 1, through: days, by: 5).map { Array($0...min($0 + 4, days)) }
        VStack(spacing: 12) {
            ForEach(rows, id: \.self) { row in
                HStack(alignment: .top, spacing: 0) {
                    ForEach(0..<5, id: \.self) { slot in
                        // Chaque lanterne pend à la hauteur où passe la ficelle.
                        let t = 0.025 + 0.95 * (CGFloat(slot) + 0.5) / 5
                        VStack(spacing: 0) {
                            if slot < row.count {
                                Rectangle().fill(string).frame(width: 1.6, height: 8)
                                lantern(row[slot])
                            }
                        }
                        .padding(.top, 4 * sag * t * (1 - t))
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 10)
                .background(alignment: .top) { GarlandString(sag: sag).stroke(string, lineWidth: 1.6) }
            }
        }
    }

    private func lantern(_ day: Int) -> some View {
        let lit = store.state.lit(day, season, child.id)
        return Button {
            Feel.press(0.4)
            nav.lanternDay = nav.lanternDay == day ? nil : day
        } label: {
            LanternView(lit: lit, number: day, today: phase == .day(day), locked: !store.state.lanternOpen(day))
                .frame(height: 76)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(nav.lanternDay == day ? 0.12 : 0)))
        }
        .buttonStyle(Press())
        .accessibilityLabel(tr("Lantern \(day)", "Lanterne \(day)") + (lit ? tr(", lit", ", allumée") : ""))
    }
}

struct BadgeRow: View {
    @Environment(FamilyStore.self) private var store
    var season: Season
    var child: Child

    var body: some View {
        let earned = store.state.badges(season, child.id, Clock.now)
        let lit = store.state.litCount(season, child.id)
        VStack(alignment: .leading, spacing: 14) {
            Text(count(lit, "lantern lit", "lanterne allumée", ens: "lanterns lit", frs: "lanternes allumées"))
                .font(Look.font(16, .bold)).foregroundStyle(Color.white.opacity(0.85))
            HStack(spacing: 10) {
                ForEach(Badge.allCases, id: \.rawValue) { badge in
                    let on = earned.contains(badge)
                    VStack(spacing: 6) {
                        Image(systemName: badge.icon)
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(on ? Look.ink : Color(hex: 0x8391D6))
                            .frame(width: 56, height: 56)
                            .background {
                                if on { Khatam().fill(Look.saffron) } else { Khatam().stroke(Look.nightGlass, lineWidth: 1.6).padding(1) }
                            }
                        Text(badge.title).font(Look.font(12, .bold)).foregroundStyle(Color.white.opacity(on ? 0.95 : 0.5))
                            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(badge.title + (on ? tr(", earned", ", gagné") : ""))
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.nightLift))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Look.nightGlass.opacity(0.6), lineWidth: 1.5))
    }
}

/// Une lanterne regardée de près : son jour, son morceau, sa bonne action, et le bouton pour l'allumer.
struct LanternSheet: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    var day: Int
    var season: Season
    var child: Child

    var body: some View {
        let now = Clock.now
        let item = Ramadan.item(day)
        let lit = store.state.lit(day, season, child.id)
        let open = store.state.lanternOpen(day)
        let can = store.state.canLight(day, season, now)
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                LanternView(lit: lit, number: day, locked: !open, onNight: false).frame(width: 54)
                VStack(alignment: .leading, spacing: 3) {
                    Text((tr("Day \(day)", "Jour \(day)") + " · " + Say.date(season.date(of: day))).uppercased()).font(Look.font(12, .bold)).tracking(1.4).foregroundStyle(Look.saffronDeep)
                    Text(store.label(item.portion)).font(Look.display(24)).foregroundStyle(Look.ink)
                    Text(item.review ? tr("Review", "Révision") : (item.portion.from == 1 ? tr("New surah", "Nouvelle sourate") : tr("We continue", "On continue")))
                        .font(Look.font(14, .semibold)).foregroundStyle(Look.ash)
                }
                Spacer(minLength: 0)
                IconTile(icon: "xmark", label: tr("Close", "Fermer"), size: 38) { nav.lanternDay = nil }
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "hands.sparkles.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Look.saffronDeep)
                Text(Ramadan.deed(day)).font(Look.font(16, .semibold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.saffron.opacity(0.2)))
            if lit {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy))
                    Text(tr("This lantern is lit", "Cette lanterne est allumée")).font(Look.font(16, .bold))
                }
                .foregroundStyle(Look.emerald)
            } else if !open {
                Button {
                    nav.parent = .paywall
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.fill").font(.system(size: 16, weight: .bold))
                        Text(tr("Ask a parent", "Demander à un parent"))
                    }
                }
                .buttonStyle(Tile(glaze: .cobalt, height: 56))
                Text(tr("Lanterns 8 to 30 come with \(Brand.family).", "Les lanternes 8 à 30 sont dans \(Brand.family)."))
                    .font(Look.font(13, .medium)).foregroundStyle(Look.ash)
            } else if can {
                if store.state.timeLeft(child.id, now) == 0 {
                    Text(tr("That's all for today. A parent can add time.", "C'est tout pour aujourd'hui. Un parent peut ajouter du temps."))
                        .font(Look.font(14, .semibold)).foregroundStyle(Look.ash).multilineTextAlignment(.center)
                } else {
                    Button {
                        Feel.press()
                        nav.lanternDay = nil
                        nav.lesson = LessonPlan(child: child.id, portion: item.portion, review: item.review, lantern: day)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "flame.fill").font(.system(size: 16, weight: .bold))
                            Text(tr("Light this lantern", "Allumer cette lanterne"))
                        }
                    }
                    .buttonStyle(Tile(glaze: .saffron, height: 56))
                }
            } else {
                Text(wait(now))
                    .font(Look.font(14, .semibold)).foregroundStyle(Look.ash).multilineTextAlignment(.center)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Look.plaster))
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.4)).offset(y: 7))
    }

    private func wait(_ now: Date) -> String {
        switch Ramadan.phase(season, now) {
        case .after: return tr("This Ramadan is over. See you at the next one!", "Ce Ramadan est passé. Au prochain !")
        default: return tr("This lantern can be lit on \(Say.date(season.date(of: day))).", "Cette lanterne s'allumera le \(Say.date(season.date(of: day))).")
        }
    }
}
