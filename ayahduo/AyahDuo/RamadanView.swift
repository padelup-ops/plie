import SwiftUI

// Le calendrier du Ramadan : trente lanternes, une par jour. La séance du jour allume la lanterne ; une lanterne
// manquée peut se rattraper jusqu'à la fin de l'Aïd, et une lanterne éteinte ne retire rien à personne.
// Elles se suivent sur un chemin qui serpente dans la nuit, cinq par rangée.
// Les dates viennent du calendrier d'Umm al-Qura ; le parent les ajuste selon l'observation de la lune.

struct RamadanView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    @Environment(\.screen) private var screen

    var body: some View {
        let now = Clock.now
        let season = Ramadan.season(store.state.settings, now)
        let phase = Ramadan.phase(season, now)
        let off = store.state.settings.ramadanOff
        ZStack(alignment: .bottom) {
            // Le croissant se retire quand son coin est pris : par l'appareil photo de l'iPhone Duo fermé, ou par les
            // trente lanternes sur un écran large.
            NightSky(moon: screen.cameraGap == 0 && !screen.wide).ignoresSafeArea()
            if screen.wide {
                // Écran large : le titre, les badges et la lanterne regardée à gauche ; les trente lanternes à droite.
                Pages(line: Look.nightLine) {
                    ScrollView {
                        VStack(spacing: 18) {
                            RamadanTitle(season: season, phase: phase)
                                .padding(.horizontal, 6)
                            if off {
                                offNote
                            } else if let child = store.child {
                                if let day = nav.lanternDay {
                                    LanternSheet(day: day, season: season, child: child)
                                        .transition(.opacity)
                                }
                                BadgeRow(season: season, child: child)
                                datesNote
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .padding(.bottom, 24)
                    }
                } right: {
                    if !off, let child = store.child {
                        ScrollView {
                            LanternGrid(season: season, phase: phase, child: child)
                                .padding(.vertical, 28)
                        }
                    }
                }
            } else {
                ScrollView {
                    VStack(spacing: 22) {
                        RamadanTitle(season: season, phase: phase)
                            .padding(.horizontal, 24)
                        if off {
                            offNote
                                .padding(.horizontal, 24)
                                .padding(.top, 20)
                        } else if let child = store.child {
                            LanternGrid(season: season, phase: phase, child: child)
                            BadgeRow(season: season, child: child)
                                .padding(.horizontal, 20)
                            datesNote
                                .padding(.horizontal, 24)
                        }
                    }
                    .padding(.top, 14)
                    .padding(.bottom, nav.lanternDay == nil ? 24 : 300)
                    .column()
                }
                if let day = nav.lanternDay, let child = store.child, !off {
                    LanternSheet(day: day, season: season, child: child)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                        .column()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: nav.lanternDay)
    }

    private var offNote: some View {
        Text(tr("The Ramadan calendar is switched off. A parent can switch it back on.", "Le calendrier du Ramadan est éteint. Un parent peut le rallumer."))
            .font(Look.font(16, .semibold)).foregroundStyle(Color.white.opacity(0.8))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var datesNote: some View {
        Text(tr("A parent can adjust the dates to the moon sighting.", "Un parent peut ajuster les dates selon l'observation de la lune."))
            .font(Look.font(13, .medium)).foregroundStyle(Color.white.opacity(0.55))
            .frame(maxWidth: .infinity, alignment: .leading)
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
        VStack(alignment: .leading, spacing: 4) {
            if let child = store.child {
                HStack(spacing: 8) {
                    EmblemView(emblem: child.emblem, tint: child.tint, size: 32)
                    Text(child.name).font(Look.font(16, .bold)).foregroundStyle(.white)
                }
                .padding(.bottom, 8)
            }
            // L'année s'écrit telle quelle : ce n'est pas un nombre à séparer par milliers.
            Text("Ramadan " + String(season.year)).font(Look.display(34)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            Text(line.uppercased()).font(Look.caps(13)).tracking(0.9).foregroundStyle(Look.gold).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Le croissant est en haut à droite : le titre lui laisse sa place.
        .padding(.trailing, 64)
    }
}

/// Les trente lanternes, cinq par rangée, sur un chemin qui serpente : une rangée se lit de gauche à droite, la
/// suivante de droite à gauche.
struct LanternGrid: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    var season: Season
    var phase: Phase
    var child: Child

    var body: some View {
        // La dernière rangée d'un mois de 29 jours en porte quatre.
        let days = max(1, season.days)
        let rows = stride(from: 1, through: days, by: 5).map { Array($0...min($0 + 4, days)) }
        VStack(spacing: 22) {
            ForEach(Array(rows.enumerated()), id: \.offset) { r, row in
                HStack(spacing: 0) {
                    ForEach(0..<5, id: \.self) { slot in
                        let i = r % 2 == 0 ? slot : 4 - slot
                        ZStack {
                            if i < row.count { lantern(row[i], last: i == row.count - 1, back: r % 2 == 1, days: days) }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: 400)
        .frame(maxWidth: .infinity)
    }

    /// Une lanterne et le bout de chemin qui mène à la suivante.
    private func lantern(_ day: Int, last: Bool, back: Bool, days: Int) -> some View {
        let lit = store.state.lit(day, season, child.id)
        let trail = lit ? Look.gold.opacity(0.55) : Look.nightLine
        return Button {
            Feel.press(0.4)
            nav.lanternDay = nav.lanternDay == day ? nil : day
        } label: {
            LanternNode(day: day, lit: lit, today: phase == .day(day), locked: !store.state.lanternOpen(day))
                .overlay {
                    if nav.lanternDay == day { Circle().stroke(Color.white, lineWidth: 3).padding(-5).offset(y: -2.5) }
                }
        }
        .buttonStyle(Press())
        .accessibilityLabel(tr("Lantern \(day)", "Lanterne \(day)") + (lit ? tr(", lit", ", allumée") : ""))
        .background {
            if day < days {
                if last {
                    Capsule().fill(trail).frame(width: 5, height: 12).offset(y: 40)
                } else {
                    Capsule().fill(trail).frame(width: 14, height: 5).offset(x: back ? -36 : 36, y: -2.5)
                }
            }
        }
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
                .font(Look.font(16, .bold)).foregroundStyle(.white)
            HStack(alignment: .top, spacing: 10) {
                ForEach(Badge.allCases, id: \.rawValue) { badge in
                    let on = earned.contains(badge)
                    VStack(spacing: 6) {
                        Image(systemName: badge.icon)
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(on ? Look.ink : Color(hex: 0x5B68BA))
                            .frame(width: 48, height: 48)
                            .background {
                                if on { Circle().fill(Look.gold) } else { Circle().strokeBorder(Look.nightLine, lineWidth: 2) }
                            }
                            .background { if on { Circle().fill(Look.goldDeep).offset(y: 4) } }
                            .padding(.bottom, 4)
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
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Look.nightLine.opacity(0.6), lineWidth: 1.5))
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
                    Text((tr("Day \(day)", "Jour \(day)") + " · " + Say.date(season.date(of: day))).uppercased()).font(Look.caps(12)).tracking(0.9).foregroundStyle(Look.goldDeep)
                    Text(store.label(item.portion)).font(Look.display(22)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                    Text(item.review ? tr("Review", "Révision") : (item.portion.from == 1 ? tr("New surah", "Nouvelle sourate") : tr("We continue", "On continue")))
                        .font(Look.font(14, .semibold)).foregroundStyle(Look.ash)
                }
                Spacer(minLength: 0)
                IconTile(icon: "xmark", label: tr("Close", "Fermer"), size: 34, glaze: .ghost) { nav.lanternDay = nil }
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "hands.sparkles.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Look.goldDeep)
                Text(Ramadan.deed(day)).font(Look.font(16, .semibold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.goldSoft))
            if lit {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy))
                    Text(tr("This lantern is lit", "Cette lanterne est allumée")).font(Look.font(16, .bold))
                }
                .foregroundStyle(Look.greenDeep)
            } else if !open {
                Button {
                    nav.parent = .paywall
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.fill").font(.system(size: 16, weight: .bold))
                        Text(tr("Ask a parent", "Demander à un parent"))
                    }
                }
                .buttonStyle(Tile(glaze: .sky))
                Text(tr("Lanterns 8 to 30 come with \(Brand.family).", "Les lanternes 8 à 30 sont dans \(Brand.family)."))
                    .font(Look.font(13, .medium)).foregroundStyle(Look.ash)
            } else if can {
                if store.state.timeLeft(child.id, now) == 0 {
                    Text(tr("That's all for today. A parent can add time.", "C'est tout pour aujourd'hui. Un parent peut ajouter du temps."))
                        .font(Look.font(14, .semibold)).foregroundStyle(Look.ash).multilineTextAlignment(.center)
                } else {
                    Button {
                        Feel.press()
                        Fx.tap.play()
                        nav.lanternDay = nil
                        nav.lesson = LessonPlan(child: child.id, portion: item.portion, review: item.review, lantern: day)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "flame.fill").font(.system(size: 16, weight: .bold))
                            Text(tr("Light this lantern", "Allumer cette lanterne"))
                        }
                    }
                    .buttonStyle(Tile(glaze: .gold))
                }
            } else {
                Text(wait(now))
                    .font(Look.font(14, .semibold)).foregroundStyle(Look.ash).multilineTextAlignment(.center)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.white))
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.nightEdge).offset(y: 6))
        .padding(.bottom, 6)
    }

    private func wait(_ now: Date) -> String {
        switch Ramadan.phase(season, now) {
        case .after: return tr("This Ramadan is over. See you at the next one!", "Ce Ramadan est passé. Au prochain !")
        default: return tr("This lantern can be lit on \(Say.date(season.date(of: day))).", "Cette lanterne s'allumera le \(Say.date(season.date(of: day))).")
        }
    }
}
