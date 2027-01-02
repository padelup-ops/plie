import CloudKit
import SwiftUI
import UIKit
import UserNotifications

// Le duo en marche. Tant que l'appli est à l'écran, iCloud est relu toutes les 20 secondes (toutes les 5 quand l'écran
// du duo est ouvert) ; en plus, iCloud réveille l'appli par une notification silencieuse dès que le partenaire écrit.
// Ma fiche part dans la seconde qui suit un changement. Tout se passe sur le fil principal.

@Observable
final class DuoEngine {
    enum Mode {
        /// iCloud, pour de vrai.
        case cloud
        /// Un partenaire d'exemple, pour les captures d'écran.
        case demo
        /// Cette version de l'appli n'a pas iCloud : le duo ne peut pas marcher.
        case off
    }

    /// Pourquoi le duo s'est arrêté sans que je le demande.
    enum Ending: Equatable {
        /// L'hôte l'a fermé.
        case ended
        /// Quelqu'un d'autre a rejoint avec le même lien.
        case replaced
    }

    let mode: Mode
    /// Une invitation est en train d'être créée ou acceptée.
    private(set) var busy = false
    /// Ce qui empêche le duo de marcher, à dire à l'écran.
    private(set) var fault: DuoFault?
    private(set) var ending: Ending?
    /// La dernière lecture réussie d'iCloud.
    private(set) var synced: Date?
    /// iCloud prévient l'appli des changements : l'abonnement est en place, et l'iPhone accepte d'être réveillé.
    private(set) var live = false
    private(set) var pushing = false
    /// Ce qui vient d'arriver du partenaire : un bandeau l'annonce quelques secondes.
    var news: DuoNews?
    /// Augmente chaque fois qu'un lien d'invitation est ouvert depuis l'extérieur : l'écran du duo doit se montrer.
    private(set) var arrivals = 0

    private let store: PactStore
    let cloud: (any DuoCloud)?
    @ObservationIgnored private var published: DuoCard?
    @ObservationIgnored private var pending: URL?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var soon: Task<Void, Never>?
    @ObservationIgnored private var active = false
    @ObservationIgnored private var watching = false
    @ObservationIgnored private var reading = false
    @ObservationIgnored private var listenTried: Date?

    init(store: PactStore, demo: Bool) {
        self.store = store
        if demo {
            cloud = DemoDuo()
            mode = .demo
        } else {
            #if targetEnvironment(simulator)
            // Le simulateur n'a ni les droits iCloud ni compte : jamais de vrai nuage ici.
            cloud = nil
            mode = .off
            #else
            // Le conteneur est écrit dans Info.plist par project.yml. Le flux TestFlight l'en retire s'il doit signer
            // l'appli sans les droits iCloud : elle ne doit alors jamais toucher à CloudKit.
            let id = (Bundle.main.object(forInfoDictionaryKey: "PactCloudContainer") as? String ?? "").trimmingCharacters(in: .whitespaces)
            if id.hasPrefix("iCloud.") {
                cloud = ICloudDuo(identifier: id)
                mode = .cloud
            } else {
                cloud = nil
                mode = .off
            }
            #endif
        }
    }

    // MARK: Le rythme

    /// L'appli est à l'écran.
    func wake() {
        active = true
        if mode == .cloud, store.state.duo != nil { UIApplication.shared.registerForRemoteNotifications() }
        restart()
    }

    func rest() {
        active = false
        loop?.cancel()
        loop = nil
    }

    /// L'écran du duo est ouvert : on relit plus souvent.
    func watch(_ on: Bool) {
        guard watching != on else { return }
        watching = on
        if on { restart() }
    }

    private func restart() {
        loop?.cancel()
        loop = nil
        guard active, cloud != nil else { return }
        loop = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let engine = self else { return }
                await engine.refresh()
                let pause: Double = engine.watching ? 5 : 20
                try? await Task.sleep(for: .seconds(pause))
            }
        }
    }

    /// L'iPhone accepte (ou non) d'être réveillé par iCloud.
    func pushed(_ ok: Bool) { pushing = ok }

    // MARK: Lire et publier

    /// Lit les fiches dans iCloud, range celle du partenaire, annonce ce qui est nouveau, puis publie la mienne si elle a changé.
    @MainActor
    func refresh() async {
        guard let cloud, let link = store.state.duo, !reading else { return }
        reading = true
        defer { reading = false }
        do {
            let cards = try await cloud.read(link.seat)
            // Le duo a pu être quitté pendant la lecture.
            guard let current = store.state.duo, current.seat == link.seat, current.me == link.me else { return }
            switch current.verdict(mine: cards[current.role], theirs: cards[current.role.other]) {
            case .replaced: end(.replaced); return
            case .ended: end(.ended); return
            case .fine: break
            }
            var fresh: [DuoNews] = []
            store.update { fresh = $0.receive(partner: cards[current.role.other], Clock.now) }
            synced = Clock.now
            for item in fresh { announce(item) }
            try await publish(cloud, force: cards[current.role] == nil)
            fault = nil
            await listen(cloud, current.role)
        } catch {
            let found = DuoFault(error)
            if found == .gone { end(.ended) } else { fault = found }
        }
    }

    /// Écrit ma fiche si elle dit autre chose que la dernière envoyée, ou si celle-ci date de plus de dix minutes.
    @MainActor
    private func publish(_ cloud: any DuoCloud, force: Bool = false) async throws {
        guard let link = store.state.duo, let card = store.state.card(Clock.now) else { return }
        if !force {
            // Un sachet tout juste déclaré peut encore être annulé : on n'annonce pas un écart qui n'en est pas un.
            if let until = store.undoUntil, until > Clock.now { return }
            if let last = published, last.signature == card.signature, card.at.timeIntervalSince(last.at) < 600 { return }
        }
        try await cloud.put(card, as: link.role, in: link.seat)
        published = card
    }

    /// Mon pacte vient de changer : ma fiche part dans la seconde, ou dès qu'un sachet déclaré ne peut plus être annulé.
    func changed() {
        guard cloud != nil, store.state.duo != nil else { return }
        guard let card = store.state.card(Clock.now), card.signature != published?.signature else { return }
        soon?.cancel()
        soon = Task { @MainActor [weak self] in
            var pause = 1.0, tries = 0
            while !Task.isCancelled, tries < 6 {
                try? await Task.sleep(for: .seconds(pause))
                guard let engine = self, !Task.isCancelled else { return }
                if let until = engine.store.undoUntil, until > Clock.now {
                    pause = until.timeIntervalSince(Clock.now) + 0.4
                    continue
                }
                tries += 1
                await engine.refresh()
                // Une lecture déjà en cours a pu passer à côté : on vérifie que la fiche est bien partie.
                guard let now = engine.store.state.card(Clock.now), now.signature != engine.published?.signature else { return }
                pause = 2
            }
        }
    }

    @MainActor
    private func listen(_ cloud: any DuoCloud, _ role: DuoRole) async {
        guard !live else { return }
        if let tried = listenTried, Date().timeIntervalSince(tried) < 120 { return }
        listenTried = Date()
        do {
            try await cloud.listen(as: role)
            live = true
        } catch {
            live = false
        }
    }

    @MainActor
    private func announce(_ item: DuoNews) {
        if mode == .demo || UIApplication.shared.applicationState == .active {
            Feel.success()
            withAnimation(.spring(duration: 0.45, bounce: 0.2)) { news = item }
        } else if item.rings {
            // L'appli vient d'être réveillée en arrière-plan : une notification sur l'iPhone.
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.detail
            content.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    // MARK: Ce que l'utilisateur fait

    private func begin() {
        busy = true
        fault = nil
        ending = nil
    }

    /// Crée un duo et son lien d'invitation.
    func invite() {
        guard let cloud, store.state.duo == nil, !busy else { return }
        begin()
        Task { @MainActor in
            defer { self.busy = false }
            do {
                let opened = try await cloud.open()
                self.store.update {
                    $0.duo = DuoLink(role: .host, seat: opened.seat, invite: opened.invite.absoluteString, since: Clock.now, me: UUID().uuidString)
                }
                do {
                    try await self.publish(cloud, force: true)
                } catch {
                    // La zone existe mais la fiche ne s'écrit pas (iCloud pas prêt) : on ne garde pas un duo bancal.
                    self.store.update { $0.duo = nil }
                    await cloud.leave(opened.seat, as: .host)
                    throw error
                }
                self.linked()
            } catch {
                self.fault = DuoFault(error)
            }
        }
    }

    /// Rejoint le duo d'un lien collé à la main.
    func join(_ text: String) {
        guard let url = DuoInvite.url(in: text) else {
            fault = .badInvite
            return
        }
        join(url)
    }

    func join(_ url: URL) {
        guard let cloud, !busy else { return }
        // Avant la fin de l'installation, le pacte n'a pas commencé : le lien attend.
        guard store.state.onboarded else {
            pending = url
            return
        }
        guard store.state.duo == nil else {
            fault = .already
            return
        }
        begin()
        Task { @MainActor in
            defer { self.busy = false }
            do {
                let seat = try await cloud.join(url)
                self.store.update {
                    $0.duo = DuoLink(role: .guest, seat: seat, invite: url.absoluteString, since: Clock.now, me: UUID().uuidString)
                }
                do {
                    // Ma fiche prend la place de l'invité, puis je lis celle de l'hôte.
                    try await self.publish(cloud, force: true)
                    let cards = try await cloud.read(seat)
                    guard let host = cards[.host] else { throw DuoFault.gone }
                    self.store.update { _ = $0.receive(partner: host, Clock.now) }
                } catch {
                    self.store.update { $0.duo = nil }
                    self.published = nil
                    throw error
                }
                self.linked()
            } catch {
                self.fault = DuoFault(error)
            }
        }
    }

    /// Un lien d'invitation ouvert depuis Messages (ou ailleurs).
    func arrive(_ metadata: CKShare.Metadata) {
        guard let url = metadata.share.url else { return }
        arrive(url)
    }

    func arrive(_ url: URL) {
        arrivals += 1
        join(url)
    }

    /// L'installation est finie : le lien qui attendait peut être ouvert.
    func resume() {
        guard let url = pending else { return }
        pending = nil
        arrive(url)
    }

    @MainActor
    private func linked() {
        Feel.success()
        synced = Clock.now
        listenTried = nil
        if mode == .cloud {
            UIApplication.shared.registerForRemoteNotifications()
            // Pour que l'encouragement du partenaire arrive même quand l'appli est fermée.
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        restart()
    }

    /// Un encouragement pour le partenaire : il part tout de suite.
    func nudge() {
        guard store.state.canNudge(Clock.now) else { return }
        Feel.press(0.8)
        store.update { $0.nudge(Clock.now) }
        Task { @MainActor in await self.refresh() }
    }

    /// Quitte le duo (ou annule l'invitation) : mon pacte n'est pas touché.
    func leave() {
        guard let link = store.state.duo else { return }
        forget()
        ending = nil
        guard let cloud else { return }
        Task { @MainActor in await cloud.leave(link.seat, as: link.role) }
    }

    /// Le duo s'est arrêté de l'autre côté.
    private func end(_ why: Ending) {
        forget()
        ending = why
    }

    private func forget() {
        store.update { $0.duo = nil }
        published = nil
        live = false
        listenTried = nil
        fault = nil
        news = nil
        synced = nil
    }

    /// L'utilisateur a lu le message : il disparaît.
    func clear() {
        fault = nil
        ending = nil
    }
}
