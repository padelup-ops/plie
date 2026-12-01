import AdSupport
import AppTrackingTransparency
@preconcurrency import GoogleMobileAds
import SwiftUI
import UserMessagingPlatform

// MARK: - Les publicités

/// Les publicités (Google AdMob) : une annonce plein écran entre deux parties, de temps en temps, jamais pendant le
/// jeu, et plus aucune avec Lucarne Pro.
///
/// Au lancement, on demande d'abord au joueur ce qu'il accepte : le message de consentement de Google là où la loi
/// l'exige, puis la question d'iOS sur le suivi. Rien n'est chargé avant, ni pour un joueur qui a Lucarne Pro.
@Observable
final class Ads: NSObject, FullScreenContentDelegate {
    /// Là où la loi le demande, le joueur peut revenir sur ses choix de publicité : le bouton des réglages apparaît alors.
    private(set) var hasChoices = false

    /// L'identifiant du bloc d'annonces, lu dans Info.plist (`LucarneAdUnit`, réglé dans project.yml).
    private static let unit = Bundle.main.object(forInfoDictionaryKey: "LucarneAdUnit") as? String ?? ""
    /// Une annonce au plus toutes les deux parties, et jamais deux en moins d'une minute et demie.
    private static let everyRuns = 2
    private static let apart = 90.0

    /// L'annonce prête à être montrée, s'il y en a une.
    @ObservationIgnored private var ready: InterstitialAd?
    @ObservationIgnored private var loading = false
    /// Le consentement a été demandé à ce lancement ; le kit de la régie a démarré.
    @ObservationIgnored private var asked = false
    @ObservationIgnored private var started = false
    /// Les parties finies depuis la dernière annonce, et l'heure de celle-ci.
    @ObservationIgnored private var runs = 0
    @ObservationIgnored private var last = Date.distantPast
    /// Ce qui doit reprendre quand l'annonce se ferme.
    @ObservationIgnored private var after: (() -> Void)?

    /// Vrai dans une version d'essai (TestFlight) : les réglages y montrent l'identifiant publicitaire de l'appareil,
    /// pour le déclarer comme appareil de test chez AdMob. Jamais dans la version de l'App Store.
    static let trial = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"

    /// L'identifiant publicitaire de cet appareil, si le joueur a autorisé le suivi.
    static var deviceID: String? {
        guard ATTrackingManager.trackingAuthorizationStatus == .authorized else { return nil }
        let id = ASIdentifierManager.shared().advertisingIdentifier.uuidString
        return id.hasPrefix("00000000-0000") ? nil : id
    }

    /// Au lancement : recueille les choix du joueur, puis prépare la première annonce. Sans effet avec Lucarne Pro.
    @MainActor
    func prepare(pro: Bool) async {
        guard !pro, Shot.route == nil, !asked, !Ads.unit.isEmpty else { return }
        asked = true
        // Le message de consentement de Google (Europe, Royaume-Uni...) : il ne s'affiche que là où il est requis.
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()) { _ in done.resume() }
        }
        try? await ConsentForm.loadAndPresentIfRequired(from: nil)
        hasChoices = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        guard ConsentInformation.shared.canRequestAds else { return }
        // La question d'iOS sur le suivi, si elle n'a pas encore été posée.
        if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
            _ = await ATTrackingManager.requestTrackingAuthorization()
        }
        started = true
        MobileAds.shared.start(completionHandler: nil)
        load()
    }

    /// Rouvre le formulaire des choix de publicité.
    func showChoices() {
        Task { @MainActor in
            try? await ConsentForm.presentPrivacyOptionsForm(from: nil)
        }
    }

    /// Entre deux parties : montre une annonce si c'est son tour, puis lance la suite. Sans annonce, la suite part tout de suite.
    func between(pro: Bool, then next: @escaping () -> Void) {
        runs += 1
        guard !pro, started, runs >= Ads.everyRuns, Date().timeIntervalSince(last) >= Ads.apart, let ad = ready else {
            // Pas d'annonce cette fois : on en prépare une pour plus tard si aucune n'est prête.
            if !pro, started, ready == nil { load() }
            next()
            return
        }
        ready = nil
        after = next
        runs = 0
        last = Date()
        ad.present(from: nil)
    }

    /// Charge la prochaine annonce, en avance, pour qu'elle s'affiche sans attente.
    private func load() {
        guard !loading, ready == nil else { return }
        loading = true
        Task { @MainActor in
            defer { loading = false }
            guard let ad = try? await InterstitialAd.load(with: Ads.unit, request: Request()) else { return }
            ad.fullScreenContentDelegate = self
            ready = ad
        }
    }

    /// L'annonce est fermée (ou n'a pas pu s'afficher) : le jeu reprend, et on prépare la suivante.
    private func resume() {
        let next = after
        after = nil
        DispatchQueue.main.async {
            next?()
            self.load()
        }
    }

    // MARK: Ce que l'annonce signale

    /// Une annonce a souvent son propre son : le murmure du public se tait le temps qu'elle passe.
    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) { Sound.silence() }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) { resume() }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) { resume() }
}
