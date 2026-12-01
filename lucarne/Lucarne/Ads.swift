import SwiftUI

// MARK: - Les publicités

/// Les publicités : une annonce plein écran entre deux parties, de temps en temps, jamais pendant le jeu, et plus
/// aucune avec Lucarne Pro.
///
/// Pour l'instant, seule la règle est là (quand une annonce a le droit de passer) : le kit de la régie se branche ici.
@Observable
final class Ads {
    /// Là où la loi le demande, le joueur peut revenir sur ses choix de publicité : le bouton des réglages apparaît alors.
    private(set) var hasChoices = false

    /// Les parties finies depuis la dernière annonce, et l'heure de celle-ci.
    @ObservationIgnored private var runs = 0
    @ObservationIgnored private var last = Date.distantPast
    /// Une annonce au plus toutes les deux parties, et jamais deux en moins d'une minute et demie.
    private static let everyRuns = 2
    private static let apart = 90.0

    /// Rouvre le formulaire des choix de publicité.
    func showChoices() {}

    /// Entre deux parties : montre une annonce si c'est son tour, puis lance la suite. Sans annonce, la suite part tout de suite.
    func between(pro: Bool, then next: @escaping () -> Void) {
        runs += 1
        guard !pro, Shot.route == nil, runs >= Ads.everyRuns, Date().timeIntervalSince(last) >= Ads.apart else {
            next()
            return
        }
        next()
    }
}
