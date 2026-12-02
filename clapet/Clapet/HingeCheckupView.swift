import SwiftUI
import UserNotifications

/// Le bilan de santé de la charnière : trois gestes guidés, mesurés avec l'angle de la charnière, comparés au premier bilan.
struct HingeCheckupView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ClapetModel.self) private var model
    @Environment(ClapetStore.self) private var store
    @State private var showPlus = false

    private var canRun: Bool { HingeCheckup.canRun(count: history.count, hasPlus: store.hasPlus) }

    enum Step: Equatable { case intro, close, open, stand, result }

    @State private var step: Step = .intro
    @State private var angle: Double?
    @State private var isClosed: Bool?
    @State private var heard = false
    @State private var history = HingeCheckup.load()
    @State private var result: HingeCheckup?
    @State private var tooFast = false

    // Mesures en cours
    @State private var closedSince: Date?
    @State private var closedReadings: [Double] = []
    @State private var measuredClosed = 0.0
    @State private var t0 = Date()
    @State private var opening: [(t: Double, deg: Double)] = []
    @State private var measured: (flat: Double, jump: Double)?
    @State private var flatSince: Date?
    @State private var standSince: Date?
    @State private var standReadings: [Double] = []
    @State private var countdown = 10

    private let tick = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            List {
                switch step {
                case .intro: intro
                case .close, .open, .stand: running
                case .result: results
                }
                if step == .intro || step == .result, history.count > 1 { past }
            }
            .navigationTitle(Text("Hinge check-up"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Done") }
                }
            }
        }
        .tint(.dfAccent)
        .sheet(isPresented: $showPlus) { PlusView().environment(model).environment(store) }
        .modifier(HingeReader { closed, degrees in
            heard = true
            isClosed = closed
            angle = degrees
            if let degrees { feed(closed: closed, degrees: degrees) }
        })
        .onReceive(tick) { _ in advance() }
    }

    // MARK: Écrans

    private var intro: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "stethoscope")
                    .font(.largeTitle)
                    .foregroundStyle(Color.dfAccent)
                Text("A 30-second test, once a month: Foldly measures how your hinge moves and compares it with your first check-up.")
                    .font(.headline)
                Text("It spots changes in how your hinge closes, opens flat and holds its position. It can't predict how long your hinge will last: Apple doesn't publish a fold rating.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            if heard && angle == nil {
                Label { Text("This check-up needs an iPhone Duo.") } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                    .foregroundStyle(.orange)
            } else if canRun {
                Button { start() } label: {
                    Label { Text("Start the check-up") } icon: { Image(systemName: "play.fill") }
                }
                if !store.hasPlus {
                    Text("Free check-ups left: \(HingeCheckup.freeLeft(history.count))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                plusOffer
            }
        }
    }

    /// L'essai est fini : Foldly+ pour continuer (les bilans passés restent visibles).
    private var plusOffer: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your free check-ups are used. Unlock Foldly+ to keep checking your hinge every month.")
                .font(.subheadline)
            Button { showPlus = true } label: {
                HStack { Text("Unlock Foldly+"); Spacer(); PlusBadge() }
            }
        }
        .padding(.vertical, 4)
    }

    private var running: some View {
        Section {
            VStack(spacing: 16) {
                Text("Step \(stepNumber) of 3")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(verbatim: angle.map { "\(Int($0.rounded()))°" } ?? "—")
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Group {
                    switch step {
                    case .close: Text("Close your Duo completely and keep it closed for 2 seconds.")
                    case .open:
                        if tooFast { Text("Too fast. Close it and open it again, more slowly.") }
                        else { Text("Now open it slowly, all the way flat. Take about 3 seconds.") }
                    default:
                        if standSince != nil { Text("Hold still… \(countdown)") }
                        else { Text("Fold it to about 90°, like a book standing up, set it on a table and let go for 10 seconds.") }
                    }
                }
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            Button(role: .cancel) { step = .intro } label: { Text("Cancel") }
        }
    }

    private var results: some View {
        let base = history.count > 1 ? history.first : nil
        let findings = result.map { HingeCheckup.compare($0, to: base) } ?? []
        let overall = HingeCheckup.overall(findings)
        return Group {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: overall >= .slight ? "exclamationmark.circle.fill" : "checkmark.seal.fill")
                        .font(.largeTitle)
                        .foregroundStyle(overall == .changed ? Color.orange : (overall == .slight ? Color.yellow : Color.dfAccent))
                    switch overall {
                    case .reference: Text("Your first check-up is your reference. Come back in a month to compare.")
                    case .same: Text("Everything looks the same as your first check-up.")
                    default: Text("Something changed since your first check-up. Run it again in a few days to confirm.")
                    }
                }
                .font(.headline)
                .padding(.vertical, 6)
            }
            Section {
                ForEach(findings, id: \.metric) { f in row(f) }
            } footer: {
                Text("Foldly compares each check-up with your first one. It can't predict how long your hinge will last.")
            }
            Section {
                if canRun {
                    Button { start() } label: { Label { Text("Run it again") } icon: { Image(systemName: "arrow.clockwise") } }
                } else {
                    plusOffer
                }
            }
        }
    }

    private func row(_ f: HingeCheckup.Finding) -> some View {
        let now = result?.value(f.metric) ?? 0
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                title(f.metric).font(.body.weight(.semibold))
                detail(f.metric).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(verbatim: String(format: "%.1f°", now)).monospacedDigit().font(.body.weight(.semibold))
                verdict(f.level).font(.caption.weight(.semibold))
                    .foregroundStyle(f.level == .changed ? Color.orange : (f.level == .slight ? Color.yellow : Color.secondary))
            }
        }
    }

    private var past: some View {
        Section {
            ForEach(Array(history.enumerated().reversed()), id: \.offset) { i, c in
                HStack {
                    Text(c.date, format: .dateTime.day().month().year())
                    if i == 0 { Text("Reference").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    Text(verbatim: String(format: "%.0f° · %.0f° · %.1f°", c.closed, c.flat, c.sag))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Past check-ups")
        }
    }

    private func title(_ m: HingeCheckup.Metric) -> Text {
        switch m {
        case .closed: return Text("Fully closed")
        case .flat: return Text("Fully open")
        case .jump: return Text("Smoothness")
        case .sag: return Text("Holds its position")
        }
    }

    private func detail(_ m: HingeCheckup.Metric) -> Text {
        switch m {
        case .closed: return Text("Angle when closed")
        case .flat: return Text("Angle when open flat")
        case .jump: return Text("Biggest jump while opening")
        case .sag: return Text("Slip in 10 seconds at 90°")
        }
    }

    private func verdict(_ l: HingeCheckup.Level) -> Text {
        switch l {
        case .reference: return Text("Reference")
        case .same: return Text("Same as before")
        case .slight: return Text("Slight change")
        case .changed: return Text("Changed: keep an eye on it")
        }
    }

    private var stepNumber: Int { step == .close ? 1 : (step == .open ? 2 : 3) }

    // MARK: Mesure

    private func start() {
        closedSince = nil; closedReadings = []; opening = []; measured = nil; flatSince = nil
        standSince = nil; standReadings = []; countdown = 10; tooFast = false; result = nil
        step = .close
    }

    private func feed(closed: Bool?, degrees: Double) {
        let now = Date()
        switch step {
        case .close:
            if closed == true || degrees < 12 {
                if closedSince == nil { closedSince = now; closedReadings = [] }
                closedReadings.append(degrees)
            } else {
                closedSince = nil
            }
        case .open:
            if degrees < 12 {
                // Refermé (ou pas encore ouvert) : on repart de zéro.
                opening = []; t0 = now; flatSince = nil
                return
            }
            opening.append((now.timeIntervalSince(t0), degrees))
            if degrees >= 170 { if flatSince == nil { flatSince = now } } else { flatSince = nil }
        case .stand:
            if standSince != nil { standReadings.append(degrees) }
        default: break
        }
    }

    private func advance() {
        let now = Date()
        switch step {
        case .close:
            if let s = closedSince, now.timeIntervalSince(s) >= 2, !closedReadings.isEmpty {
                measuredClosed = closedReadings.reduce(0, +) / Double(closedReadings.count)
                opening = []; t0 = now; tooFast = false
                withAnimation { step = .open }
            }
        case .open:
            if let s = flatSince, now.timeIntervalSince(s) >= 1.2 {
                if let m = HingeCheckup.opening(opening) {
                    measured = m
                    withAnimation { step = .stand }
                } else {
                    tooFast = true
                    flatSince = nil
                    opening = []
                }
            }
        case .stand:
            guard let a = angle else { return }
            if standSince == nil {
                // Vers 90° et immobile depuis une seconde : le décompte commence.
                if a > 65 && a < 115 {
                    standReadings.append(a)
                    let recent = standReadings.suffix(5)
                    if recent.count == 5, (recent.max()! - recent.min()!) < 2 {
                        standSince = now; standReadings = [a]; countdown = 10
                    }
                } else {
                    standReadings = []
                }
            } else if let s = standSince {
                countdown = max(0, 10 - Int(now.timeIntervalSince(s)))
                if now.timeIntervalSince(s) >= 10 { finish() }
            }
        default: break
        }
    }

    private func finish() {
        guard let m = measured else { step = .intro; return }
        let c = HingeCheckup(date: Date(), closed: measuredClosed, flat: m.flat, jump: m.jump,
                             sag: HingeCheckup.sag(standReadings))
        history.append(c)
        HingeCheckup.save(history)
        history = HingeCheckup.load()
        result = c
        withAnimation { step = .result }
        scheduleReminder()
    }

    /// Le prochain bilan, dans un mois (seulement si les notifications sont déjà autorisées).
    private func scheduleReminder() {
        guard canRun else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { s in
            guard s.authorizationStatus == .authorized || s.authorizationStatus == .provisional else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Time for your hinge check-up")
            content.body = String(localized: "30 seconds to see if your hinge still moves like on day one.")
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: HingeCheckup.interval, repeats: false)
            center.removePendingNotificationRequests(withIdentifiers: ["foldly.hingeCheckup"])
            center.add(UNNotificationRequest(identifier: "foldly.hingeCheckup", content: content, trigger: trigger))
        }
    }
}
