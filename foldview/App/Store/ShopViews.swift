import AVKit
import SwiftUI

/// La page « Boutique » du panneau : ce qu'on possède, ce qu'on peut acheter.
struct ShopPage: View {
    let shop: Shop

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: shop.isPro ? "checkmark.seal.fill" : "sparkles")
                        .font(.title2)
                        .foregroundStyle(shop.isPro ? Ink.good : Ink.glow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("FoldView Pro").font(.headline)
                        Text(shop.isPro ? T("Débloqué. Merci !", "Unlocked. Thank you!")
                                        : T("Tous les décors et horloges, photos illimitées, personnage, météo, nuit…",
                                            "All rooms and clocks, unlimited photos, character, weather, night…"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if !shop.isPro {
                        Button(shop.price(Shop.proID)) {
                            shop.paywallPack = nil
                            shop.showPaywall = true
                        }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(Ink.night)
                    }
                }
            } footer: {
                Text(T("Un achat unique, pas d'abonnement.", "A one-time purchase, no subscription."))
            }
            if !Catalog.packs.isEmpty {
                Section {
                    ForEach(Catalog.packs) { pack in
                        let owned = shop.allows(pack.access)
                        HStack(spacing: 12) {
                            Image(systemName: pack.symbol).font(.title3).frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pack.name).font(.headline)
                                Text(pack.blurb).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            if owned {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.good)
                                    .accessibilityLabel(T("Acheté", "Purchased"))
                            } else {
                                Button(shop.price(pack.productID)) {
                                    shop.paywallPack = pack.id
                                    shop.showPaywall = true
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                } header: {
                    Text(T("Packs saisonniers", "Seasonal packs"))
                }
            }
            Section {
                Button(T("Restaurer les achats", "Restore purchases")) {
                    Task { await shop.restore() }
                }
                .disabled(shop.busy)
                if let error = shop.lastError {
                    Text(error).font(.footnote).foregroundStyle(Ink.warn)
                }
            }
        }
        .scrollContentBackground(.hidden)
    }
}

/// La page d'achat : l'effet de profondeur en vidéo, ce que débloque l'achat, le prix, « Restaurer les achats ».
struct PaywallView: View {
    let shop: Shop
    @Environment(\.dismiss) private var dismiss

    private var pack: Pack? { shop.paywallPack.flatMap { id in Catalog.packs.first { $0.id == id } } }
    private var productID: String { pack?.productID ?? Shop.proID }
    private var owned: Bool { pack.map { shop.allows($0.access) } ?? shop.isPro }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                LoopingVideo(name: "paywall")
                    .aspectRatio(16.0 / 10.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .accessibilityLabel(T("Vidéo : la pièce change de perspective quand on bouge la tête.",
                                          "Video: the room changes perspective as the head moves."))
                VStack(spacing: 6) {
                    Text(pack?.name ?? "FoldView Pro")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text(pack?.blurb ?? T("Une vraie petite pièce derrière ton écran, entièrement à toi.",
                                          "A real little room behind your screen, all yours."))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Ink.dim)
                }
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(perks, id: \.self) { perk in
                        Label(perk, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Ink.text)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                if owned {
                    Label(T("Débloqué. Merci !", "Unlocked. Thank you!"), systemImage: "checkmark.seal.fill")
                        .font(.headline)
                        .foregroundStyle(Ink.good)
                } else {
                    Button {
                        Task { await shop.buy(productID) }
                    } label: {
                        HStack {
                            if shop.busy { ProgressView().tint(Ink.night) }
                            Text(T("Débloquer pour \(shop.price(productID))", "Unlock for \(shop.price(productID))"))
                                .font(.system(.headline, design: .rounded))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Ink.glow)
                    .foregroundStyle(Ink.night)
                    .disabled(shop.busy)
                    Text(T("Achat unique. Pas d'abonnement.", "One-time purchase. No subscription."))
                        .font(.footnote)
                        .foregroundStyle(Ink.dim)
                }
                if let error = shop.lastError {
                    Text(error).font(.footnote).foregroundStyle(Ink.warn).multilineTextAlignment(.center)
                }
                Button(T("Restaurer les achats", "Restore purchases")) {
                    Task { await shop.restore() }
                }
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .disabled(shop.busy)
                Button(T("Plus tard", "Not now")) { dismiss() }
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(Ink.dim)
            }
            .padding(22)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(Ink.night.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onChange(of: owned) { _, now in
            if now { dismiss() }
        }
    }

    private var perks: [String] {
        if let pack {
            var list = pack.decors.map { T("Le décor « \($0.name) »", "The “\($0.name)” room") }
            list += pack.effects.map { T("L'effet « \($0.name) » pour le minuteur", "The “\($0.name)” timer effect") }
            return list
        }
        return [
            T("Tous les décors et toutes les horloges", "Every room and every clock"),
            T("Photos illimitées et diaporama", "Unlimited photos and slideshow"),
            T("Statistiques complètes du mode concentration", "Full focus statistics"),
            T("Le personnage qui te voit", "The character who sees you"),
            T("Météo réelle, calendrier et musique dans la pièce", "Real weather, calendar and music in the room"),
            T("Mode nuit et réveil en douceur", "Night mode and gentle wake-up"),
        ]
    }
}

/// Une courte vidéo de l'app, jouée en boucle et sans son. Sans le fichier, un fond uni.
struct LoopingVideo: UIViewRepresentable {
    let name: String

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.backgroundColor = UIColor(red: 0.07, green: 0.11, blue: 0.16, alpha: 1)
        if let url = Bundle.main.url(forResource: name, withExtension: "mp4") {
            let player = AVQueuePlayer()
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false
            context.coordinator.looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
            view.playerLayer.player = player
            view.playerLayer.videoGravity = .resizeAspectFill
            player.play()
        }
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var looper: AVPlayerLooper?
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
