import SwiftUI

// Le SOS envie : soixante secondes de respiration guidée (4 secondes d'inspiration, 6 d'expiration, six fois),
// avec le rappel de ce que l'on met de côté. Aucune promesse : juste une minute à tenir.

struct SOSView: View {
    @Environment(PactStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var began = Date()
    @State private var done = Launch.sosDone
    @State private var lastBeat = -1

    static let length = 60.0
    static let breathIn = 4.0, breathOut = 6.0

    var body: some View {
        ZStack {
            Look.paper.ignoresSafeArea()
            if done { finished.transition(.opacity) } else { breathing.transition(.opacity) }
        }
        .foregroundStyle(Look.ink)
        .overlay(alignment: .topTrailing) {
            RoundButton(icon: "xmark", label: "Close", size: 44) { dismiss() }
                .padding(.trailing, 20).padding(.top, 8)
        }
        .onAppear { began = Date() }
    }

    // MARK: La minute

    /// Où en est le souffle : 0 poumons vides, 1 pleins.
    static func breath(_ t: Double) -> (level: Double, inhale: Bool, left: Int) {
        let cycle = breathIn + breathOut
        let u = t.truncatingRemainder(dividingBy: cycle)
        if u < breathIn { return (smooth(0, 1, u / breathIn), true, Int((breathIn - u).rounded(.up))) }
        return (1 - smooth(0, 1, (u - breathIn) / breathOut), false, Int((cycle - u).rounded(.up)))
    }

    private var breathing: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: false)) { time in
            let t = Launch.shot == nil ? min(time.date.timeIntervalSince(began), Self.length) : 16.6
            let b = Self.breath(t)
            let left = max(0, Int((Self.length - t).rounded(.up)))
            let s = store.state
            VStack(spacing: 0) {
                Text("Craving SOS")
                    .font(.system(size: 17, weight: .medium)).foregroundStyle(Look.grey)
                    .frame(height: 44)
                    .padding(.top, 8)
                Spacer(minLength: 12)
                ZStack {
                    Circle().stroke(Look.hair, lineWidth: 5)
                    Circle().trim(from: 0, to: t / Self.length)
                        .stroke(Look.ink, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    // La pièce grossit quand on inspire, rapetisse quand on expire.
                    Circle().fill(Look.button)
                        .frame(width: 120 + 130 * b.level, height: 120 + 130 * b.level)
                    MoneyView(bill: false, value: 100, scale: reduceMotion ? 3.2 : 2.3 + 2.1 * b.level,
                              axes: Axes(0.16 * sin(t * 0.9), 0.22 * cos(t * 0.7), 0.06 * sin(t * 0.5)))
                        .shadow(color: .black.opacity(0.16), radius: 14, y: 10)
                }
                .frame(width: 286, height: 286)
                .accessibilityHidden(true)
                Text(b.inhale ? "Breathe in" : "Breathe out")
                    .font(.system(size: 34, weight: .semibold)).tracking(-1)
                    .contentTransition(.opacity)
                    .animation(.smooth(duration: 0.4), value: b.inhale)
                    .padding(.top, 34)
                Text("\(b.left)")
                    .font(.system(size: 22, weight: .medium)).monospacedDigit().foregroundStyle(Look.grey)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
                Spacer(minLength: 12)
                VStack(spacing: 6) {
                    Text(reminder(s))
                        .font(.system(size: 17)).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(left) seconds to go")
                        .font(.system(size: 15)).monospacedDigit().foregroundStyle(Look.grey)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 34)
            }
            .onChange(of: Int(t)) { _, second in beat(second, t) }
        }
    }

    private func reminder(_ s: PactState) -> String {
        "Every pouch you skip adds \(PactFormat.money(s.pricePerPouch)) toward your \(s.goalName.lowercased())."
    }

    /// Un léger battement à chaque changement de souffle, et la fin de la minute.
    private func beat(_ second: Int, _ t: Double) {
        guard Launch.shot == nil, second != lastBeat else { return }
        lastBeat = second
        let u = second % Int(Self.breathIn + Self.breathOut)
        if u == 0 || u == Int(Self.breathIn) { Feel.press(u == 0 ? 0.9 : 0.5) }
        if t >= Self.length && !done {
            Feel.success()
            store.update { $0.beatCraving(Clock.now) }
            withAnimation(.smooth(duration: 0.5)) { done = true }
        }
    }

    // MARK: La fin

    private var finished: some View {
        let s = store.state
        return VStack(spacing: 0) {
            Spacer()
            MoneyView(bill: true, value: s.topBill, scale: 1.55, axes: Axes(0.5, -0.35, -0.18))
                .shadow(color: .black.opacity(0.14), radius: 14, y: 12)
                .frame(height: 170)
                .accessibilityHidden(true)
            Text("Craving beaten")
                .font(.system(size: 34, weight: .semibold)).tracking(-1)
                .padding(.top, 18)
            Text(summary(s))
                .font(.system(size: 17)).foregroundStyle(Look.grey).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 36).padding(.top, 10)
            Spacer()
            Button("Done") { dismiss() }
                .buttonStyle(BlackCapsule(width: 220))
            Button("I used a pouch") {
                store.log(1)
                dismiss()
            }
            .font(.system(size: 17, weight: .medium)).foregroundStyle(Look.grey)
            .frame(height: 50)
            .padding(.top, 4)
            Text(Brand.shortDisclaimer)
                .font(.system(size: 13)).foregroundStyle(Look.faint)
                .padding(.bottom, 14)
        }
    }

    private func summary(_ s: PactState) -> String {
        let n = max(s.cravingsBeaten, 1)
        let count = n == 1 ? "That's your first one." : "That's \(n) cravings you've outlasted."
        return "\(count) \(PactFormat.money(s.pricePerPouch)) stays in your pouch."
    }
}
