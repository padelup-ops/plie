import Foundation
import ReserveEngine
import SwiftData

/// Les captures d'écran et les essais automatiques. Sans effet dans la version de l'App Store.
///
///     -shot <écran>     ouvre un écran avec des données d'exemple, au 28 décembre 2026, sans rien enregistrer
///     -essai neuf       repart de zéro, dans un stockage à part
///     -essai suite      rouvre ce même stockage
enum Demo {
    #if DEBUG
    static let screen: String? = value(after: "-shot")
    #else
    static let screen: String? = nil
    #endif

    static var opensEditor: Bool { screen == "saisie" || screen == "saisie-mixte" }
    static var showsBottom: Bool { screen?.hasPrefix("seuils") ?? false }
    static var typedAmount: AmountInput? {
        guard opensEditor else { return nil }
        var input = AmountInput()
        for digit in [1, 0, 0, 0] { _ = input.type(digit: digit) }
        return input
    }

    #if DEBUG
    struct Setup {
        let container: ModelContainer
        let preferences: Preferences
    }

    private static func value(after name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    static func fromLaunchArguments() -> Setup? {
        if let screen {
            Today.fixed = Day(2026, 12, 28)!
            return sample(screen)
        }
        if let mode = value(after: "-essai") {
            Today.fixed = Day(2026, 12, 28)!
            return trial(isNew: mode == "neuf")
        }
        return nil
    }

    private static func trial(isNew: Bool) -> Setup {
        let suite = "essai"
        let defaults = UserDefaults(suiteName: suite)!
        if isNew { defaults.removePersistentDomain(forName: suite) }
        let container = Income.container(inMemory: false, url: URL.documentsDirectory.appending(path: "essai.store"))
        if isNew {
            let context = ModelContext(container)
            try! context.delete(model: Income.self)
            try! context.save()
        }
        return Setup(container: container, preferences: Preferences(defaults: defaults))
    }

    private static func sample(_ screen: String) -> Setup {
        let preferences = Preferences(defaults: nil)
        preferences.isOnboarded = !screen.hasPrefix("accueil-")
        preferences.profile = Profile(activity: .liberalBNC, frequency: .monthly)
        let container = Income.container(inMemory: true)
        let context = ModelContext(container)

        func add(_ euros: Int, _ month: Int, _ day: Int, _ label: String, _ activity: Activity? = nil, _ payment: PaymentMethod? = .virement) {
            context.insert(Income(amount: Money(euros: euros), day: Day(2026, month, day)!, label: label, activity: activity, payment: payment))
        }

        switch screen {
        case "vide", "historique-vide", "accueil-activite", "accueil-creation", "accueil-taxe":
            break
        case "mixte", "seuils-mixte", "saisie-mixte", "reglages-mixte":
            preferences.isMixed = true
            preferences.profile = Profile(activity: .artisan, creation: Day(2025, 3, 10), frequency: .quarterly, craftRegion: .alsace)
            add(14_800, 3, 18, "Rénovation cuisine", .artisan)
            add(12_900, 6, 24, "Salle de bain", .artisan)
            add(3_200, 10, 8, "Pose de parquet", .artisan)
            add(1_450, 11, 19, "Vente de carrelage", .vente, .carte)
            add(2_600, 12, 15, "Escalier", .artisan)
            add(380, 12, 21, "Poignées et ferrures", .vente, .carte)
        case "debut":
            preferences.profile = Profile(activity: .servicesBIC, creation: Day(2026, 11, 2), hasAcre: true)
            add(620, 11, 20, "Course du samedi")
            add(3_900, 12, 12, "Livraisons de Noël")
        case "mois-vide":
            add(1_900, 11, 12, "Site vitrine")
        default:
            for (index, amount) in [2_100, 1_850, 2_900, 2_400, 3_100, 2_750, 1_200, 900, 3_300, 3_600].enumerated() {
                add(amount, index + 1, 14, "Client régulier")
            }
            add(2_340, 11, 6, "Refonte de site")
            add(980, 11, 24, "Formation")
            add(1_000, 12, 4, "Logo")
            add(1_650, 12, 17, "Maquettes d'application")
            add(450, 12, 22, "", nil, .carte)
        }
        try! context.save()
        return Setup(container: container, preferences: preferences)
    }

    static func prepareOnboarding(_ draft: inout Profile, _ page: inout OnboardingView.Page) {
        switch screen {
        case "accueil-creation": page = .creation
        case "accueil-taxe":
            draft.activity = .artisan
            page = .consularTax
        default: break
        }
    }
    #endif
}
