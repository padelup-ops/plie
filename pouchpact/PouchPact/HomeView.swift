import Combine
import SwiftUI

// L'accueil : le porte-monnaie qui se remplit, l'argent mis de côté qui bouge sous les yeux, le SOS envie
// et l'écart honnête d'un seul toucher.

struct HomeView: View {
    @Environment(PactStore.self) private var store
    @Environment(Stage.self) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Binding var sheet: Sheet?
    @Binding var sos: Bool
    var size: CGSize
    var insets: EdgeInsets
    /// Un appui long vient d'ouvrir le menu : le toucher qui suit ne déclare rien.
    @State private var held = false

    private let second = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var geo: Geo { Geo(size: size, top: insets.top, bottom: insets.bottom) }
    private var undoable: Bool { store.undoUntil != nil }

    var body: some View {
        let geo = self.geo
        ZStack(alignment: .topLeading) {
            Look.paper
            table
                .contentShape(Rectangle())
                .gesture(finger)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                .accessibilityAddTraits(.isImage)
            texts(geo)
            bar(geo)
            if stage.menu {
                Color.black.opacity(0.001).onTapGesture { closeMenu() }.accessibilityHidden(true)
                LogMenu(price: store.state.pricePerPouch) { n in
                    closeMenu()
                    log(n)
                }
                .fixedSize()
                .frame(width: geo.plus.x + 36.8, height: geo.plus.y + 34, alignment: .bottomTrailing)
                .transition(.scale(scale: 0.25, anchor: UnitPoint(x: 0.9, y: 0.97)).combined(with: .opacity))
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .onAppear {
            stage.calm = reduceMotion
            stage.layout(geo)
            refresh(animated: false)
        }
        .onChange(of: geo) { _, new in stage.layout(new) }
        .onChange(of: reduceMotion) { _, new in stage.calm = new }
        .onChange(of: store.state) { _, _ in refresh(animated: true) }
        .onReceive(second) { _ in refresh(animated: true) }
        .task(id: store.undoUntil) {
            guard store.undoUntil != nil else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { withAnimation(.smooth(duration: 0.3)) { store.forgetUndo() } }
        }
    }

    /// Ce que le porte-monnaie doit contenir maintenant : un cent de plus y fait tomber une pièce.
    private func refresh(animated: Bool) {
        let s = store.state
        stage.show(s.purse(Clock.now), full: s.billsToGoal + 2, animated: animated)
    }

    // MARK: Le porte-monnaie

    private var table: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !stage.awake)) { time in
            let s = stage.frame(time.date)
            ZStack(alignment: .topLeading) {
                purse(s)
                if !s.tokens.isEmpty {
                    // Ce qui entre ou sort dépasse de la fermeture éclair : dessiné par-dessus, coupé au bord de l'ouverture.
                    ZStack(alignment: .topLeading) {
                        ForEach(s.tokens) { t in
                            MoneyView(bill: t.bill, value: t.value, scale: t.scale, axes: Axes(0, 0, t.angle))
                                .opacity(t.alpha)
                                .position(x: t.x, y: t.y)
                        }
                    }
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .mask { AboveLip(lip: s.lip) }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .id(stage.screen)
    }

    private func purse(_ s: Picture) -> some View {
        Rectangle()
            .fill(.white)
            .frame(width: size.width, height: size.height)
            .colorEffect(ShaderLibrary.pouch(
                .float(1 / displayScale),
                .float4(s.frame.minX, s.frame.minY, s.frame.width, s.frame.height),
                .float4(0, 1, Look.trim, 28),
                .float4(0, 0, 0, 60),
                .float4(0, 0, 0, s.opening),
                .float(0),
                .float(1),
                .floatArray(s.pills.isEmpty ? [0] : s.pills),
                .image(Image("Folds"))))
    }

    // MARK: Les textes

    private func texts(_ geo: Geo) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let now = Clock.now, s = store.state
            let saved = PactFormat.money(s.saved(now))
            ZStack(alignment: .topLeading) {
                // L'argent mis de côté, au cent près : chaque cent gagné fait rouler le dernier chiffre (et tomber une pièce).
                Text(saved)
                    .font(.system(size: 58, weight: .semibold)).tracking(-1.8)
                    .foregroundStyle(Look.ink)
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: false))
                    .animation(.smooth(duration: 0.45), value: saved)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .frame(width: geo.textWidth)
                    .position(geo.money)
                    .accessibilityLabel("\(saved) saved")

                Text(status(s, now))
                    .font(.system(size: 17)).foregroundStyle(Look.grey).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: geo.textWidth)
                    .position(geo.status)

                Text(hint(s, now))
                    .font(.system(size: 13)).foregroundStyle(Look.faint)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: geo.textWidth)
                    .position(geo.hint)
            }
        }
        .allowsHitTesting(false)
    }

    private func status(_ s: PactState, _ now: Date) -> String {
        if let week = s.planWeek(now) {
            return "\(s.used(on: now)) of \(s.limit(on: now)) today · week \(week + 1) of \(s.weekly.count)"
        }
        return "Pouch-free for \(PactFormat.clock(s.pouchFreeSeconds(now)))"
    }

    private func hint(_ s: PactState, _ now: Date) -> String {
        if undoable { return s.planWeek(now) == nil ? "Logged. Your streak restarts, your savings stay." : "Logged. Tap the arrow to undo." }
        if s.goalProgress(now) >= 1 { return "Goal reached. Tap it to start the next one." }
        return Brand.shortDisclaimer
    }

    private func badge(_ s: PactState, _ now: Date) -> String {
        let p = s.goalProgress(now)
        return p >= 1 ? "Goal reached" : "\(Int(p * 100))% of \(PactFormat.dollars(s.goalAmount))"
    }

    private var spoken: String {
        let s = store.state, now = Clock.now
        return "Your money pouch. \(PactFormat.money(s.goalSaved(now))) toward \(s.goalName), \(Int(s.goalProgress(now) * 100)) percent."
    }

    // MARK: Les boutons

    /// Les sept derniers jours, du plus ancien au plus récent.
    private var week: [Bool?] {
        let kept: [Bool?] = store.state.history(Clock.now, days: 7).reversed().map { $0.onPlan }
        return Array(repeating: nil, count: max(0, 7 - kept.count)) + kept
    }

    private func bar(_ geo: Geo) -> some View {
        ZStack(alignment: .topLeading) {
            // L'objectif : on le touche pour le changer.
            TimelineView(.periodic(from: .now, by: 2)) { _ in
                let s = store.state, now = Clock.now
                Button { sheet = .goal } label: {
                    HStack(spacing: 9) {
                        Text(s.goalName)
                            .font(.system(size: 20, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(Look.ink).lineLimit(1).minimumScaleFactor(0.6)
                        PouchBadge(text: badge(s, now)).fixedSize()
                    }
                    .frame(maxWidth: geo.textWidth)
                    .contentShape(Rectangle())
                }
                .buttonStyle(Press())
                .accessibilityHint("Changes your goal")
                .position(geo.goal)
            }

            Button { sheet = .pact } label: {
                ZStack {
                    Circle().fill(Look.button)
                    WeekRing(days: week, size: 64, line: 4.2)
                    Image(systemName: "calendar").font(.system(size: 19, weight: .medium)).foregroundStyle(Look.ink)
                }
                .frame(width: 64, height: 64)
                .contentShape(Circle())
            }
            .buttonStyle(Press())
            .accessibilityLabel("My pact: plan, history and stats")
            .position(geo.ring)
            caption("My pact").position(x: geo.ring.x, y: geo.caption)

            Button("Craving SOS") {
                Feel.press(0.8)
                sos = true
            }
            .buttonStyle(BlackCapsule(width: geo.actionWidth))
            .accessibilityHint("Sixty seconds of guided breathing")
            .position(geo.action)

            // Un toucher : un sachet, annulable quelques secondes. Un appui long : plusieurs d'un coup.
            RoundButton(icon: undoable ? "arrow.uturn.backward" : "plus", label: logLabel) { side() }
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in hold() })
                .accessibilityHint(undoable ? "" : "Touch and hold to log several")
                .position(geo.plus)
            caption(logLabel).position(x: geo.plus.x, y: geo.caption)
        }
    }

    /// Ce que fait le bouton « + », en clair : en arrêt net un sachet est un écart, pendant la réduction il compte dans le plan.
    private var logLabel: String {
        if undoable { return "Undo" }
        return store.state.planWeek(Clock.now) == nil ? "Log a slip" : "Log a pouch"
    }

    /// Le libellé sous un bouton rond : personne ne doit deviner ce qu'il fait.
    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium)).foregroundStyle(Look.grey)
            .lineLimit(1).fixedSize()
            .contentTransition(.opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func side() {
        if held { held = false; return }
        if stage.menu { closeMenu(); return }
        if undoable {
            Feel.press(0.7)
            withAnimation(.smooth(duration: 0.3)) { store.undo() }
            return
        }
        log(1)
    }

    private func hold() {
        guard !undoable, !stage.menu else { return }
        held = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { held = false }
        Feel.press(0.6)
        withAnimation(.spring(duration: 0.42, bounce: 0.22)) { stage.menu = true }
    }

    private func log(_ count: Int) {
        Feel.press(0.7)
        withAnimation(.smooth(duration: 0.3)) { store.log(count) }
    }

    private func closeMenu() { withAnimation(.spring(duration: 0.3)) { stage.menu = false } }

    // MARK: Gestes

    private var finger: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { stage.touch($0.location) }
            .onEnded { _ in stage.touch(nil) }
    }
}

/// Plusieurs sachets d'un coup, sur un verre dépoli (le menu « plus tard » d'Hélium).
struct LogMenu: View {
    var price: Double
    var pick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Log pouches").font(.system(size: 13, weight: .medium)).foregroundStyle(Look.grey).padding(.bottom, 2)
            ForEach([3, 2, 1], id: \.self) { n in
                Button { pick(n) } label: { line(n) }
            }
        }
        .buttonStyle(Press())
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(minWidth: 230, alignment: .leading)
        .fixedSize()
        .background {
            RoundedRectangle(cornerRadius: 36, style: .continuous).fill(.ultraThinMaterial)
            RoundedRectangle(cornerRadius: 36, style: .continuous).fill(.white.opacity(0.35))
            RoundedRectangle(cornerRadius: 36, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.16), radius: 26, y: 10)
        .environment(\.colorScheme, .light)
    }

    private func line(_ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(n == 1 ? "1 pouch" : "\(n) pouches").font(.system(size: 17, weight: .medium)).foregroundStyle(Look.ink)
            Text("\(PactFormat.money(Double(n) * price)) off your savings").font(.system(size: 14)).foregroundStyle(Look.grey)
        }
        .frame(minWidth: 190, minHeight: 54, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Ce qui s'ouvre par-dessus.
enum Sheet: String, Identifiable {
    case pact, goal, duo, plus, widgets, settings, privacy
    var id: String { rawValue }
}

struct Sheets: View {
    var sheet: Sheet
    var body: some View {
        Group {
            switch sheet {
            case .pact: PactView().presentationCornerRadius(40)
            case .goal: GoalView()
            case .duo: DuoView()
            case .plus: PaywallView()
            case .widgets: WidgetsView()
            case .settings: SettingsView()
            case .privacy: PrivacyView()
            }
        }
        .presentationDragIndicator(.visible)
        .environment(\.colorScheme, .light)
    }
}
