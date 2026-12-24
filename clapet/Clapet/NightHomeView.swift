import Charts
import SwiftUI
import WidgetKit

// MARK: - Le look « Nuit »
//
// Sombre et sobre : un fond vert-noir, des cartes cerclées d'un filet, des tuiles pleines,
// de grands chiffres fins, deux onglets (Aujourd'hui, Semaine). Couleurs : voir Look.swift.


/// Une carte : cerclée d'un filet, ou pleine (`filled`) pour les tuiles.
struct Card<Content: View>: View {
    let filled: Bool
    let content: Content

    init(filled: Bool = false, @ViewBuilder content: () -> Content) {
        self.filled = filled
        self.content = content()
    }

    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(filled ? Color.dfCard : Color.clear))
            .overlay {
                if !filled {
                    RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.dfOutline, lineWidth: 1)
                }
            }
    }
}

/// Le titre d'une carte.
struct CardTitle: View {
    let text: Text

    init(_ text: Text, symbol: String? = nil) {
        self.text = text
    }

    var body: some View {
        text
            .font(.title3.weight(.semibold))
            .foregroundStyle(.primary)
    }
}

struct NightHomeView: View {
    @Environment(ClapetModel.self) private var model
    @Environment(ClapetStore.self) private var store
    @State private var showSettings = false
    @State private var restPromoHidden = false
    @State private var foldboardPromoHidden = false
    @State private var ideasHidden = IdeasRule.promoHidden
    @State private var followXHidden = FollowXRule.hidden
    @State private var showIdeas = false
    @State private var showBoards = false
    @State private var showHistory = false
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
    @State private var liveOn = LiveCounter.isOn
    @State private var showWidgets = false
    @State private var widgets = InstalledWidgets.shared
    @State private var promoHidden = false
    @State private var surveyHidden = false
    @State private var nudgeHidden = false
    @State private var giftHidden = false
    @State private var thanksHidden = false
    @State private var newYearHidden = false
    @State private var importHidden = false
    @State private var updateHidden = false
    @Environment(\.openURL) private var openURL
    @State private var bump = false
    @State private var weekBarSelection: Date? = nil
    /// Sans charnière : l'angle du dessin, qu'on « ferme » d'un toucher.
    @State private var tapAngle = 112.0

    /// Sous cet angle, le Duo est fermé (voir ClapetModel.hinge).
    private let closedBelow = 12

    private enum Page: Hashable { case today, week }
    @State private var page: Page = .today
    @Namespace private var tabSpace

    var body: some View {
        // Deux onglets en haut : Aujourd'hui et Semaine (on peut aussi glisser de l'un à l'autre).
        // Les icônes (classements, partage, réglages, menu) vont dans la barre du système, comme le thème
        // Classique : sur l'écran extérieur du Duo, elles se rangent à droite sous l'heure et la batterie.
        NavigationStack {
        VStack(spacing: 0) {
            // Une seule page (retour d'un testeur : le Moderne cachait la moitié des infos dans l'onglet Semaine).
            ScrollView {
                pane {
                    todayPane
                    Text("This week")
                        .font(.title2.weight(.semibold))
                        .padding(.top, 14)
                    weekPane
                }
            }
        }
        .background(DFBackdrop(degrees: model.degrees).ignoresSafeArea())
        .navigationTitle(Text("Foldly"))
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar { ToolbarItemGroup(placement: .topBarTrailing) { barIcons } }
        }
        .tint(.dfAccent)
        .modifier(HingeReader { closed, degrees in model.hinge(closed: closed, degrees: degrees) })
        .sheet(isPresented: $showBoards) { LeaderboardView().environment(model).environment(store) }
        .sheet(isPresented: $showIdeas) { IdeasView().environment(model) }
        .sheet(isPresented: $showSettings) {
            SettingsView().environment(model).environment(store)
        }
        .sheet(isPresented: $showAuto) {
            AutoCountView().environment(model)
        }
        .sheet(isPresented: $showWeek, onDismiss: { weekHidden = !WeekRecapRule.shouldShowCard(model.stats) }) {
            WeekRecapView().environment(model)
        }
        .sheet(isPresented: $showCertificate) { FoldCertificateView().environment(model).environment(store) }
        .sheet(isPresented: $showShare) {
            ShareDaySheet().environment(model)
        }
        .sheet(isPresented: $showMonth, onDismiss: { monthHidden = !MonthRecapRule.shouldShowCard(model.stats) }) {
            if store.hasPlus { MonthRecapView().environment(model) } else { PlusView(reason: Text("The monthly recap is part of Foldly+.")).environment(model).environment(store) }
        }
        .sheet(isPresented: $showHours) {
            if store.hasPlus { HoursSheet().environment(model) } else { PlusView(reason: Text("Your hours are part of Foldly+.")).environment(model).environment(store) }
        }
        .sheet(isPresented: $showAdjust) {
            AdjustCountView().environment(model)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showWidgets) {
            WidgetsHelpView().environment(model).environment(store)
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
        .onAppear { widgets.refresh() }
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

    private func pane<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            content()
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 32)
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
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

    // MARK: En-têtes

    /// Assez de place : onglets + partage + widgets + menu. Écran étroit (extérieur) : partage et widgets passent dans le menu.
    /// Les icônes du haut, dans la barre du système.
    @ViewBuilder private var barIcons: some View {
        LeaderboardButton(show: $showBoards)
        Button { showShare = true } label: { Image(systemName: "square.and.arrow.up") }
            .accessibilityLabel(Text("Share my day"))
        Button { showSettings = true } label: { Image(systemName: "gearshape") }
            .accessibilityLabel(Text("Settings"))
        Menu {
            Button {
                if store.hasPlus { showHistory = true } else { plusReason = .history }
            } label: { Label { Text("History") } icon: { Image(systemName: "calendar") } }
            Button { showWeek = true } label: { Label { Text("Weekly recap") } icon: { Image(systemName: "chart.bar.doc.horizontal") } }
            Button { showMonth = true } label: { Label { Text("Monthly recap") } icon: { Image(systemName: "calendar.badge.checkmark") } }
            Button { showHours = true } label: { Label { Text("Your hours") } icon: { Image(systemName: "clock.badge.checkmark") } }
            Button { showWidgets = true } label: { Label { Text("Widgets") } icon: { Image(systemName: "square.grid.2x2") } }
            Button { showAdjust = true } label: { Label { Text("Adjust the count") } icon: { Image(systemName: "pencil") } }
        } label: { Image(systemName: "ellipsis.circle") }
        .accessibilityLabel(Text("More"))
    }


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
    private var topBar: some View {
        ViewThatFits(in: .horizontal) {
            bar(compact: false)
            bar(compact: true)
        }
        .foregroundStyle(.primary)
    }

    private func bar(compact: Bool) -> some View {
        HStack(spacing: 2) {
            Text("Foldly")
                .font(.title2.weight(.bold))
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 4)
            LeaderboardButton(show: $showBoards)
                .font(.title3)
                .frame(width: 38, height: 44)
            if !compact {
                Button { showShare = true } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.title3)
                        .frame(width: 38, height: 44)
                }
                .accessibilityLabel(Text("Share my day"))
            }
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.title3)
                    .frame(width: 38, height: 44)
            }
            .accessibilityLabel(Text("Settings"))
            Menu {
                Button {
                    if store.hasPlus { showHistory = true } else { plusReason = .history }
                } label: { Label { Text("History") } icon: { Image(systemName: "calendar") } }
                Button { showWeek = true } label: { Label { Text("Weekly recap") } icon: { Image(systemName: "chart.bar.doc.horizontal") } }
                Button { showMonth = true } label: { Label { Text("Monthly recap") } icon: { Image(systemName: "calendar.badge.checkmark") } }
                Button { showHours = true } label: { Label { Text("Your hours") } icon: { Image(systemName: "clock.badge.checkmark") } }
                Button { showWidgets = true } label: { Label { Text("Widgets") } icon: { Image(systemName: "square.grid.2x2") } }
                if compact {
                    Button { showShare = true } label: { Label { Text("Share my day") } icon: { Image(systemName: "square.and.arrow.up") } }
                }
                Button { showAdjust = true } label: { Label { Text("Adjust the count") } icon: { Image(systemName: "pencil") } }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.title3.weight(.semibold))
                    .rotationEffect(.degrees(90))
                    .frame(width: 34, height: 44)
            }
            .accessibilityLabel(Text("More"))
        }
    }

    private func tab(_ title: Text, _ target: Page) -> some View {
        let selected = page == target
        return Button {
            withAnimation(.easeInOut(duration: 0.25)) { page = target }
        } label: {
            title
                .font(.headline)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .foregroundStyle(selected ? Color.dfBackground : Color.primary.opacity(0.8))
                .background {
                    if selected {
                        Capsule()
                            .fill(Color.dfAccent)
                            .matchedGeometryEffect(id: "tab", in: tabSpace)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Aujourd'hui (volet de gauche)

    private var todayPane: some View {
        let s = model.stats
        return Group {
            Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.title3.weight(.medium))
                .foregroundStyle(Color.primary.opacity(0.85))
                .padding(.top, 8)
            // Sur l'écran extérieur (étroit), la jauge passe sous le nombre : le nombre n'est jamais coupé.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 8) {
                    bigNumber
                        .fixedSize()
                    // La jauge, centrée dans l'espace à droite du nombre.
                    miniGauge
                        .frame(maxWidth: .infinity)
                }
                VStack(alignment: .center, spacing: 10) {
                    bigNumber
                        .frame(maxWidth: .infinity)
                    miniGauge
                        .frame(maxWidth: .infinity)
                }
            }
            trend
            if s.autoLast == nil && !Demo.seeded { autoBanner }
            if model.autoSilent || model.autoTogether { AutoSilentBanner(openOnly: !model.autoHealth.closeSilent, together: model.autoTogether, action: { showAuto = true }, onHide: { model.muteAutoAlert() }) }
            if !foldboardPromoHidden && PromoSlot.shouldShow {
                Card(filled: true) {
                    PromoSlotCard { openPromo() } onHide: {
                        PromoSlot.hide()
                        withAnimation { foldboardPromoHidden = true }
                    }
                }
            }
            if !ideasHidden {
                Card(filled: true) {
                    IdeasPromo { showIdeas = true } onHide: {
                        IdeasRule.promoHidden = true
                        withAnimation { ideasHidden = true }
                    }
                }
            }
            // Le compte X de Foldly : on l'ouvre ou on ferme la carte, elle ne revient pas.
            if !followXHidden {
                Card(filled: true) {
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
            if !weekHidden && WeekRecapRule.shouldShowCard(s) {
                Card(filled: true) {
                    WeekRecapPromo(recap: WeekRecapRule.current(s)) { showWeek = true } onHide: {
                        WeekRecapRule.markSeen(WeekRecapRule.current(s))
                        withAnimation { weekHidden = true }
                    }
                }
            }
            if !monthHidden && MonthRecapRule.shouldShowCard(s) {
                Card(filled: true) {
                    MonthRecapPromo(recap: MonthRecapRule.current(s)) { showMonth = true } onHide: {
                        MonthRecapRule.markSeen(MonthRecapRule.current(s))
                        withAnimation { monthHidden = true }
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    CardTitle(Text("Time closed"))
                    ClosedTimeContent(stats: model.stats)
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    CardTitle(Text("Today by hour"))
                    TodayByHour(stats: model.stats)
                }
            }
            if !updateHidden && UpdateCheck.shared.showBanner {
                Card(filled: true) {
                    UpdateBanner { UpdateCheck.shared.hide(); withAnimation { updateHidden = true } }
                }
            }
            if !importHidden && ImportPromoRule.shouldShow {
                Card(filled: true) {
                    ImportPromo { ImportPromoRule.hide(); importHidden = true; showAdjust = true } onHide: {
                        ImportPromoRule.hide()
                        withAnimation { importHidden = true }
                    }
                }
            }
            if !newYearHidden && NewYearOffer.shouldShow {
                Card(filled: true) {
                    NewYearCard(hasPlus: store.hasPlus, price: store.price) { plusReason = .offer } onHide: {
                        NewYearOffer.hide()
                        withAnimation { newYearHidden = true }
                    }
                }
            } else if !thanksHidden && Thanks10000.shouldShow {
                Card(filled: true) {
                    Thanks10000Card {
                        Thanks10000.hide()
                        withAnimation { thanksHidden = true }
                    }
                }
            } else if !giftHidden && GiftOffer.shouldShow(model.stats, hasPlus: store.hasPlus) {
                Card(filled: true) {
                    GiftCard {
                        GiftOffer.hide()
                        withAnimation { giftHidden = true }
                    }
                }
            } else if !nudgeHidden && PlusNudgeRule.shouldShowCard(model.stats, hasPlus: store.hasPlus) {
                Card(filled: true) {
                    PlusNudgeCard(stats: model.stats) { plusReason = .menu } onHide: {
                        PlusNudgeRule.hide()
                        withAnimation { nudgeHidden = true }
                    }
                }
            }
            if !restPromoHidden && RestPromoRule.shouldShow {
                Card(filled: true) {
                    RestPromo { RestPromoRule.hide(); restPromoHidden = true; showSettings = true } onHide: {
                        RestPromoRule.hide()
                        withAnimation { restPromoHidden = true }
                    }
                }
            }
            if !surveyHidden && SurveyRule.shouldShowCard(isTestBuild: store.isTestBuild) {
                Card(filled: true) {
                    SurveyPromo { openURL(SurveyRule.url) } onHide: {
                        SurveyRule.hideCard()
                        withAnimation { surveyHidden = true }
                    }
                }
            }
            if !promoHidden && WidgetsPromoRule.shouldShow(installed: widgets.count) {
                Card(filled: true) {
                    WidgetsPromo { showWidgets = true } onHide: {
                        WidgetsPromoRule.hide()
                        withAnimation { promoHidden = true }
                    }
                }
            }
            tiles
            timeOpen
            more
            footnote
        }
    }

    private var bigNumber: some View {
        let totalFirst = model.stats.widgetTotalFirst
        return VStack(alignment: .leading, spacing: 2) {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(FoldUnit.shown(totalFirst ? model.stats.totalCloses : model.stats.today))")
                .font(.system(size: 112, weight: .light, design: DFLook.current == .aurora ? .rounded : .default))
                .monospacedDigit()
                .foregroundStyle(DFLook.current == .aurora ? AnyShapeStyle(Aurora.glow) : AnyShapeStyle(.primary))
                .shadow(color: DFLook.current == .aurora ? Aurora.teal.opacity(0.55) : .clear, radius: 18)
                .contentTransition(.numericText())
                .animation(.easeOut(duration: 0.25), value: model.stats.totalCloses)
                .overlay(alignment: .topTrailing) {
                    Text("+1")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.dfAccent)
                        .offset(x: 26, y: bump ? 0 : 14)
                        .opacity(bump ? 1 : 0)
                        .allowsHitTesting(false)
                }
            (totalFirst ? Text("in total") : Text("folds"))
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
            if totalFirst {
                Text("\(FoldUnit.shown(model.stats.today)) today")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .contentShape(Rectangle())
        .onLongPressGesture { showAdjust = true }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Touch and hold to adjust the count"))
    }

    /// Aujourd'hui comparé à la moyenne des 30 derniers jours.
    private var trend: some View {
        let s = model.stats
        let today = s.today
        let symbol: String
        let color: Color
        let text: Text
        if let avg = s.recentAverage().map({ Int($0.rounded()) }) {
            let diff = today - avg
            if diff < 0 {
                symbol = "chart.line.downtrend.xyaxis"; color = .dfAccent
                text = Text("\(FoldUnit.shown(-diff)) below your \(FoldUnit.shown(avg))/day average")
            } else if diff > 0 {
                symbol = "chart.line.uptrend.xyaxis"; color = s.goalOn ? .dfWarning : .dfAccent
                text = Text("\(FoldUnit.shown(diff)) above your \(FoldUnit.shown(avg))/day average")
            } else {
                symbol = "chart.line.flattrend.xyaxis"; color = .dfAccent
                text = Text("Right on your \(FoldUnit.shown(avg))/day average")
            }
        } else {
            symbol = "chart.line.flattrend.xyaxis"; color = .dfAccent
            text = Text("Your daily average shows up tomorrow")
        }
        return HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(color)
            text
                .font(.title3)
                .foregroundStyle(Color.primary.opacity(0.85))
        }
    }

    // MARK: La charnière

    private var angle: Double { model.degrees ?? tapAngle }

    private var miniGauge: some View {
        VStack(spacing: 4) {
            HingeArc(degrees: angle, closedBelow: Double(closedBelow), line: 13)
                .frame(width: 176, height: 96)
                .overlay(alignment: .bottom) {
                    Text("\(Int(angle.rounded()))°")
                        .font(.system(size: 34, weight: .light))
                        .monospacedDigit()
                }
            hingeStatus
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(width: 184)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard !model.hasHinge else { return }
            // Sans charnière : on touche pour compter, la jauge se ferme puis se rouvre.
            withAnimation(.easeIn(duration: 0.12)) { tapAngle = 0 }
            model.clap()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                withAnimation(.easeOut(duration: 0.35)) { tapAngle = 112 }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var hingeStatus: Text {
        if !model.hasHinge { return Text("Tap to count") }
        if model.isClosed { return Text("Folded") }
        return Text("Counts below \(closedBelow)°")
    }

    // MARK: Les tuiles

    private var tiles: some View {
        let s = model.stats
        let left = s.left()
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            tile(s.duoSince == nil ? Text("All time") : Text("This Duo"), "\(FoldUnit.shown(s.duoCloses))")
            tile(Text("Last 7 days"), "\(s.weekTotal)")
            tile(Text("Opened today"), "\(s.day().opens)")
            if s.goalOn {
                tile(Text("Daily limit"), "\(FoldUnit.shown(s.goal))",
                     detail: left > 0 ? Text("\(FoldUnit.shown(left)) left today") : (left == 0 ? Text("Limit reached") : Text("\(FoldUnit.shown(-left)) over the limit")),
                     color: statusColor)
            } else {
                tile(Text("Daily average"), s.averageRef().map { "\($0)" } ?? "—", detail: Text("Last 30 days"))
            }
            tile(Text("Quick checks"), "\(s.peeks())", detail: Text("Opened less than 10 s"))
            TimelineView(.periodic(from: .now, by: 60)) { context in
                tile(Text("Longest break"), Self.duration(s.longestBreak(now: context.date)), detail: Text("Kept closed today"))
            }
        }
    }

    /// Sans limite : la couleur d'accent. Avec une limite : vert d'eau dessous, orange à l'approche (80 %), rouge au-delà.
    private var statusColor: Color {
        let s = model.stats
        let limit = s.activeLimit
        guard limit > 0 else { return .dfAccent }
        if s.today > limit { return .dfOver }
        if Double(s.today) >= 0.8 * Double(limit) { return .dfWarning }
        return .dfAccent
    }

    private func tile(_ title: Text, _ value: String, detail: Text? = nil, color: Color = .secondary) -> some View {
        Card(filled: true) {
            VStack(alignment: .leading, spacing: 6) {
                title
                    .font(.headline.weight(.medium))
                    .foregroundStyle(Color.primary.opacity(0.85))
                Text(value)
                    .font(.system(size: 34, weight: .regular))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let detail {
                    detail
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(color)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: La semaine (volet de droite)

    private var weekPane: some View {
        let s = model.stats
        let days = s.lastWeek()
        let total = days.reduce(0) { $0 + $1.closes }
        let perDay = Int((Double(total) / 7).rounded())
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: Date())) ?? Date()
        let range = (start..<max(Date(), start.addingTimeInterval(60))).formatted(.interval.day().month(.abbreviated).year())
        let perDayText = Text("\(FoldUnit.shown(perDay)) per day")
        return Group {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(FoldUnit.shown(total))")
                    .font(.system(size: 76, weight: .light))
                    .monospacedDigit()
                    .lineLimit(1)
                Text("folds · \(range)")
                    .font(.title3)
                    .foregroundStyle(Color.primary.opacity(0.85))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .padding(.top, 6)
            Text("\(perDayText) · \(changeText(s.weekChange()))")
                .font(.title3)
                .foregroundStyle(Color.primary.opacity(0.85))
            weekBars(days, perDay: Double(total) / 7)
            heatmap
            lifetime
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    CardTitle(Text("Hinge & crease"))
                    HingeHealthContent(stats: model.stats)
                }
            }
        }
    }

    private func changeText(_ change: Double?) -> Text {
        guard let change else { return Text("First week") }
        let pct = abs(change).formatted(.percent.precision(.fractionLength(0)))
        if abs(change) < 0.005 { return Text("Same as the previous period") }
        return change > 0 ? Text("\(pct) more than the previous period") : Text("\(pct) less than the previous period")
    }

    private func weekBars(_ days: [(date: Date, closes: Int)], perDay: Double) -> some View {
        let goal = model.stats.activeLimit
        let top = max(1, days.map(\.closes).max() ?? 1, Int(perDay.rounded()))
        let picked = nearestChartDay(weekBarSelection, days) { $0.date }
        let measured = model.stats.autoLast != nil
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                if let picked {
                    let open = model.stats.openTime(picked.date)
                    let closed = model.stats.closedTime(picked.date)
                    BarValueCallout(title: Text(picked.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day()),
                                    folds: picked.closes,
                                    open: open,
                                    closed: closed,
                                    measuredClosed: measured || closed > 0)
                } else {
                    Text("Touch a bar to see the exact time and the fold count.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Chart {
                    ForEach(0..<days.count, id: \.self) { i in
                        let n = days[i].closes
                        let isToday = i == days.count - 1
                        let on = picked.map { Calendar.current.isDate($0.date, inSameDayAs: days[i].date) } ?? false
                        BarMark(x: .value("Day", days[i].date, unit: .day),
                                y: .value("Folds", max(Double(n), Double(top) * 0.018)),
                                width: .ratio(0.8))
                            .foregroundStyle(on || isToday ? Color.dfAccent : (goal > 0 && n > goal ? Color.dfOver.opacity(0.75) : Color.dfBar))
                            .cornerRadius(10)
                            .annotation(position: .top, spacing: 6) {
                                Text("\(n)")
                                    .font(.callout.weight(.medium))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.primary.opacity(0.9))
                            }
                    }
                    if perDay > 0 {
                        RuleMark(y: .value("Average", perDay))
                            .foregroundStyle(Color.white.opacity(0.45))
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [7, 6]))
                    }
                }
                .chartYScale(domain: 0...(Double(top) * 1.22))
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                            .font(.headline)
                            .foregroundStyle(Color.primary.opacity(0.85))
                    }
                }
                .modifier(ChartBarSelect(selection: $weekBarSelection))
                .frame(height: 230)
                Text("Average \(Int(perDay.rounded())) per day")
                    .font(.headline.weight(.regular))
                    .foregroundStyle(Color.primary.opacity(0.85))
            }
        }
    }

    // MARK: Quand on plie (semaine type, heure par heure)

    private var heatmap: some View {
        let s = model.stats
        let grid = s.weekHours.count == 168 ? s.weekHours : Array(repeating: 0, count: 168)
        let top = max(1, grid.max() ?? 1)
        let cal = Calendar.current
        let letters = cal.veryShortStandaloneWeekdaySymbols
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                CardTitle(Text("When you fold"))
                VStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { row in
                        let wd = (cal.firstWeekday - 1 + row) % 7
                        HStack(spacing: 3) {
                            Text(letters.indices.contains(wd) ? letters[wd] : "")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Color.primary.opacity(0.85))
                                .frame(width: 18, alignment: .leading)
                            ForEach(0..<24, id: \.self) { h in
                                let v = grid[wd * 24 + h]
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(v == 0 ? Color.dfFill : Color.dfAccent.opacity(0.16 + 0.84 * Double(v) / Double(top)))
                                    .aspectRatio(1, contentMode: .fit)
                            }
                        }
                    }
                    HStack(spacing: 0) {
                        Color.clear.frame(width: 21, height: 1)
                        ForEach([0, 6, 12, 18], id: \.self) { h in
                            Text(Self.hourLabel(h))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                }
                if let slot = s.busiestSlot {
                    let names = cal.standaloneWeekdaySymbols
                    let day = names.indices.contains(slot.weekday) ? names[slot.weekday] : ""
                    Text("Most folds: \(day), around \(Self.hourLabel(slot.hour))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Fills in as you fold, hour by hour.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    static func hourLabel(_ h: Int) -> String {
        var c = DateComponents()
        c.hour = h
        return (Calendar.current.date(from: c) ?? Date()).formatted(.dateTime.hour())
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
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        CardTitle(Text("Time open"))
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
                                .font(.system(size: 34, weight: .light))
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
                    // Le temps passé ouvert pendant les heures de repos (ou en mode Repos) n'est pas compté : on le dit,
                    // sinon « 0 min » Duo ouvert ne se comprend pas (question d'un utilisateur).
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
                            BarMark(x: .value("Day", week[i].date, unit: .day), y: .value("Hours", week[i].hours), width: .ratio(0.8))
                                .foregroundStyle(i == week.count - 1 ? Color.dfAccent : Color.dfBar)
                                .cornerRadius(6)
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day)) { _ in
                            AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading) { value in
                            AxisGridLine().foregroundStyle(Color.dfFill)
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

    // MARK: Depuis le début (paliers)

    private var lifetime: some View {
        let level = model.stats.level
        let total = model.stats.totalCloses
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                CardTitle(Text("Lifetime"))
                HStack(alignment: .firstTextBaseline) {
                    Text("\(FoldUnit.shown(total))")
                        .font(.system(size: 34, weight: .light))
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
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.dfAccent.opacity(0.12)))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.dfAccent.opacity(0.35), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Réglages rapides

    private var more: some View {
        VStack(spacing: 0) {
            row("bolt.badge.automatic", Text("Automatic counting"),
                model.stats.autoLast == nil ? Text("Off: counts only while the app is on screen")
                    : model.autoTogether ? Text("Fix automatic counting") : model.autoSilent ? Text("Not answering: tap to check") : Text("On, with Shortcuts"),
                locked: false) {
                showAuto = true
            }
            Divider().overlay(Color.dfOutline).padding(.leading, 56)
            row("pencil", Text("Adjust the count"), Text("Type today's folds or your lifetime total"), locked: false) {
                showAdjust = true
            }
            Divider().overlay(Color.dfOutline).padding(.leading, 56)
            row("square.grid.2x2", Text("Widgets"), widgetsDetail(widgets.count), locked: false) {
                showWidgets = true
            }
            Divider().overlay(Color.dfOutline).padding(.leading, 56)
            row("square.and.arrow.up", Text("Share my day"), Text("A card for your stories and messages"), locked: false) {
                showShare = true
            }
            Divider().overlay(Color.dfOutline).padding(.leading, 56)
            row("dot.radiowaves.left.and.right", Text("Live counter"),
                liveOn ? Text("On the Lock Screen") : Text("Folds today, right on the Lock Screen"), locked: false) {
                if liveOn { LiveCounter.stop(); liveOn = false } else { liveOn = LiveCounter.start(model.stats) }
            }
            Divider().overlay(Color.dfOutline).padding(.leading, 56)
            row("chart.bar.doc.horizontal", Text("Weekly recap"), Text("Your week, compared with the week before"), locked: false) {
                showWeek = true
            }
            Divider().overlay(Color.dfOutline).padding(.leading, 56)
            row("calendar", Text("History"), Text("30 days, 12 months, records"), locked: !store.hasPlus) {
                if store.hasPlus { showHistory = true } else { plusReason = .history }
            }
            Divider().overlay(Color.dfOutline).padding(.leading, 56)
            row("target", Text("Daily limit"),
                model.stats.goalOn ? Text("On: \(FoldUnit.shown(model.stats.goal)) a day") : Text("Off: each day is compared with your average"),
                locked: false) {
                showSettings = true
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.dfOutline, lineWidth: 1))
    }

    private func row(_ symbol: String, _ title: Text, _ detail: Text, locked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.dfAccent)
                    .frame(width: 26)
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
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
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

/// La charnière en demi-cercle : à gauche fermé (0°), à droite à plat (180°).
/// Le petit trait marque l'angle sous lequel un pli est compté.
struct HingeArc: View {
    let degrees: Double
    let closedBelow: Double
    var line: CGFloat = 16

    var body: some View {
        GeometryReader { g in
            let line = self.line
            let radius = max(1, min(g.size.width / 2, g.size.height) - line / 2)
            let center = CGPoint(x: g.size.width / 2, y: g.size.height - line / 2)
            let value = min(180, max(0, degrees))
            ZStack {
                arc(0, 180, center, radius)
                    .stroke(Color.dfFill, style: StrokeStyle(lineWidth: line, lineCap: .round))
                arc(0, max(0.5, value), center, radius)
                    .stroke(Color.dfAccent, style: StrokeStyle(lineWidth: line, lineCap: .round))
                Path { p in
                    p.move(to: point(closedBelow, center, radius - line * 0.95))
                    p.addLine(to: point(closedBelow, center, radius + line * 0.95))
                }
                .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }

    private func point(_ hinge: Double, _ c: CGPoint, _ r: CGFloat) -> CGPoint {
        let t = Double.pi - hinge * .pi / 180
        return CGPoint(x: c.x + r * CGFloat(cos(t)), y: c.y - r * CGFloat(sin(t)))
    }

    private func arc(_ from: Double, _ to: Double, _ c: CGPoint, _ r: CGFloat) -> Path {
        Path { p in
            let steps = max(2, Int((to - from) / 2))
            for i in 0...steps {
                let pt = point(from + (to - from) * Double(i) / Double(steps), c, r)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
    }
}

/// Pourquoi l'écran Foldly+ s'ouvre.
enum PlusReason: String, Identifiable {
    case menu, widget, tracking, history, alerts, limit, theme, offer

    var id: String { rawValue }

    func text(_ stats: ClapetStats) -> Text? {
        switch self {
        case .menu: return nil
        case .widget: return Text("This widget is part of Foldly+.")
        case .tracking:
            if let peak = stats.peakHour {
                return Text("Your first 3 days: \(FoldUnit.shown(stats.totalCloses)) folds, your peak is at \(HoursText.hour(peak)). Unlock your trends with Foldly+.")
            }
            return Text("Three days of tracking. Keep an eye on your folds right from your Home Screen.")
        case .alerts: return Text("Limit alerts are part of Foldly+.")
        case .limit: return Text("You went past your limit today. With Foldly+, get a heads-up at 80 % and at 100 %, before it happens.")
        case .history: return Text("Your full history and records are part of Foldly+.")
        case .theme: return Text("The Bento and Atelier themes are part of Foldly+.")
        case .offer:
            // Ses propres chiffres d'abord : c'est ce qu'il débloque.
            if let peak = stats.peakHour {
                return Text("\(FoldUnit.shown(stats.totalCloses)) folds so far, your peak is at \(HoursText.hour(peak)).")
            }
            return Text("\(FoldUnit.shown(stats.totalCloses)) folds so far.")
        }
    }
}
