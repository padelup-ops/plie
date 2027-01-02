import SwiftUI

// Le calendrier du Ramadan : trente lanternes, une par jour. La séance du jour allume la lanterne ; une lanterne
// manquée peut se rattraper jusqu'à la fin de l'Aïd, et une lanterne éteinte ne retire rien à personne.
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
                VStack(spacing: 20) {
                    RamadanTitle(season: season, phase: phase)
                    if store.state.settings.ramadanOff {
                        Text(tr("The Ramadan calendar is switched off. A parent can switch it back on.", "Le calendrier du Ramadan est éteint. Un parent peut le rallumer."))
                            .font(Look.font(16, .semibold)).foregroundStyle(Color.white.opacity(0.8)).multilineTextAlignment(.center).padding(.top, 30)
                    } else if let child = store.child {
                        LanternGrid(season: season, phase: phase, child: child)
                        BadgeRow(season: season, child: child)
                        Text(tr("A parent can adjust the dates to the moon sighting.", "Un parent peut ajuster les dates selon l'observation de la lune."))
                            .font(Look.font(13, .medium)).foregroundStyle(Color.white.opacity(0.55)).multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 18)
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
        VStack(spacing: 6) {
            HStack {
                if let child = store.child {
                    HStack(spacing: 8) {
                        EmblemView(emblem: child.emblem, tint: child.tint, size: 34)
                        Text(child.name).font(Look.font(16, .bold)).foregroundStyle(.white)
                    }
                }
                Spacer()
            }
            Text("Ramadan \(season.year)").font(Look.font(34, .heavy)).foregroundStyle(.white)
            Text(line).font(Look.font(17, .bold)).foregroundStyle(Look.gold).multilineTextAlignment(.center)
        }
    }
}

struct LanternGrid: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Nav.self) private var nav
    var season: Season
    var phase: Phase
    var child: Child

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 14) {
            ForEach(1...max(1, season.days), id: \.self) { day in
                let lit = store.state.lit(day, season, child.id)
                Button {
                    Feel.press(0.4)
                    nav.lanternDay = nav.lanternDay == day ? nil : day
                } label: {
                    LanternView(lit: lit, number: day, today: phase == .day(day), locked: !store.state.lanternOpen(day))
                        .frame(height: 88)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(nav.lanternDay == day ? 0.12 : 0)))
                }
                .buttonStyle(Press())
                .accessibilityLabel(tr("Lantern \(day)", "Lanterne \(day)") + (lit ? tr(", lit", ", allumée") : ""))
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
        VStack(spacing: 12) {
            Text(count(lit, "lantern lit", "lanterne allumée", ens: "lanterns lit", frs: "lanternes allumées"))
                .font(Look.font(16, .bold)).foregroundStyle(Color.white.opacity(0.85))
            HStack(spacing: 10) {
                ForEach(Badge.allCases, id: \.rawValue) { badge in
                    let on = earned.contains(badge)
                    VStack(spacing: 6) {
                        Image(systemName: badge.icon)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(on ? Look.nightDeep : Color.white.opacity(0.35))
                            .frame(width: 54, height: 54)
                            .background(Circle().fill(on ? Look.gold : Color.white.opacity(0.10)))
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
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white.opacity(0.07)))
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
                    Text(tr("Day \(day)", "Jour \(day)") + " · " + Say.date(season.date(of: day))).font(Look.font(14, .heavy)).foregroundStyle(Look.goldDeep)
                    Text(store.label(item.portion)).font(Look.font(21, .heavy)).foregroundStyle(Look.ink)
                    Text(item.review ? tr("Review", "Révision") : (item.portion.from == 1 ? tr("New surah", "Nouvelle sourate") : tr("We continue", "On continue")))
                        .font(Look.font(14, .semibold)).foregroundStyle(Look.grey)
                }
                Spacer(minLength: 0)
                RoundIcon(icon: "xmark", label: tr("Close", "Fermer"), size: 38, color: Look.hair, ink: Look.grey) { nav.lanternDay = nil }
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "hands.sparkles.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Look.goldDeep)
                Text(Ramadan.deed(day)).font(Look.font(16, .semibold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Look.gold.opacity(0.16)))
            if lit {
                Label(tr("This lantern is lit", "Cette lanterne est allumée"), systemImage: "checkmark.circle.fill")
                    .font(Look.font(16, .bold)).foregroundStyle(Look.tealDeep)
            } else if !open {
                Button {
                    nav.parent = .paywall
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.fill")
                        Text(tr("Ask a parent", "Demander à un parent"))
                    }
                }
                .buttonStyle(Chunky(color: Look.dusk, deep: Look.night, height: 56))
                Text(tr("Lanterns 8 to 30 come with \(Brand.family).", "Les lanternes 8 à 30 sont dans \(Brand.family)."))
                    .font(Look.font(13, .medium)).foregroundStyle(Look.grey)
            } else if can {
                if store.state.timeLeft(child.id, now) == 0 {
                    Text(tr("That's all for today. A parent can add time.", "C'est tout pour aujourd'hui. Un parent peut ajouter du temps."))
                        .font(Look.font(14, .semibold)).foregroundStyle(Look.grey).multilineTextAlignment(.center)
                } else {
                    Button {
                        Feel.press()
                        nav.lanternDay = nil
                        nav.lesson = LessonPlan(child: child.id, portion: item.portion, review: item.review, lantern: day)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "flame.fill")
                            Text(tr("Light this lantern", "Allumer cette lanterne"))
                        }
                        .foregroundStyle(Look.nightDeep)
                    }
                    .buttonStyle(Chunky(color: Look.gold, deep: Look.goldDeep, height: 56))
                }
            } else {
                Text(wait(now))
                    .font(Look.font(14, .semibold)).foregroundStyle(Look.grey).multilineTextAlignment(.center)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Look.paper).shadow(color: .black.opacity(0.35), radius: 18, y: 6))
    }

    private func wait(_ now: Date) -> String {
        switch Ramadan.phase(season, now) {
        case .after: return tr("This Ramadan is over. See you at the next one!", "Ce Ramadan est passé. Au prochain !")
        default: return tr("This lantern can be lit on \(Say.date(season.date(of: day))).", "Cette lanterne s'allumera le \(Say.date(season.date(of: day))).")
        }
    }
}
