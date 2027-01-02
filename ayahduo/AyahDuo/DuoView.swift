import SwiftUI
import UIKit

// Le lien familial, dans l'espace parent : relier un deuxième appareil (le téléphone d'un parent, la tablette de
// l'enfant) pour écouter et donner l'étoile depuis l'autre appareil. Le lien passe par l'iCloud de la famille.
// Aucun message libre, aucun contact extérieur : seuls les appareils qui ont reçu le lien du parent voient la famille.

struct FamilyPage: View {
    @Environment(FamilyStore.self) private var store
    @Environment(FamilyEngine.self) private var duo
    @Binding var paywall: Bool
    @State private var pasted = ""
    @State private var leaving = false
    @State private var replacing = false
    @State private var copied = false
    @State private var name = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if duo.ended {
                    notice(tr("The family link was closed from the first device. The children and their progress stay on this one.",
                              "Le lien familial a été fermé depuis le premier appareil. Les enfants et leur progression restent sur celui-ci."), nil)
                }
                if let fault = duo.fault { notice(fault.message, fault.detail) }
                if duo.mode == .off {
                    notice(tr("iCloud isn't available in this version, so two devices can't be linked.",
                              "iCloud n'est pas disponible dans cette version : deux appareils ne peuvent pas être reliés."), nil)
                }

                if let link = store.state.duo {
                    linked(link)
                } else {
                    if let offered = duo.offered { offer(offered) }
                    intro
                    create
                    paste
                }
                who
                Text(tr("The link goes through your family's own iCloud. \(Brand.name) cannot read it, and nobody outside the devices you link can see your family.",
                        "Le lien passe par l'iCloud de votre famille. \(Brand.name) ne peut pas le lire, et personne en dehors des appareils que vous reliez ne voit votre famille."))
                    .font(Look.font(13, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Look.paper.ignoresSafeArea())
        .navigationTitle(tr("Family link", "Lien familial"))
        .onAppear {
            name = store.state.companion
            duo.watch(true)
        }
        .onDisappear {
            duo.watch(false)
            duo.clear()
        }
        .confirmationDialog(store.state.duo?.host == true ? tr("Close the family link?", "Fermer le lien familial ?") : tr("Leave this family?", "Quitter cette famille ?"),
                            isPresented: $leaving, titleVisibility: .visible) {
            Button(store.state.duo?.host == true ? tr("Close the link", "Fermer le lien") : tr("Leave", "Quitter"), role: .destructive) { duo.leave() }
            Button(tr("Cancel", "Annuler"), role: .cancel) {}
        } message: {
            Text(store.state.duo?.host == true
                 ? tr("The other devices stop receiving the family. Everything stays on this device.", "Les autres appareils ne reçoivent plus la famille. Tout reste sur cet appareil.")
                 : tr("The children and their progress stay on this device, but it stops following the family.", "Les enfants et leur progression restent sur cet appareil, mais il ne suit plus la famille."))
        }
        .confirmationDialog(tr("Join this family?", "Rejoindre cette famille ?"), isPresented: $replacing, titleVisibility: .visible) {
            Button(tr("Join and replace this device's children", "Rejoindre et remplacer les enfants de cet appareil"), role: .destructive) { join() }
            Button(tr("Cancel", "Annuler"), role: .cancel) {}
        } message: {
            Text(tr("The children and the progress of the family you join replace those on this device.",
                    "Les enfants et la progression de la famille rejointe remplacent ceux de cet appareil."))
        }
    }

    private func notice(_ text: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text).font(Look.font(15, .semibold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
            if let detail { Text(detail).font(Look.font(12, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.rose.opacity(0.14)))
    }

    // MARK: Pas encore relié

    private var intro: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: "iphone").font(.system(size: 30, weight: .semibold)).foregroundStyle(Look.tealDeep)
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 16, weight: .bold)).foregroundStyle(Look.faint)
                    Image(systemName: "ipad").font(.system(size: 34, weight: .semibold)).foregroundStyle(Look.tealDeep)
                }
                Text(tr("Two devices, one family", "Deux appareils, une seule famille")).font(Look.font(20, .heavy)).foregroundStyle(Look.ink)
                Text(tr("Your child recites on one device. You listen and give the star from yours, even from another room.",
                        "Votre enfant récite sur un appareil. Vous écoutez et donnez l'étoile depuis le vôtre, même depuis une autre pièce."))
                    .font(Look.font(15, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var create: some View {
        let can = store.state.has(.cloudDuo)
        Button {
            if can { duo.invite() } else { paywall = true }
        } label: {
            if duo.busy {
                ProgressView().tint(.white)
            } else {
                Label(tr("Create the family link", "Créer le lien de famille"), systemImage: can ? "link" : "lock.fill")
            }
        }
        .buttonStyle(Chunky())
        .disabled(duo.busy || duo.mode == .off)
        if !can {
            Text(tr("Linking a second device is part of \(Brand.family). Learning side by side on one device stays free.",
                    "Relier un deuxième appareil fait partie de \(Brand.family). Apprendre côte à côte sur un seul appareil reste gratuit."))
                .font(Look.font(13, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var paste: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: tr("Or join with a link", "Ou rejoindre avec un lien"))
            Field(title: tr("Paste the family link", "Collez le lien de famille"), text: $pasted)
            Button(tr("Join", "Rejoindre")) { replacing = true }
                .buttonStyle(Chunky(color: Look.dusk, deep: Look.night, height: 54))
                .disabled(pasted.isEmpty || duo.busy || duo.mode == .off)
        }
    }

    /// Un lien vient d'être ouvert depuis Messages : rien n'est relié tant que le parent n'a pas dit oui.
    private func offer(_ url: URL) -> some View {
        Card(color: Look.gold.opacity(0.18)) {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("A family link was opened", "Un lien de famille vient d'être ouvert")).font(Look.font(18, .heavy)).foregroundStyle(Look.ink)
                Text(DuoInvite.short(url.absoluteString)).font(Look.font(14, .medium)).foregroundStyle(Look.grey)
                Text(tr("Only join a link that you sent yourself from your other device.", "Ne rejoignez qu'un lien que vous avez envoyé vous-même depuis votre autre appareil."))
                    .font(Look.font(14, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button(tr("Join", "Rejoindre")) {
                        pasted = url.absoluteString
                        replacing = true
                    }
                    .buttonStyle(Chunky(height: 50, radius: 18))
                    Button(tr("Ignore", "Ignorer")) { duo.decline() }
                        .buttonStyle(Quiet(color: Look.grey))
                }
            }
        }
    }

    private func join() {
        duo.join(pasted)
        pasted = ""
    }

    // MARK: Relié

    @ViewBuilder private func linked(_ link: DuoLink) -> some View {
        let members = link.members.sorted { $0.value < $1.value }
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: members.isEmpty ? "hourglass" : "checkmark.circle.fill")
                        .font(.system(size: 22, weight: .bold)).foregroundStyle(members.isEmpty ? Look.goldDeep : Look.teal)
                    Text(members.isEmpty ? tr("Waiting for the other device", "En attente de l'autre appareil") : tr("Your devices are linked", "Vos appareils sont reliés"))
                        .font(Look.font(19, .heavy)).foregroundStyle(Look.ink)
                }
                row(icon: "iphone", name: store.state.companion.isEmpty ? tr("This device", "Cet appareil") : store.state.companion, detail: tr("This device", "Cet appareil"))
                ForEach(members, id: \.key) { member in
                    row(icon: "iphone.gen2", name: member.value.isEmpty ? tr("Another device", "Un autre appareil") : member.value, detail: tr("Linked", "Relié"))
                }
                Text(status).font(Look.font(13, .medium)).foregroundStyle(Look.grey)
            }
        }
        if link.host {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text(members.isEmpty ? tr("Send this link to your other device", "Envoyez ce lien à votre autre appareil") : tr("Add another device", "Ajouter un autre appareil"))
                        .font(Look.font(17, .bold)).foregroundStyle(Look.ink)
                    Text(DuoInvite.short(link.invite)).font(Look.font(15, .medium)).foregroundStyle(Look.grey)
                    Text(tr("Open it on the other device, with \(Brand.name) installed. Only send it to yourself or to the other parent.",
                            "Ouvrez-le sur l'autre appareil, où \(Brand.name) est installé. Ne l'envoyez qu'à vous-même ou à l'autre parent."))
                        .font(Look.font(14, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                    if let url = URL(string: link.invite) {
                        HStack(spacing: 10) {
                            ShareLink(item: url, message: Text(tr("Our family link for \(Brand.name). Open it on the other device.", "Notre lien de famille pour \(Brand.name). À ouvrir sur l'autre appareil."))) {
                                Label(tr("Send", "Envoyer"), systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(Chunky(height: 50, radius: 18))
                            Button(copied ? tr("Copied", "Copié") : tr("Copy", "Copier")) {
                                UIPasteboard.general.string = link.invite
                                Feel.tick()
                                copied = true
                            }
                            .buttonStyle(Quiet(color: Look.tealDeep))
                        }
                    }
                }
            }
        }
        Button(link.host ? tr("Close the family link", "Fermer le lien familial") : tr("Leave this family", "Quitter cette famille"), role: .destructive) { leaving = true }
            .font(Look.font(15, .bold))
    }

    private func row(icon: String, name: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 18, weight: .bold)).foregroundStyle(Look.tealDeep).frame(width: 30)
            Text(name).font(Look.font(16, .bold)).foregroundStyle(Look.ink)
            Spacer(minLength: 0)
            Text(detail).font(Look.font(13, .medium)).foregroundStyle(Look.grey)
        }
    }

    private var status: String {
        if duo.mode == .demo { return tr("Up to date", "À jour") }
        guard let synced = duo.synced else { return tr("Connecting to iCloud…", "Connexion à iCloud…") }
        let age = Clock.now.timeIntervalSince(synced)
        var text = age < 90 ? tr("Up to date", "À jour") : tr("Last update ", "Dernière mise à jour ") + Say.ago(synced, Clock.now)
        if duo.live, duo.pushing { text += tr(" · live", " · en direct") }
        return text
    }

    // MARK: Le nom de cet appareil

    private var who: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: tr("Who uses this device with the child", "Qui accompagne l'enfant sur cet appareil"))
            Field(title: tr("Mom, Dad…", "Maman, Papa…"), text: $name)
                .onChange(of: name) { _, new in
                    let clean = FamilyState.clean(new)
                    if !clean.isEmpty, clean != store.state.companion { store.update { $0.companion = clean } }
                }
            Text(tr("This name signs the stars and the encouragements.", "Ce nom signe les étoiles et les encouragements."))
                .font(Look.font(13, .medium)).foregroundStyle(Look.grey)
        }
    }
}
