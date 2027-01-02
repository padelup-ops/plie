import SwiftUI
import UIKit

// Le duo : un lien d'invitation à envoyer à une personne, ou celui qu'on a reçu à ouvrir ; puis, une fois liés,
// la série et l'argent de chacun côte à côte, mis à jour en direct, et un encouragement d'un toucher.
// La liaison passe par iCloud (DuoEngine, DuoCloud) : aucun compte à créer, rien que l'éditeur puisse lire.

struct DuoView: View {
    @Environment(PactStore.self) private var store
    @Environment(DuoEngine.self) private var duo
    @Environment(\.dismiss) private var dismiss
    @State private var entry = ""
    @State private var copied = false
    @State private var leaving = false
    @State private var paywall = false
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text("Duo").font(.system(size: 28, weight: .semibold)).tracking(-0.7)
                    Spacer()
                    RoundButton(icon: "xmark", label: "Close", size: 44) { dismiss() }
                }
                Text("Quit with one person you trust. You each see the other's streak and savings, and a slip shows on both phones.")
                    .font(.system(size: 17)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                content.padding(.top, 24)

                Text(Brand.duoPrivacy)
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
        .onAppear { duo.watch(true) }
        .onDisappear { duo.watch(false) }
        .sheet(isPresented: $paywall) { Sheets(sheet: .plus) }
        .confirmationDialog(hosting ? "Cancel this invite?" : "Leave this duo?", isPresented: $leaving, titleVisibility: .visible) {
            Button(hosting ? "Cancel invite" : "Leave duo", role: .destructive) {
                withAnimation(.smooth(duration: 0.3)) { duo.leave() }
            }
            Button("Stay", role: .cancel) {}
        } message: {
            Text(hosting ? "The link stops working. You can create a new one at any time."
                         : "You stop seeing each other's streak and savings. Your own pact is not touched.")
        }
    }

    /// J'ai envoyé une invitation et personne ne l'a encore acceptée.
    private var hosting: Bool { store.state.duo.map { $0.partner == nil } ?? false }

    @ViewBuilder private var content: some View {
        if duo.mode == .off {
            notice("Duo isn't switched on for this version yet.", "It needs iCloud to be set up for this build. Everything else works without it.")
        } else if let link = store.state.duo {
            if let partner = link.partner { linked(partner) } else { waiting(link) }
        } else {
            start
        }
    }

    // MARK: Pas encore de duo

    private var start: some View {
        VStack(alignment: .leading, spacing: 12) {
            trouble
            nameRow
            // Inviter fait partie de PouchPact Premium ; rejoindre le duo d'un partenaire reste gratuit.
            let open = store.state.has(.duoInvite)
            box {
                HStack(spacing: 8) {
                    Text("Invite your partner").font(.system(size: 17, weight: .medium))
                    if !open { PouchBadge(text: Brand.plusShort).scaleEffect(0.82, anchor: .leading) }
                }
                Text(open ? "Create a private link and send it to one person. Opening it on their iPhone links you both."
                          : "Inviting a partner is part of \(Brand.plus). The person you invite joins for free.")
                    .font(.system(size: 15)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                Button(duo.busy ? "One moment…" : open ? "Create invite link" : "See \(Brand.plus)") {
                    typing = false
                    if open { duo.invite() } else { paywall = true }
                }
                .buttonStyle(BlackCapsule(height: 50))
                .disabled(duo.busy)
                .padding(.top, 4)
            }
            box {
                Text("Got an invite?").font(.system(size: 17, weight: .medium))
                Text("Tap the link your partner sent you, or paste it here. Joining is free.")
                    .font(.system(size: 15)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    TextField("Paste invite link", text: $entry)
                        .font(.system(size: 17))
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($typing).submitLabel(.join)
                        .onSubmit { join() }
                        .padding(.horizontal, 18).frame(height: 54)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.button))
                    Button("Join") { join() }
                        .buttonStyle(BlackCapsule(height: 54))
                        .disabled(duo.busy || DuoInvite.url(in: entry) == nil)
                }
                .padding(.top, 4)
            }
        }
    }

    private func join() {
        guard DuoInvite.url(in: entry) != nil, !duo.busy else { return }
        typing = false
        duo.join(entry)
    }

    /// Ce qui a empêché le duo de se faire, ou ce qui l'a arrêté.
    @ViewBuilder private var trouble: some View {
        if let ending = duo.ending {
            switch ending {
            case .ended: notice("Your partner ended the duo.", "Your own pact is not touched. You can start a new duo below.")
            case .replaced: notice("This iPhone was unlinked.", "Someone else joined with the same invite link. Ask your partner for a new one.")
            }
        } else if let fault = duo.fault {
            notice(fault.message, fault.detail)
        }
    }

    // MARK: L'invitation est partie

    private func waiting(_ link: DuoLink) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if link.partnerLeft {
                notice("Your partner left the duo.", "Your invite link still works for a new partner.")
            }
            box {
                HStack(spacing: 10) {
                    ProgressView().tint(Look.grey)
                    Text("Waiting for your partner").font(.system(size: 17, weight: .medium))
                }
                Text(DuoInvite.short(link.invite))
                    .font(.system(size: 17, weight: .medium, design: .monospaced))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityLabel("Your invite link")
                Text("Send this link to one person. Opening it on their iPhone, with \(Brand.name) installed, links you both.")
                    .font(.system(size: 15)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    if let url = URL(string: link.invite) {
                        ShareLink(item: url, message: Text("Quit pouches with me on \(Brand.name). Open this link on your iPhone to join my pact.")) {
                            Text("Share invite")
                        }
                        .buttonStyle(BlackCapsule(height: 50))
                    }
                    Button {
                        UIPasteboard.general.string = link.invite
                        Feel.press(0.6)
                        withAnimation(.smooth(duration: 0.2)) { copied = true }
                    } label: { soft(copied ? "Copied" : "Copy link") }
                    .buttonStyle(Press())
                }
                .padding(.top, 4)
            }
            nameRow
            Button { leaving = true } label: { soft("Cancel invite") }
                .buttonStyle(Press())
                .padding(.top, 4)
            TimelineView(.periodic(from: .now, by: 1)) { _ in status(Clock.now) }
        }
    }

    // MARK: Liés

    private func linked(_ partner: DuoCard) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let news = duo.news {
                NewsBanner(news: news) {}
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let now = Clock.now
                VStack(alignment: .leading, spacing: 12) {
                    // Les deux fiches ont la même hauteur, même quand une dernière nouvelle tient sur deux lignes.
                    HStack(alignment: .top, spacing: 10) {
                        if let mine = store.state.card(now) { side("You", mine, now) }
                        side(partner.displayName, partner, now)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if let last = partner.lastNudge, now.timeIntervalSince(last) < 86_400, now >= last {
                        HStack(spacing: 10) {
                            Image(systemName: "hand.wave.fill").font(.system(size: 15, weight: .medium))
                            Text("\(partner.displayName) nudged you \(PactFormat.ago(now.timeIntervalSince(last)))")
                                .font(.system(size: 15, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 18).frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.button))
                    }
                    HStack(spacing: 10) {
                        Button(store.state.canNudge(now) ? "Send a nudge" : "Nudge sent") { duo.nudge() }
                            .buttonStyle(BlackCapsule(height: 50))
                            .disabled(!store.state.canNudge(now))
                        Button { leaving = true } label: { soft("Leave duo") }
                            .buttonStyle(Press())
                    }
                    .padding(.top, 4)
                }
            }
            nameRow
            TimelineView(.periodic(from: .now, by: 1)) { _ in status(Clock.now) }
        }
    }

    /// Une fiche : la série, l'argent en direct, la jauge de l'objectif et la dernière nouvelle.
    private func side(_ title: String, _ card: DuoCard, _ now: Date) -> some View {
        let headline = card.headline(now)
        let off = headline.hasPrefix("Slipped") || headline.hasPrefix("Over")
        let progress = card.goalProgress(now)
        return VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 17, weight: .medium)).lineLimit(1)
            Text(PactFormat.span(card.pouchFreeSeconds(now)))
                .font(.system(size: 28, weight: .semibold)).tracking(-0.7).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 12)
            Text("pouch-free").font(.system(size: 14)).foregroundStyle(Look.grey)
            Text(PactFormat.money(card.savedNow(now)))
                .font(.system(size: 20, weight: .semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 12)
            Text("saved").font(.system(size: 14)).foregroundStyle(Look.grey)
            GoalLine(progress: progress).padding(.top, 14)
            Text("\(Int(progress * 100))% of \(PactFormat.dollars(card.goalAmount))")
                .font(.system(size: 14, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 7)
            Text(card.goalName).font(.system(size: 14)).foregroundStyle(Look.grey).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: off ? "exclamationmark.circle" : "checkmark.circle.fill")
                Text(headline).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 14, weight: .medium))
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(18)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    /// Où en est la liaison avec iCloud.
    private func status(_ now: Date) -> some View {
        var text = "Connecting to iCloud…"
        if let fault = duo.fault {
            text = fault == .offline ? "iCloud can't be reached. Showing the last update." : fault.message
            if let detail = fault.detail { text += " (\(detail))" }
        } else if let synced = duo.synced {
            let age = now.timeIntervalSince(synced)
            text = age < 60 ? "Up to date" : "Updated \(PactFormat.ago(age))"
            if duo.live, duo.pushing { text += " · live" }
        }
        return Text(text)
            .font(.system(size: 14)).foregroundStyle(Look.grey)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Les pièces

    /// Mon prénom, tel que mon partenaire le verra.
    private var nameRow: some View {
        HStack(spacing: 12) {
            Text("Your first name").font(.system(size: 17, weight: .medium)).fixedSize()
            TextField("Shown to your partner", text: Binding(
                get: { store.state.name },
                set: { new in store.update { $0.name = String(new.prefix(PactState.nameLimit)) } }))
                .font(.system(size: 17))
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.words).autocorrectionDisabled()
                .textContentType(.givenName)
                .submitLabel(.done)
        }
        .padding(.horizontal, 20).frame(height: 58)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Look.button))
    }

    private func box<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
    }

    /// Un message : ce qui ne va pas, en clair, et le détail technique en petit quand il y en a un.
    private func notice(_ title: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 15, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            if let detail {
                Text(detail).font(.system(size: 14)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.button))
    }

    /// Le bouton gris, pour ce qui n'est pas l'action principale.
    private func soft(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 17, weight: .medium)).foregroundStyle(Look.ink)
            .lineLimit(1)
            .padding(.horizontal, 22).frame(height: 50)
            .background(Capsule().fill(Look.button))
            .contentShape(Capsule())
    }
}

/// La jauge de l'objectif, en trait fin.
private struct GoalLine: View {
    var progress: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Look.hair)
                Capsule().fill(Look.ink).frame(width: max(6, geo.size.width * min(1, max(0, progress))))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// Ce qui vient d'arriver du partenaire, en bandeau noir : un encouragement, un écart, une arrivée.
struct NewsBanner: View {
    var news: DuoNews
    var action: () -> Void

    private var icon: String {
        switch news {
        case .joined: return "person.2.fill"
        case .nudged: return "hand.wave.fill"
        case .slipped: return "exclamationmark.circle.fill"
        case .beatCraving: return "checkmark.circle.fill"
        case .left: return "person.fill.xmark"
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 18, weight: .medium)).frame(width: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(news.title).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(news.detail).font(.system(size: 13)).opacity(0.7).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.ink))
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(Press())
        .accessibilityElement(children: .combine)
    }
}
