import CloudKit
import SwiftUI
import UIKit
import UserNotifications

// Le lien familial en marche. Tant que l'appli est à l'écran, iCloud est relu toutes les 20 secondes (toutes les 5
// quand l'écran du lien est ouvert) ; en plus, iCloud réveille l'appli par une notification silencieuse dès qu'un
// autre appareil écrit. La copie de cet appareil part dans la seconde qui suit un changement, et les récitations de
// l'enfant qui attendent un parent sont déposées avec. Tout se passe sur le fil principal.
//
// Un lien ouvert depuis l'extérieur ne relie jamais rien tout seul : il est proposé au parent, derrière la porte.

@Observable
final class FamilyEngine {
    enum Mode {
        /// iCloud, pour de vrai.
        case cloud
        /// Un deuxième appareil d'exemple, pour les captures d'écran.
        case demo
        /// Cette version de l'appli n'a pas iCloud : le lien ne peut pas marcher.
        case off
    }

    let mode: Mode
    /// Une invitation est en train d'être créée ou acceptée.
    private(set) var busy = false
    /// Ce qui empêche le lien de marcher, à dire à l'écran.
    private(set) var fault: DuoFault?
    /// Le lien a été fermé depuis le premier appareil.
    private(set) var ended = false
    /// La dernière lecture réussie d'iCloud.
    private(set) var synced: Date?
    /// iCloud prévient l'appli des changements : l'abonnement est en place, et l'appareil accepte d'être réveillé.
    private(set) var live = false
    private(set) var pushing = false
    /// Ce qui vient d'arriver d'un autre appareil : un bandeau l'annonce quelques secondes.
    var news: FamilyNews?
    /// Augmente chaque fois qu'un lien de famille est ouvert depuis l'extérieur : il faut le proposer au parent.
    private(set) var arrivals = 0
    /// Le lien ouvert depuis l'extérieur, qui attend la décision du parent.
    private(set) var offered: URL?
    /// Augmente quand le fichier d'une récitation arrive : les écrans qui l'attendent se redessinent.
    private(set) var heard = 0

    private let store: FamilyStore
    let cloud: (any FamilyCloud)?
    @ObservationIgnored private var published: Snapshot?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var soon: Task<Void, Never>?
    @ObservationIgnored private var active = false
    @ObservationIgnored private var watching = false
    @ObservationIgnored private var reading = false
    @ObservationIgnored private var listenTried: Date?
    /// Les récitations dont le nuage n'a pas de fichier : inutile de le redemander.
    @ObservationIgnored private var silent: Set<String> = []

    init(store: FamilyStore, demo: Bool) {
        self.store = store
        if demo {
            cloud = DemoCloud()
            mode = .demo
        } else {
            #if targetEnvironment(simulator)
            // Le simulateur n'a ni les droits iCloud ni compte : jamais de vrai nuage ici.
            cloud = nil
            mode = .off
            #else
            // Le conteneur est écrit dans Info.plist par project.yml. Le flux TestFlight l'en retire s'il doit signer
            // l'appli sans les droits iCloud : elle ne doit alors jamais toucher à CloudKit.
            let id = (Bundle.main.object(forInfoDictionaryKey: "FamilyCloudContainer") as? String ?? "").trimmingCharacters(in: .whitespaces)
            if id.hasPrefix("iCloud.") {
                cloud = ICloudFamily(identifier: id)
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
        store.update { $0.expireSharedPlus(Clock.now) }
        if mode == .cloud, store.state.duo != nil { UIApplication.shared.registerForRemoteNotifications() }
        restart()
    }

    func rest() {
        active = false
        loop?.cancel()
        loop = nil
    }

    /// L'écran du lien familial est ouvert : on relit plus souvent.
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

    /// L'appareil accepte (ou non) d'être réveillé par iCloud.
    func pushed(_ ok: Bool) { pushing = ok }

    // MARK: Lire et publier

    /// Lit la famille dans iCloud, fusionne les copies des autres appareils, annonce ce qui est nouveau, puis publie
    /// la copie de cet appareil si elle a changé, et dépose ou rapporte les récitations qui attendent.
    @MainActor
    func refresh() async {
        guard let cloud, let link = store.state.duo, !reading else { return }
        reading = true
        defer { reading = false }
        do {
            let family = try await cloud.read(link.seat)
            // Le lien a pu être quitté pendant la lecture.
            guard let current = store.state.duo, current.seat == link.seat else { return }
            let me = store.state.device, now = Clock.now
            let others = family.members.filter { $0.device != me }.sorted { $0.at < $1.at }
            let before = store.state.pending
            var fresh: [FamilyNews] = []
            store.update { s in
                for snapshot in others {
                    if s.met(snapshot) { fresh.append(.joined(FamilyState.clean(snapshot.companion))) }
                    fresh += s.absorb(snapshot, now)
                }
                // Un appareil qui a quitté la famille n'est plus compté.
                if var kept = s.duo {
                    let present = Set(others.map(\.device))
                    kept.members = kept.members.filter { present.contains($0.key) }
                    s.duo = kept
                }
                for clip in family.clips where clip.device != me {
                    if s.receive(clip) { fresh.append(.clip(child: clip.child)) }
                }
                s.expireSharedPlus(now)
            }
            // Une récitation réglée ailleurs n'attend plus ici : son fichier s'en va.
            let waiting = Set(store.state.pending.map(\.id))
            for clip in before where !waiting.contains(clip.id) { Tapes.drop(clip) }
            synced = now
            for item in fresh { announce(item) }
            try await publish(cloud, force: !family.members.contains { $0.device == me })
            await exchange(cloud, current.seat, family.clips)
            fault = nil
            // Les changements arrivent par ma base privée si la zone y est (même compte iCloud que l'hôte).
            await listen(cloud, current.host || current.seat.mine)
        } catch {
            let found = DuoFault(error)
            if found == .gone { end() } else { fault = found }
        }
    }

    /// Écrit la copie de cet appareil si elle dit autre chose que la dernière envoyée, ou si celle-ci date de plus de dix minutes.
    @MainActor
    private func publish(_ cloud: any FamilyCloud, force: Bool = false) async throws {
        guard let link = store.state.duo else { return }
        let mine = store.state.snapshot(Clock.now)
        if !force, let last = published, last.signature == mine.signature, mine.at.timeIntervalSince(last.at) < 600 { return }
        try await cloud.put(mine, in: link.seat)
        published = mine
    }

    /// Les récitations : celles de cet appareil montent dans le nuage, celles des autres en descendent avec leur
    /// fichier, et celles qui sont réglées en sont retirées. Un raté ici ne rompt pas le lien : ce sera repris.
    @MainActor
    private func exchange(_ cloud: any FamilyCloud, _ seat: DuoSeat, _ inCloud: [Clip]) async {
        let me = store.state.device
        for clip in store.state.unsent {
            do {
                try await cloud.send(clip, audio: Tapes.has(clip) ? Tapes.url(clip) : nil, in: seat)
                store.update { $0.sent(clip.id) }
            } catch {
                break
            }
        }
        var arrived = false
        for clip in store.state.pending where clip.device != me && clip.seconds > 0 && !Tapes.has(clip) && !silent.contains(clip.id) {
            do {
                if try await cloud.audio(clip, in: seat, to: Tapes.url(clip)) { arrived = true } else { silent.insert(clip.id) }
            } catch {
                continue
            }
        }
        if arrived { heard += 1 }
        let state = store.state
        let gone = Set(state.children.filter { $0.removed != nil }.map(\.id))
        await cloud.remove(inCloud.filter { state.settled[$0.id] != nil || gone.contains($0.child) }.map(\.id), in: seat)
    }

    /// La famille vient de changer sur cet appareil : sa copie part dans la seconde.
    func changed() {
        guard cloud != nil, store.state.duo != nil else { return }
        guard store.state.snapshot(Clock.now).signature != published?.signature || !store.state.unsent.isEmpty else { return }
        soon?.cancel()
        soon = Task { @MainActor [weak self] in
            var pause = 1.0, tries = 0
            while !Task.isCancelled, tries < 6 {
                try? await Task.sleep(for: .seconds(pause))
                guard let engine = self, !Task.isCancelled else { return }
                tries += 1
                await engine.refresh()
                // Une lecture déjà en cours a pu passer à côté : on vérifie que tout est bien parti.
                let state = engine.store.state
                if state.duo == nil || (state.snapshot(Clock.now).signature == engine.published?.signature && state.unsent.isEmpty) { return }
                pause = 2
            }
        }
    }

    @MainActor
    private func listen(_ cloud: any FamilyCloud, _ host: Bool) async {
        guard !live else { return }
        if let tried = listenTried, Date().timeIntervalSince(tried) < 120 { return }
        listenTried = Date()
        do {
            try await cloud.listen(host: host)
            live = true
        } catch {
            live = false
        }
    }

    @MainActor
    private func announce(_ item: FamilyNews) {
        if mode == .demo || UIApplication.shared.applicationState == .active {
            Feel.success()
            withAnimation(.spring(duration: 0.45, bounce: 0.2)) { news = item }
        } else {
            // L'appli vient d'être réveillée en arrière-plan : une notification sur l'appareil.
            let look = item.look(store)
            let content = UNMutableNotificationContent()
            content.title = look.title
            content.body = look.detail
            content.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    // MARK: Ce que le parent fait

    private func begin() {
        busy = true
        fault = nil
        ended = false
    }

    /// Ouvre la famille à un deuxième appareil : crée le lien d'invitation.
    func invite() {
        guard let cloud, store.state.duo == nil, !busy, store.state.has(.cloudDuo) else { return }
        begin()
        Task { @MainActor in
            defer { self.busy = false }
            do {
                let opened = try await cloud.open()
                self.store.update { $0.duo = DuoLink(host: true, seat: opened.seat, invite: opened.invite.absoluteString, since: Clock.now) }
                do {
                    try await self.publish(cloud, force: true)
                } catch {
                    // La zone existe mais la copie ne s'écrit pas (iCloud pas prêt) : on ne garde pas un lien bancal.
                    self.store.update { $0.unlink() }
                    await cloud.leave(opened.seat, host: true, device: self.store.state.device)
                    throw error
                }
                self.linked()
            } catch {
                self.fault = DuoFault(error)
            }
        }
    }

    /// Rejoint la famille d'un lien collé à la main.
    func join(_ text: String) {
        guard let url = DuoInvite.url(in: text) else {
            fault = .badInvite
            return
        }
        join(url)
    }

    /// Rejoindre, c'est adopter la famille du premier appareil : ses enfants et leur progression remplacent ce que cet
    /// appareil avait. L'écran le dit au parent avant.
    func join(_ url: URL) {
        guard let cloud, !busy else { return }
        guard store.state.duo == nil else {
            fault = .already
            return
        }
        begin()
        offered = nil
        Task { @MainActor in
            defer { self.busy = false }
            do {
                let seat = try await cloud.join(url)
                let family = try await cloud.read(seat)
                let me = self.store.state.device, now = Clock.now
                let others = family.members.filter { $0.device != me }.sorted { $0.at < $1.at }
                guard !others.isEmpty else { throw DuoFault.gone }
                let before = self.store.state
                self.store.update { s in
                    s.children = []
                    s.tracks = [:]
                    s.pending = []
                    s.settled = [:]
                    s.cheers = []
                    s.cheersSeen = []
                    s.current = nil
                    s.extra = [:]
                    s.settings = Settings()
                    s.duo = DuoLink(host: false, seat: seat, invite: url.absoluteString, since: now)
                    for snapshot in others {
                        _ = s.met(snapshot)
                        s.absorb(snapshot, now)
                    }
                    // Un appareil tout neuf a maintenant ses enfants : l'installation est finie.
                    if !s.kids.isEmpty { s.onboarded = true }
                }
                do {
                    try await self.publish(cloud, force: true)
                } catch {
                    self.store.replace(before)
                    self.published = nil
                    throw error
                }
                // Les enregistrements de l'ancienne famille de cet appareil n'ont plus d'enfant.
                Tapes.eraseAll()
                self.linked()
            } catch {
                self.fault = DuoFault(error)
            }
        }
    }

    /// Un lien de famille ouvert depuis Messages (ou ailleurs) : il attend que le parent dise oui.
    func arrive(_ metadata: CKShare.Metadata) {
        guard let url = metadata.share.url else { return }
        arrive(url)
    }

    func arrive(_ url: URL) {
        offered = url
        arrivals += 1
    }

    /// Le parent ne veut pas de ce lien.
    func decline() { offered = nil }

    @MainActor
    private func linked() {
        Feel.success()
        synced = Clock.now
        listenTried = nil
        silent = []
        if mode == .cloud {
            UIApplication.shared.registerForRemoteNotifications()
            // Pour qu'une récitation à écouter s'annonce même quand l'appli est fermée.
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        restart()
    }

    /// Quitte la famille (ou ferme le lien, depuis le premier appareil) : les enfants et leur progression restent ici.
    func leave() {
        guard let link = store.state.duo else { return }
        let device = store.state.device
        forget()
        ended = false
        guard let cloud else { return }
        Task { @MainActor in await cloud.leave(link.seat, host: link.host, device: device) }
    }

    /// Le lien a été fermé depuis le premier appareil.
    private func end() {
        forget()
        ended = true
    }

    private func forget() {
        store.update { $0.unlink() }
        published = nil
        live = false
        listenTried = nil
        fault = nil
        news = nil
        synced = nil
        silent = []
    }

    /// Le parent a lu le message : il disparaît.
    func clear() {
        fault = nil
        ended = false
    }
}

extension FamilyNews {
    /// Ce que dit le bandeau (ou la notification).
    func look(_ store: FamilyStore) -> (icon: String, title: String, detail: String) {
        switch self {
        case .cheer(let cheer):
            let from = FamilyState.clean(cheer.from)
            return (cheer.icon, cheer.text, from.isEmpty ? "" : tr("From \(from)", "De la part de \(from)"))
        case .star(let child, let surah):
            let name = store.state.kid(child)?.name ?? ""
            return ("star.fill", tr("A star for \(name)!", "Une étoile pour \(name) !"), store.name(surah))
        case .clip(let child):
            let name = store.state.kid(child)?.name ?? ""
            return ("mic.fill", tr("\(name) recited", "\(name) a récité"), tr("Listen in the parent area", "À écouter dans l'espace parent"))
        case .joined(let who):
            return ("person.2.fill", who.isEmpty ? tr("A device joined the family", "Un appareil a rejoint la famille") : tr("\(who) joined the family", "\(who) a rejoint la famille"),
                    tr("Your devices are linked", "Vos appareils sont reliés"))
        }
    }
}
