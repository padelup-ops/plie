import SwiftUI

// Le pacte : où l'on en est, la semaine, le plan de réduction sur 4 semaines (modifiable), puis l'objectif, le duo
// et l'abonnement.

struct PactView: View {
    @Environment(PactStore.self) private var store
    @Environment(Shop.self) private var shop
    @State private var inner: Sheet?

    private var now: Date { Clock.now }

    var body: some View {
        let s = store.state
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("My pact").font(.system(size: 28, weight: .semibold)).tracking(-0.7)
                        Text(started(s)).font(.system(size: 15)).foregroundStyle(Look.grey)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    Spacer()
                    RoundButton(icon: "gearshape", label: "Settings", size: 44) { inner = .settings }
                }
                week(s).padding(.top, 26)
                stats(s).padding(.top, 26)
                plan(s).padding(.top, 30)
                VStack(spacing: 10) {
                    GreyRow(title: "Goal", detail: "\(s.goalName) · \(PactFormat.dollars(s.goalAmount))") { inner = .goal }
                    GreyRow(title: "Duo", detail: duoDetail(s)) { inner = .duo }
                    GreyRow(title: "Widgets", detail: "Home and Lock Screen") { inner = .widgets }
                    GreyRow(title: Brand.plus, detail: plusDetail(s)) { inner = .plus }
                }
                .padding(.top, 30)
                Text("\(Brand.disclaimer) \(Brand.storage) \(Brand.privacy)")
                    .font(.system(size: 13)).foregroundStyle(Look.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 22)
            }
            .padding(.horizontal, 24)
            .padding(.top, 34)
            .padding(.bottom, 30)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Look.paper)
        .foregroundStyle(Look.ink)
        .sheet(item: $inner) { Sheets(sheet: $0) }
    }

    /// « Active », ou l'essai que l'App Store offre à cette personne.
    private func plusDetail(_ s: PactState) -> String {
        if s.plus { return "Active" }
        return shop.offers.compactMap(\.trial).first.map { "\($0) free" } ?? "See plans"
    }

    private func duoDetail(_ s: PactState) -> String {
        guard let duo = s.duo else { return "Invite a partner" }
        return duo.partner.map { "With \($0.displayName)" } ?? "Invite sent"
    }

    private func started(_ s: PactState) -> String {
        guard let start = s.start else { return "" }
        return "Day \(Int(s.elapsedDays(now)) + 1) · started \(start.formatted(.dateTime.month(.abbreviated).day())) · \(s.daysOnPlan(now)) days on plan"
    }

    // MARK: La semaine

    private func week(_ s: PactState) -> some View {
        let lines = s.history(now, days: 7)
        let cal = Calendar.current
        return HStack(spacing: 0) {
            ForEach(-6...0, id: \.self) { n in
                let day = cal.date(byAdding: .day, value: n, to: cal.startOfDay(for: now)) ?? now
                let line = lines.first { cal.isDate($0.day, inSameDayAs: day) }
                VStack(spacing: 9) {
                    DayDot(line: line)
                    Text(day.formatted(.dateTime.weekday(.narrow)))
                        .font(.system(size: 14, weight: n == 0 ? .bold : .regular))
                        .foregroundStyle(n == 0 ? Look.ink : Look.grey)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label(day, line))
            }
        }
    }

    private func label(_ day: Date, _ line: DayLine?) -> String {
        let name = day.formatted(.dateTime.weekday(.wide))
        guard let line else { return "\(name): before your pact" }
        return "\(name): \(line.used) used, limit \(line.limit)"
    }

    // MARK: Les chiffres

    private func stats(_ s: PactState) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                tile(PactFormat.money(s.saved(now)), "saved so far")
                tile(PactFormat.grouped(s.avoided(now)), "pouches skipped")
            }
            if s.has(.fullStats) {
                HStack(spacing: 10) {
                    tile(PactFormat.span(s.bestPouchFreeSeconds(now)), "longest pouch-free")
                    tile("\(s.cravingsBeaten)", "cravings beaten")
                }
                month(s).padding(.top, 16)
            } else {
                locked("Full stats and your last 4 weeks", "Longest streak, cravings beaten and every day of the last month.")
            }
        }
    }

    /// Une porte de PouchPact Premium : ce qu'il y a derrière, et un toucher pour voir l'abonnement.
    private func locked(_ title: String, _ detail: String) -> some View {
        Button { inner = .plus } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(title).font(.system(size: 17, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        PouchBadge(text: Brand.plusShort).scaleEffect(0.82, anchor: .leading).fixedSize()
                    }
                    Text(detail).font(.system(size: 14)).foregroundStyle(Look.grey)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(white: 0.7))
            }
            .foregroundStyle(Look.ink)
            .padding(.horizontal, 18).padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(Press())
    }

    /// Les quatre dernières semaines, jour par jour, de la plus ancienne à la plus récente.
    private func month(_ s: PactState) -> some View {
        let lines = s.history(now, days: 28)
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Last 4 weeks").font(.system(size: 15, weight: .medium)).foregroundStyle(Look.grey)
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        let day = cal.date(byAdding: .day, value: row * 7 + column - 27, to: today) ?? now
                        DayDot(line: lines.first { cal.isDate($0.day, inSameDayAs: day) }, size: 30)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your last 4 weeks: \(lines.filter(\.onPlan).count) days on plan out of \(lines.count)")
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 26, weight: .semibold)).tracking(-0.6).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 14)).foregroundStyle(Look.grey)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.vertical, 16)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    // MARK: Le plan

    private func plan(_ s: PactState) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your plan").font(.system(size: 22, weight: .semibold)).tracking(-0.5)
            HStack(spacing: 6) {
                modeButton("Cold turkey", .coldTurkey, s)
                modeButton("4-week taper", .taper, s)
            }
            .padding(5)
            .background(Capsule().fill(Look.button))
            .padding(.top, 14)

            if s.mode == .taper {
                VStack(spacing: 0) {
                    ForEach(s.weekly.indices, id: \.self) { i in
                        weekRow(i, s)
                        if i < s.weekly.count - 1 { Rectangle().fill(Look.hair).frame(height: 1).padding(.leading, 20) }
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
                .padding(.top, 12)
                Text(planFoot(s))
                    .font(.system(size: 14)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            } else {
                Text("Zero pouches a day. A slip is logged in one tap: your streak restarts, your history and savings stay.")
                    .font(.system(size: 15)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
        }
    }

    private func modeButton(_ title: String, _ mode: QuitMode, _ s: PactState) -> some View {
        Button {
            Feel.press(0.5)
            withAnimation(.smooth(duration: 0.25)) { store.update { $0.setMode(mode, Clock.now) } }
        } label: {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(s.mode == mode ? .white : Look.ink)
                .frame(maxWidth: .infinity).frame(height: 42)
                .background(Capsule().fill(s.mode == mode ? Look.ink : Color.clear))
                .contentShape(Capsule())
        }
        .buttonStyle(Press())
        .accessibilityAddTraits(s.mode == mode ? .isSelected : [])
    }

    private func weekRow(_ i: Int, _ s: PactState) -> some View {
        let current = s.planWeek(now) == i
        let past = (s.planWeek(now) ?? s.weekly.count) > i
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("Week \(i + 1)").font(.system(size: 17, weight: .medium))
                    if current { PouchBadge(text: "Now").scaleEffect(0.82, anchor: .leading) }
                }
                Text(past ? "Done" : "\(s.weekly[i]) a day or fewer").font(.system(size: 14)).foregroundStyle(Look.grey)
            }
            Spacer(minLength: 6)
            RoundButton(icon: "minus", label: "Fewer in week \(i + 1)", size: 38) { change(i, -1) }
                .disabled(past || s.weekly[i] <= 0).opacity(past || s.weekly[i] <= 0 ? 0.35 : 1)
            Text("\(s.weekly[i])")
                .font(.system(size: 22, weight: .semibold)).monospacedDigit()
                .contentTransition(.numericText())
                .frame(width: 34)
            RoundButton(icon: "plus", label: "More in week \(i + 1)", size: 38) { change(i, 1) }
                .disabled(past || s.weekly[i] >= s.pouchesPerDay).opacity(past || s.weekly[i] >= s.pouchesPerDay ? 0.35 : 1)
        }
        .padding(.leading, 20).padding(.trailing, 14)
        .frame(height: 68)
        .opacity(past ? 0.55 : 1)
    }

    private func change(_ i: Int, _ by: Int) {
        // Le plan de base est gratuit ; régler soi-même chaque semaine fait partie de PouchPact Premium.
        guard store.state.has(.customPlan) else {
            inner = .plus
            return
        }
        Feel.press(0.4)
        withAnimation(.smooth(duration: 0.2)) {
            store.update {
                $0.freezePast(Clock.now)
                $0.setWeek(i, $0.weekly[i] + by)
            }
        }
    }

    private func planFoot(_ s: PactState) -> String {
        guard let quit = s.quitDay() else { return "" }
        if s.planWeek(now) == nil { return "The four weeks are done: zero pouches a day from here." }
        let day = "Pouch-free from \(quit.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))."
        guard s.has(.customPlan) else { return "\(day) This is the standard plan for your habit. Setting each week yourself is part of \(Brand.plus)." }
        return "\(day) Use − and + to adjust any week still ahead; a later week is never higher than the one before."
    }
}
