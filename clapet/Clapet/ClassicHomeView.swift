import Charts
import SwiftUI

// MARK: - Le look « Classique »
//
// Sobre, comme une app Santé : fonds et textes du système (clair ou sombre selon l'iPhone),
// une seule couleur d'accent (AccentColor, vert d'eau), l'orange et le rouge du système pour la limite.


struct ClassicCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.dfCard))
    }
}

/// Le titre d'une carte, en petites capitales comme dans Santé.
struct ClassicCardTitle: View {
    let text: Text
    var symbol: String?

    init(_ text: Text, symbol: String? = nil) {
        self.text = text
        self.symbol = symbol
    }

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol) }
            text
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.dfAccent)
    }
}

struct ClassicHomeView: View {
    @Environment(ClapetModel.self) private var model
    @Environment(ClapetStore.self) private var store
    @State private var showSettings = false
    @State private var showBoards = false
    @State private var showHistory = false
    /// Mode démo seulement (captures du carnet du Duo ; dans l'app, il s'ouvre depuis les Réglages).
    @State private var showMarks = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var plusReason: PlusReason?
    @State private var showDemoWidgets = false
    @State private var showAuto = false
    @State private var showAdjust = false
    @State private var showShare = false
    @State private var showCertificate = false
    @State private var showWeek = false
    @State private var weekHidden = false
    @State private var showMonth = false
    @State private var monthHidden = false
    @State private var showHours = false
    @State private var showWidgets = false
    @State private var widgets = InstalledWidgets.shared
    @State private var promoHidden = false
    @State private var surveyHidden = false
    @State private var restPromoHidden = false
    @State private var foldboardPromoHidden = false
    @State private var ideasHidden = IdeasRule.promoHidden
    @State private var followXHidden = FollowXRule.hidden
    @State private var showIdeas = false
    @State private var nudgeHidden = false
    @State private var giftHidden = false
    @State private var thanksHidden = false
    @State private var newYearHidden = false
    @State private var importHidden = false
    @State private var updateHidden = false
    @Environment(\.openURL) private var openURL
    @State private var liveOn = LiveCounter.isOn
    @State private var bump = false
    @State private var tapOpen = 0.62


    /// La carte d'annonce : le certificat s'ouvre dans l'app (et l'annonce s'en va), les autres sur l'App Store ou le site.
    private func openPromo() {
        if PromoSlot.current == .certificate {
            PromoSlot.hide()
            foldboardPromoHidden = true
            showCertificate = true
        } else {
            openURL(PromoSlot.url)
        }
    }
    private var openness: Double {
        if let d = model.degrees { return min(1, max(0, d / 180)) }
        return tapOpen
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if model.stats.autoLast == nil && !Demo.seeded { autoBanner }
                    if model.autoSilent || model.autoTogether { AutoSilentBanner(openOnly: !model.autoHealth.closeSilent, together: model.autoTogether, action: { showAuto = true }, onHide: { model.muteAutoAlert() }) }
                    // « Total depuis toujours en premier » (idée de tio 41) : la carte du total passe devant.
                    if model.stats.widgetTotalFirst { lifetime }
                    today
                    if !foldboardPromoHidden && PromoSlot.shouldShow {
                        ClassicCard {
                            PromoSlotCard { openPromo() } onHide: {
                                PromoSlot.hide()
                                withAnimation { foldboardPromoHidden = true }
                            }
                        }
                    }
                    if !ideasHidden {
                        ClassicCard {
                            IdeasPromo { showIdeas = true } onHide: {
                                IdeasRule.promoHidden = true
                                withAnimation { ideasHidden = true }
                            }
                        }
                    }
                    // Le compte X de Foldly : on l'ouvre ou on ferme la carte, elle ne revient pas.
                    if !followXHidden {
                        ClassicCard {
                            FollowXPromo {
                                openURL(FollowXRule.url)
                                FollowXRule.hidden = true
                                withAnimation { followXHidden = true }
                            } onHide: {
                                FollowXRule.hidden = true
                                withAnimation { followXHidden = true }
                            }
                        }
                    }
                    if !weekHidden && WeekRecapRule.shouldShowCard(model.stats) {
                        ClassicCard {
                            WeekRecapPromo(recap: WeekRecapRule.current(model.stats)) { showWeek = true } onHide: {
                                WeekRecapRule.markSeen(WeekRecapRule.current(model.stats))
                                withAnimation { weekHidden = true }
                            }
                        }
                    }
                    if !monthHidden && MonthRecapRule.shouldShowCard(model.stats) {
                        ClassicCard {
                            MonthRecapPromo(recap: MonthRecapRule.current(model.stats)) { showMonth = true } onHide: {
                                MonthRecapRule.markSeen(MonthRecapRule.current(model.stats))
                                withAnimation { monthHidden = true }
                            }
                        }
                    }
                    if !updateHidden && UpdateCheck.shared.showBanner {
                        ClassicCard {
                            UpdateBanner { UpdateCheck.shared.hide(); withAnimation { updateHidden = true } }
                        }
                    }
                    if !importHidden && ImportPromoRule.shouldShow {
                        ClassicCard {
                            ImportPromo { ImportPromoRule.hide(); importHidden = true; showAdjust = true } onHide: {
                                ImportPromoRule.hide()
                                withAnimation { importHidden = true }
                            }
                        }
                    }
                    if !newYearHidden && NewYearOffer.shouldShow {
                        ClassicCard {
                            NewYearCard(hasPlus: store.hasPlus, price: store.price) { plusReason = .offer } onHide: {
                                NewYearOffer.hide()
                                withAnimation { newYearHidden = true }
                            }
                        }
                    } else if !thanksHidden && Thanks10000.shouldShow {
                        ClassicCard {
                            Thanks10000Card {
                                Thanks10000.hide()
                                withAnimation { thanksHidden = true }
                            }
                        }
                    } else if !giftHidden && GiftOffer.shouldShow(model.stats, hasPlus: store.hasPlus) {
                        ClassicCard {
                            GiftCard {
                                GiftOffer.hide()
                                withAnimation { giftHidden = true }
                            }
                        }
                    } else if !nudgeHidden && PlusNudgeRule.shouldShowCard(model.stats, hasPlus: store.hasPlus) {
                        ClassicCard {
                            PlusNudgeCard(stats: model.stats) { plusReason = .menu } onHide: {
                                PlusNudgeRule.hide()
                                withAnimation { nudgeHidden = true }
                            }
                        }
                    }
                    closedTime
                    if !restPromoHidden && RestPromoRule.shouldShow {
                        ClassicCard {
                            RestPromo { RestPromoRule.hide(); restPromoHidden = true; showSettings = true } onHide: {
                                RestPromoRule.hide()
                                withAnimation { restPromoHidden = true }
                            }
                        }
                    }
                    if !surveyHidden && SurveyRule.shouldShowCard(isTestBuild: store.isTestBuild) {
                        ClassicCard {
                            SurveyPromo { openURL(SurveyRule.url) } onHide: {
                                SurveyRule.hideCard()
                                withAnimation { surveyHidden = true }
                            }
                        }
                    }
                    if !promoHidden && WidgetsPromoRule.shouldShow(installed: widgets.count) {
                        ClassicCard {
                            WidgetsPromo { showWidgets = true } onHide: {
                                WidgetsPromoRule.hide()
                                withAnimation { promoHidden = true }
                            }
                        }
                    }
                    numbers
                    byHour
                    timeOpen
                    week
                    hours
                    if !model.stats.widgetTotalFirst { lifetime }
                    hingeHealth
                    more
                    footnote
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background(Color.dfBackground)
            .navigationTitle(Text("Foldly"))
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    LeaderboardButton(show: $showBoards)
                    Button { showShare = true } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(Text("Share my day"))
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel(Text("Settings"))
                }
            }
        }
        .tint(.dfAccent)
        .modifier(HingeReader { closed, degrees in model.hinge(closed: closed, degrees: degrees) })
        .sheet(isPresented: $showBoards) { LeaderboardView().environment(model).environment(store) }
        .sheet(isPresented: $showIdeas) { IdeasView().environment(model) }
        .sheet(isPresented: $showMarks) { DuoMarksView().environment(model) }
        .sheet(isPresented: $showSettings) {
            SettingsView().environment(model).environment(store)
        }
        .sheet(isPresented: $showAuto) {
            AutoCountView().environment(model)
        }
        .sheet(isPresented: $showWeek, onDismiss: { weekHidden = !WeekRecapRule.shouldShowCard(model.stats) }) {
            WeekRecapView().environment(model)
        }
        .sheet(isPresented: $showWidgets) {
            WidgetsHelpView().environment(model).environment(store)
        }
        .sheet(isPresented: $showMonth, onDismiss: { monthHidden = !MonthRecapRule.shouldShowCard(model.stats) }) {
            if store.hasPlus { MonthRecapView().environment(model) } else { PlusView(reason: Text("The monthly recap is part of Foldly+.")).environment(model).environment(store) }
        }
        .sheet(isPresented: $showHours) {
            if store.hasPlus { HoursSheet().environment(model) } else { PlusView(reason: Text("Your hours are part of Foldly+.")).environment(model).environment(store) }
        }
        .onAppear { widgets.refresh() }
        .sheet(isPresented: $showCertificate) { FoldCertificateView().environment(model).environment(store) }
        .sheet(isPresented: $showShare) {
            ShareDaySheet().environment(model)
        }
        .sheet(isPresented: $showAdjust) {
            AdjustCountView().environment(model)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showHistory) {
            HistoryView().environment(model)
        }
        .sheet(item: $plusReason) { reason in
            PlusView(reason: reason.text(model.stats)).environment(model).environment(store)
        }
        .fullScreenCover(isPresented: $showDemoWidgets) {
            DemoWidgetsView().environment(model)
        }
        .task { await runDemo() }
        .onOpenURL { url in
            if url.host == "certificate" { showCertificate = true }
            if url.host == "automation" { showAuto = true }
            if url.host == "plus" && !store.hasPlus { plusReason = .widget }
            if url.host == "offer" && !store.hasPlus { plusReason = .offer }
            if url.host == "week" { showWeek = true }
            if url.host == "month" { showMonth = true }
            if url.host == "hours" { showHours = true }
            if url.host == "boards" { showBoards = true }
            if url.host == "share" { showShare = true }
            if url.host == "settings" { showSettings = true }
            if url.host == "repos" { model.setRest(true) }
            if url.host == "utilise" { model.setRest(false) }
            if SurveyRule.isAnswerLink(url) {
                SurveyRule.markAnswered()
                withAnimation { surveyHidden = true }
            }
        }
        .task {
            // Une seule fois, après 3 jours suivis : on présente Foldly+ (sans insister).
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            let d = UserDefaults.standard
            if !Demo.seeded && !store.hasPlus && model.stats.daysCounted >= 3 && !d.bool(forKey: "plusPromptShown") {
                d.set(true, forKey: "plusPromptShown")
                plusReason = .tracking
            } else if PlusNudgeRule.claimLimit(model.stats, hasPlus: store.hasPlus) {
                plusReason = .limit
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && plusReason == nil && PlusNudgeRule.claimLimit(model.stats, hasPlus: store.hasPlus) {
                plusReason = .limit
            }
        }
        .onChange(of: model.claps) { _, _ in
            bump = false
            withAnimation(.easeOut(duration: 0.2)) { bump = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                withAnimation(.easeOut(duration: 0.3)) { bump = false }
            }
        }
    }

    // MARK: Mode démo (vidéo)

    private func runDemo() async {
        switch Demo.screen {
        case "history": showHistory = true
        case "widgets", "lock", "allwidgets", "alllock": showDemoWidgets = true
        case "plus": plusReason = .menu
        case "week": showWeek = true
        case "widgetsGallery": showWidgets = true
        case "boards": showBoards = true
        case "hours": showHours = true
        case "month": showMonth = true
        case "share": showShare = true
        case "auto": showAuto = true
        case "marks", "markNew": showMarks = true
        default: break
        }
        let keys = Demo.hinge
        guard !keys.isEmpty else {
            if Demo.screen != nil || Demo.seeded {
                try? await Task.sleep(nanoseconds: UInt64(Demo.delay * 1_000_000_000))
                _ = Demo.markOrigin()
            }
            return
        }
        try? await Task.sleep(nanoseconds: UInt64(Demo.delay * 1_000_000_000))
        let origin = Demo.markOrigin()
        let end = (keys.last?.t ?? 0) + 0.5
        while !Task.isCancelled {
            let t = Date().timeIntervalSince(origin)
            model.hinge(closed: nil, degrees: Demo.angle(at: t, in: keys))
            if t > end { break }
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
    }

    // MARK: Aujourd'hui

    /// Sans limite : la couleur d'accent. Avec une limite : vert d'eau dessous, orange à l'approche (80 %), rouge au-delà.
    private var statusColor: Color {
        let s = model.stats
        let limit = s.activeLimit
        guard limit > 0 else { return .dfAccent }
        if s.today > limit { return .dfOver }
        if Double(s.today) >= 0.8 * Double(limit) { return .dfWarning }
        return .dfAccent
    }

    private var status: Text {
        let s = model.stats
        if s.goalOn {
            let left = s.left()
            if left > 0 { return Text("\(FoldUnit.shown(left)) left today") }
            if left == 0 { return Text("Limit reached") }
            return Text("\(FoldUnit.shown(-left)) over the limit")
        }
        return AverageText.status(today: s.today, average: s.averageRef())
    }

    private var today: some View {
        ClassicCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    ClassicCardTitle(Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide)), symbol: "calendar")
                    Spacer()
                    Button { showAdjust = true } label: {
                        Image(systemName: "pencil")
                            .font(.footnote.weight(.semibold))
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color.dfFill))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.dfAccent)
                    .accessibilityLabel(Text("Adjust the count"))
                }
                // Assez de place : tout sur une ligne, la charnière à droite. Sinon, la charnière passe dessous.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 20) {
                        ring
                        todayStats.fixedSize()
                        Spacer(minLength: 8)
                        hingeGauge
                    }
                    VStack(spacing: 10) {
                        HStack(alignment: .center, spacing: 20) {
                            ring
                            todayStats.layoutPriority(1)
                            Spacer(minLength: 0)
                        }
                        hingeGauge
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(statusColor.opacity(0.15), lineWidth: 14)
            Circle()
                .trim(from: 0, to: model.stats.progress)
                .stroke(statusColor, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.4), value: model.stats.progress)
            VStack(spacing: 0) {
                Text("\(FoldUnit.shown(model.stats.today))")
                    .font(.system(size: 40, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.25), value: model.stats.today)
                Text("folds")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 132, height: 132)
        .contentShape(Circle())
        .onLongPressGesture { showAdjust = true }
        .overlay(alignment: .topTrailing) {
            Text("+1")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(statusColor)
                .offset(x: 10, y: bump ? -12 : 0)
                .opacity(bump ? 1 : 0)
                .allowsHitTesting(false)
        }
    }

    private var todayStats: some View {
        VStack(alignment: .leading, spacing: 10) {
            status
                .font(.headline)
                .foregroundStyle(statusColor)
            if model.stats.goalOn {
                stat(Text("Daily limit"), "\(FoldUnit.shown(model.stats.goal))")
            } else {
                stat(Text("Daily average"), model.stats.averageRef().map { "\($0)" } ?? "—")
            }
            stat(Text("Yesterday"), "\(model.stats.yesterday())")
        }
    }

    private var hingeGauge: some View {
        VStack(spacing: 4) {
            HingeGauge(openness: openness)
                .frame(width: 96, height: 60)
            Group {
                if model.hasHinge, let d = model.degrees {
                    Text("\(Int(d.rounded()))°").monospacedDigit()
                } else {
                    Text("Tap to count")
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
        }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !model.hasHinge else { return }
                        // Sans charnière : on touche le Duo pour compter.
                        withAnimation(.easeIn(duration: 0.12)) { tapOpen = 0 }
                        model.clap()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                            withAnimation(.easeOut(duration: 0.3)) { tapOpen = 0.62 }
                        }
                    }
    }

    private func stat(_ title: Text, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        }
    }

    // MARK: Les chiffres

    private var numbers: some View {
        let d = model.stats.day()
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            tile(Text("Closed today"), value: FoldUnit.shown(d.closes), symbol: "rectangle.compress.vertical")
            tile(Text("Opened today"), value: d.opens, symbol: "rectangle.expand.vertical")
            tile(Text("Last 7 days"), value: model.stats.weekTotal, symbol: "calendar")
            tile(model.stats.duoSince == nil ? Text("All time") : Text("This Duo"), value: FoldUnit.shown(model.stats.duoCloses), symbol: "sum")
            tile(Text("Quick checks"), value: model.stats.peeks(), symbol: "eye")
            TimelineView(.periodic(from: .now, by: 60)) { context in
                tile(Text("Longest break"), text: Self.duration(model.stats.longestBreak(now: context.date)), symbol: "moon.zzz")
            }
        }
    }

    private func tile(_ title: Text, value: Int, symbol: String) -> some View {
        tile(title, text: "\(value)", symbol: symbol)
    }

    private func tile(_ title: Text, text: String, symbol: String) -> some View {
        ClassicCard {
            VStack(alignment: .leading, spacing: 6) {
                Label { title } icon: { Image(systemName: symbol).foregroundStyle(Color.dfAccent) }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(text)
                    .font(.system(size: 26, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Temps ouvert

    static func duration(_ t: TimeInterval) -> String {
        let minutes = Int(t / 60)
        let allowed: Set<Duration.UnitsFormatStyle.Unit> = minutes >= 60 ? [.hours, .minutes] : [.minutes]
        return Duration.seconds(Double(minutes * 60)).formatted(.units(allowed: allowed, width: .abbreviated))
    }

    private var timeOpen: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let s = model.stats
            let week = s.lastWeek(now: now).map { (date: $0.date, hours: s.openTime($0.date, now: now) / 3600) }
            ClassicCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        ClassicCardTitle(Text("Time open"), symbol: "hourglass")
                        Spacer()
                        if s.openSince != nil {
                            Label { Text("Open now") } icon: { Circle().fill(Color.dfAccent).frame(width: 7, height: 7) }
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Self.duration(s.openTime(now, now: now)))
                                .font(.system(size: 28, weight: .bold))
                                .monospacedDigit()
                            Text("today").font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(Self.duration(s.openTime(Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now, now: now)))
                                .font(.headline)
                                .monospacedDigit()
                            Text("yesterday").font(.footnote).foregroundStyle(.secondary)
                        }
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(Self.duration(s.averageOpen(days: 7, now: now)))
                                .font(.headline)
                                .monospacedDigit()
                            Text("per day, 7 days").font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.leading, 14)
                    }
                    if s.restTime(now, now: now) >= 60 {
                        Text("Not counted: \(Self.duration(s.restTime(now, now: now))) at rest today")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    // Le mode Repos (raccourci) est allumé : on le dit, et on peut l'arrêter d'ici. S'il reste allumé par
                    // erreur (le raccourci « Foldly utilisé » n'est pas passé), tout le temps ouvert tombe à 0.
                    if s.isResting(now) {
                        Button { model.setRest(false) } label: {
                            Text("Rest mode is on. Tap to end it.").font(.footnote.weight(.medium))
                        }
                    }
                    Chart {
                        ForEach(0..<week.count, id: \.self) { i in
                            BarMark(x: .value("Day", week[i].date, unit: .day), y: .value("Hours", week[i].hours))
                                .foregroundStyle(Color.dfAccent.opacity(i == week.count - 1 ? 1 : 0.55))
                                .cornerRadius(4)
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day)) { _ in
                            AxisValueLabel(format: .dateTime.weekday(.narrow))
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { value in
                            AxisGridLine()
                            AxisValueLabel {
                                if let h = value.as(Double.self) { Text("\(Int(h)) h") }
                            }
                        }
                    }
                    .frame(height: 110)
                    if s.autoLast == nil {
                        Text("Measured only while Foldly is on screen. Set up the two Shortcuts automations to measure all day.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: La semaine

    private var week: some View {
        ClassicCard {
            VStack(alignment: .leading, spacing: 12) {
                ClassicCardTitle(Text("This week"), symbol: "chart.bar.fill")
                ClapetWeekChart(days: model.stats.lastWeek(), goal: model.stats.activeLimit, average: model.stats.averageRef(),
                                measuresClosed: model.stats.autoLast != nil) { date in
                    (model.stats.openTime(date), model.stats.closedTime(date))
                }
                RecapLinks { showWeek = true } onMonth: { showMonth = true }
            }
        }
    }

    // MARK: Tes heures

    private var hours: some View {
        ClassicCard {
            VStack(alignment: .leading, spacing: 12) {
                ClassicCardTitle(Text("Your hours"), symbol: "clock.badge.checkmark")
                HoursContent(stats: model.stats)
            }
        }
    }

    // MARK: Heure par heure

    private var byHour: some View {
        ClassicCard {
            VStack(alignment: .leading, spacing: 12) {
                ClassicCardTitle(Text("Today by hour"), symbol: "clock.fill")
                TodayByHour(stats: model.stats)
            }
        }
    }

    // MARK: Depuis le début (paliers)

    private var lifetime: some View {
        let level = model.stats.level
        let total = model.stats.totalCloses
        return ClassicCard {
            VStack(alignment: .leading, spacing: 10) {
                ClassicCardTitle(Text("Lifetime"), symbol: "infinity")
                HStack(alignment: .firstTextBaseline) {
                    Text("\(FoldUnit.shown(total))")
                        .font(.system(size: 30, weight: .bold))
                        .monospacedDigit()
                    Text("folds")
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let next = level.next {
                        Text("Next milestone: \(FoldUnit.shown(next))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                ProgressView(value: level.progress(total))
                    .tint(.dfAccent)
                if let next = level.next {
                    Text("\(FoldUnit.shown(next - total)) folds to the next milestone")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                LifetimeHoursRow(stats: model.stats)
                    .padding(.top, 4)
            }
        }
    }

    // MARK: Comptage automatique

    private var autoBanner: some View {
        Button { showAuto = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "bolt.badge.automatic.fill")
                    .font(.title2)
                    .foregroundStyle(Color.dfAccent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Count even when the app is closed")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Set up the Shortcuts automation in one minute.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.dfAccent.opacity(0.12)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Historique et alertes

    private var closedTime: some View {
        ClassicCard {
            VStack(alignment: .leading, spacing: 10) {
                ClassicCardTitle(Text("Time closed"), symbol: "moon.zzz.fill")
                ClosedTimeContent(stats: model.stats)
            }
        }
    }

    private var hingeHealth: some View {
        ClassicCard {
            VStack(alignment: .leading, spacing: 10) {
                ClassicCardTitle(Text("Hinge & crease"), symbol: "shield.lefthalf.filled")
                HingeHealthContent(stats: model.stats)
            }
        }
    }

    private var more: some View {
        VStack(spacing: 0) {
            row("bolt.badge.automatic", Text("Automatic counting"),
                model.stats.autoLast == nil ? Text("Off: counts only while the app is on screen")
                    : model.autoTogether ? Text("Fix automatic counting") : model.autoSilent ? Text("Not answering: tap to check") : Text("On, with Shortcuts"),
                locked: false) {
                showAuto = true
            }
            Divider().padding(.leading, 52)
            row("pencil", Text("Adjust the count"), Text("Type today's folds or your lifetime total"), locked: false) {
                showAdjust = true
            }
            Divider().padding(.leading, 52)
            row("square.grid.2x2", Text("Widgets"), widgetsDetail(widgets.count), locked: false) {
                showWidgets = true
            }
            Divider().padding(.leading, 52)
            row("square.and.arrow.up", Text("Share my day"), Text("A card for your stories and messages"), locked: false) {
                showShare = true
            }
            Divider().padding(.leading, 52)
            row("dot.radiowaves.left.and.right", Text("Live counter"),
                liveOn ? Text("On the Lock Screen") : Text("Folds today, right on the Lock Screen"), locked: false) {
                if !store.hasPlus { plusReason = .menu } else if liveOn { LiveCounter.stop(); liveOn = false } else { liveOn = LiveCounter.start(model.stats) }
            }
            Divider().padding(.leading, 52)
            row("chart.bar.doc.horizontal", Text("Weekly recap"), Text("Your week, compared with the week before"), locked: false) {
                showWeek = true
            }
            Divider().padding(.leading, 52)
            row("calendar.badge.checkmark", Text("Monthly recap"), Text("Your month, compared with the month before"), locked: false) {
                showMonth = true
            }
            Divider().padding(.leading, 52)
            row("calendar", Text("History"), Text("30 days, 12 months, records"), locked: !store.hasPlus) {
                if store.hasPlus { showHistory = true } else { plusReason = .history }
            }
            Divider().padding(.leading, 52)
            row("target", Text("Daily limit"),
                model.stats.goalOn ? Text("On: \(FoldUnit.shown(model.stats.goal)) a day") : Text("Off: each day is compared with your average"),
                locked: false) {
                showSettings = true
            }
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.dfCard))
    }

    private func row(_ symbol: String, _ title: Text, _ detail: Text, locked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.dfAccent)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    title.font(.body).foregroundStyle(.primary)
                    detail.font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                if locked { PlusBadge() }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var footnote: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.hasHinge {
                Text("Without the automation, Foldly counts only while it's on screen, on the inner or the outer display.")
            } else {
                Text("No hinge here: tap the phone drawing to count.")
            }
            Text("Add the widgets from your Home Screen or Lock Screen: touch and hold, Edit, then Foldly.")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }
}

/// Les 7 derniers jours en barres. Avec une limite : rouge au-dessus, la limite en pointillés.
/// Sans limite : la moyenne en pointillés. Un toucher affiche les plis et le temps de ce jour.
struct ClapetWeekChart: View {
    let days: [(date: Date, closes: Int)]
    let goal: Int
    var average: Int? = nil
    /// Faux : le temps fermé n'est pas mesuré (pas d'automatisations). On affiche « — ».
    var measuresClosed = true
    var time: (Date) -> (open: TimeInterval, closed: TimeInterval) = { _ in (0, 0) }
    @State private var selected: Date? = nil

    var body: some View {
        let picked = nearestChartDay(selected, days) { $0.date }
        return VStack(alignment: .leading, spacing: 8) {
            if let picked {
                let span = time(picked.date)
                BarValueCallout(title: Text(picked.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day()),
                                folds: picked.closes,
                                open: span.open,
                                closed: span.closed,
                                measuredClosed: measuresClosed || span.closed > 0)
            } else {
                Text("Touch a bar to see the exact time and the fold count.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Chart {
                ForEach(0..<days.count, id: \.self) { i in
                    let on = picked.map { Calendar.current.isDate($0.date, inSameDayAs: days[i].date) } ?? false
                    BarMark(x: .value("Day", days[i].date, unit: .day),
                            y: .value("Folds", FoldUnit.shown(days[i].closes)))
                        .foregroundStyle((goal > 0 && days[i].closes > goal ? Color.dfOver : Color.dfAccent).opacity(on || i == days.count - 1 ? 1 : 0.55))
                        .cornerRadius(4)
                }
                if goal > 0 {
                    RuleMark(y: .value("Limit", goal))
                        .foregroundStyle(Color.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                } else if let average, average > 0 {
                    RuleMark(y: .value("Average", average))
                        .foregroundStyle(Color.secondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .modifier(ChartBarSelect(selection: $selected))
            .frame(height: 150)
        }
        .accessibilityHint(Text("Touch a bar to see the exact time and the fold count."))
    }
}

/// Aujourd'hui comparé à la moyenne, quand la limite est désactivée.
enum AverageText {
    static func status(today: Int, average: Int?) -> Text {
        guard let average else { return Text("Your average shows up tomorrow") }
        if today < average { return Text("\(FoldUnit.shown(average - today)) below your average") }
        if today > average { return Text("\(FoldUnit.shown(today - average)) above your average") }
        return Text("Right on your average")
    }
}
