import SwiftUI
import UIKit

// Le duo, en maquette : un code d'invitation à partager, le code du partenaire à saisir, et un partenaire simulé.
// Rien ne part de l'iPhone : la liaison en temps réel attend la décision technique.

/// Un partenaire simulé, toujours le même pour un code donné.
struct FakePartner {
    var code: String
    var since: Date

    private var seed: Int { code.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 1_000_003 } }
    var name: String { ["Alex", "Sam", "Jordan", "Riley", "Casey", "Morgan"][seed % 6] }
    /// Ce qu'il dépensait par jour.
    private var daily: Double { 2.2 + Double(seed % 17) * 0.11 }
    private func linked(_ now: Date) -> TimeInterval { max(0, now.timeIntervalSince(since)) }
    /// Son dernier écart : il y a quelques heures à quelques jours, jamais avant la liaison.
    func pouchFree(_ now: Date) -> TimeInterval { min(linked(now) + 3 * 3600, Double(9 + seed % 60) * 3600 + linked(now).truncatingRemainder(dividingBy: 3600)) }
    func saved(_ now: Date) -> Double { daily * (linked(now) / 86_400 + 2.5) }
    var onPlanToday: Bool { seed % 5 != 0 }
}

struct DuoView: View {
    @Environment(PactStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var entry = ""
    @State private var copied = false
    @State private var nudged = false
    @FocusState private var typing: Bool

    private var partner: FakePartner? {
        guard let code = store.state.partnerCode else { return nil }
        return FakePartner(code: code, since: store.state.partnerSince ?? Clock.now)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text("Duo").font(.system(size: 28, weight: .semibold)).tracking(-0.7)
                    PouchBadge(text: "Preview")
                    Spacer()
                    RoundButton(icon: "xmark", label: "Close", size: 44) { dismiss() }
                }
                Text("Quit with one person you trust. You each see the other's streak and savings, and a slip shows on both phones.")
                    .font(.system(size: 17)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                if let partner { linked(partner).padding(.top, 24) } else { invite.padding(.top, 24) }

                Text("Preview only: the partner shown here is simulated and nothing leaves this iPhone. Live duo arrives in a later build.")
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
        .scrollDismissesKeyboard(.interactively)
        .background(Look.paper)
        .foregroundStyle(Look.ink)
        .onAppear {
            guard store.state.inviteCode.isEmpty else { return }
            var generator = SystemRandomNumberGenerator()
            let code = PactState.newInviteCode(using: &generator)
            store.update { $0.inviteCode = code }
        }
    }

    // MARK: Inviter

    private var invite: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Your invite code").font(.system(size: 15, weight: .medium)).foregroundStyle(Look.grey)
                Text(spaced(store.state.inviteCode))
                    .font(.system(size: 40, weight: .semibold, design: .monospaced)).tracking(2)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .accessibilityLabel("Invite code \(store.state.inviteCode.map(String.init).joined(separator: " "))")
                HStack(spacing: 10) {
                    ShareLink(item: "Make a quit pact with me on \(Brand.name). My invite code: \(store.state.inviteCode)") {
                        Text("Share code")
                    }
                    .buttonStyle(BlackCapsule(height: 50))
                    Button {
                        UIPasteboard.general.string = store.state.inviteCode
                        Feel.press(0.6)
                        withAnimation(.smooth(duration: 0.2)) { copied = true }
                    } label: {
                        Text(copied ? "Copied" : "Copy")
                            .font(.system(size: 17, weight: .medium)).foregroundStyle(Look.ink)
                            .padding(.horizontal, 22).frame(height: 50)
                            .background(Capsule().fill(Look.button))
                    }
                    .buttonStyle(Press())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))

            VStack(alignment: .leading, spacing: 12) {
                Text("Got a code from your partner?").font(.system(size: 15, weight: .medium)).foregroundStyle(Look.grey)
                HStack(spacing: 10) {
                    TextField("6 characters", text: $entry)
                        .font(.system(size: 20, weight: .medium, design: .monospaced))
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .focused($typing).submitLabel(.done)
                        .onChange(of: entry) { _, new in
                            let clean = String(new.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
                            if clean != new { entry = clean }
                        }
                        .padding(.horizontal, 18).frame(height: 54)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.button))
                    Button("Link") { link() }
                        .buttonStyle(BlackCapsule(height: 54))
                        .disabled(PactState.cleanCode(entry) == nil || PactState.cleanCode(entry) == store.state.inviteCode)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
        }
    }

    private func spaced(_ code: String) -> String {
        guard code.count == 6 else { return code }
        return String(code.prefix(3)) + " " + String(code.suffix(3))
    }

    private func link() {
        guard let code = PactState.cleanCode(entry) else { return }
        typing = false
        Feel.success()
        withAnimation(.smooth(duration: 0.3)) {
            store.update { $0.partnerCode = code; $0.partnerSince = Clock.now }
        }
    }

    // MARK: Lié

    private func linked(_ p: FakePartner) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let now = Clock.now, s = store.state
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    side("You", PactFormat.span(s.pouchFreeSeconds(now)), PactFormat.money(s.saved(now)), s.used(on: now) <= s.limit(on: now))
                    side(p.name, PactFormat.span(p.pouchFree(now)), PactFormat.money(p.saved(now)), p.onPlanToday)
                }
                HStack(spacing: 10) {
                    Button(nudged ? "Nudge sent" : "Send a nudge") {
                        Feel.press(0.8)
                        store.update { $0.nudges.append(Clock.now); if $0.nudges.count > 200 { $0.nudges.removeFirst() } }
                        withAnimation(.smooth(duration: 0.2)) { nudged = true }
                    }
                    .buttonStyle(BlackCapsule(height: 50))
                    .disabled(nudged)
                    Button {
                        withAnimation(.smooth(duration: 0.3)) { store.update { $0.partnerCode = nil; $0.partnerSince = nil } }
                        nudged = false
                    } label: {
                        Text("Unlink")
                            .font(.system(size: 17, weight: .medium)).foregroundStyle(Look.ink)
                            .padding(.horizontal, 22).frame(height: 50)
                            .background(Capsule().fill(Look.button))
                    }
                    .buttonStyle(Press())
                }
                .padding(.top, 4)
                Text("Linked with code \(p.code) · simulated partner")
                    .font(.system(size: 14)).foregroundStyle(Look.grey)
            }
        }
    }

    private func side(_ name: String, _ free: String, _ saved: String, _ onPlan: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(.system(size: 17, weight: .medium))
            Text(free).font(.system(size: 28, weight: .semibold)).tracking(-0.7).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 12)
            Text("pouch-free").font(.system(size: 14)).foregroundStyle(Look.grey)
            Text(saved).font(.system(size: 20, weight: .semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 12)
            Text("saved").font(.system(size: 14)).foregroundStyle(Look.grey)
            HStack(spacing: 6) {
                Image(systemName: onPlan ? "checkmark.circle.fill" : "exclamationmark.circle")
                Text(onPlan ? "On plan today" : "Slipped today")
            }
            .font(.system(size: 14, weight: .medium))
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}
