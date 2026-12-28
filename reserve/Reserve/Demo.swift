import Foundation
import ReserveEngine
import SwiftData

/// Les captures d'écran et les essais automatiques. Sans effet dans la version de l'App Store.
///
///     -shot <écran>     ouvre un écran avec des données d'exemple, au 28 décembre 2026, sans rien enregistrer
///     -essai neuf       repart de zéro, dans un stockage à part
///     -essai cinq       pareil, avec les cinq encaissements gratuits de décembre déjà notés
///     -essai suite      rouvre ce même stockage
///     -pro              fait comme si l'abonnement était pris
enum Demo {
    #if DEBUG
    static let screen: String? = value(after: "-shot")
    #else
    static let screen: String? = nil
    #endif

    static var opensEditor: Bool { screen?.hasPrefix("saisie") ?? false }
    static var showsBottom: Bool { screen?.hasPrefix("seuils") ?? false }
    static var typedAmount: AmountInput? {
        guard opensEditor else { return nil }
        var input = AmountInput()
        for digit in [1, 0, 0, 0] { _ = input.type(digit: digit) }
        return input
    }

    static var paywall: PaywallReason? {
        switch screen {
        case "abonnement": return .firstCalculation
        case "abonnement-limite": return .monthFull(Today.current)
        default: return nil
        }
    }

    #if DEBUG
    struct Setup {
        let container: ModelContainer
        let preferences: Preferences
        let store: Store
    }

    private static func value(after name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    @MainActor
    static func fromLaunchArguments() -> Setup? {
        if let screen {
            Today.fixed = Day(2026, 12, 28)!
            return sample(screen)
        }
        if let mode = value(after: "-essai") {
            Today.fixed = Day(2026, 12, 28)!
            return trial(mode)
        }
        return nil
    }

    @MainActor
    private static func trial(_ mode: String) -> Setup {
        let isNew = mode != "suite"
        let suite = "essai"
        let defaults = UserDefaults(suiteName: suite)!
        if isNew { defaults.removePersistentDomain(forName: suite) }
        let container = Income.container(inMemory: false, url: URL.documentsDirectory.appending(path: "essai.store"))
        if isNew {
            let context = ModelContext(container)
            try! context.delete(model: Income.self)
            if mode == "cinq" {
                for day in 1...5 { context.insert(Income(amount: Money(euros: 100), day: Day(2026, 12, day)!)) }
            }
            try! context.save()
        }
        let preferences = Preferences(defaults: defaults)
        if mode == "cinq" {
            preferences.profile = Profile(activity: .liberalBNC)
            preferences.isOnboarded = true
            preferences.hasCalculated = true
            preferences.hasSeenOffer = true
        }
        let isPro = ProcessInfo.processInfo.arguments.contains("-pro")
        return Setup(container: container, preferences: preferences,
                     store: isPro ? Store(sampleIsPro: true) : Store(defaults: defaults))
    }

    @MainActor
    private static func sample(_ screen: String) -> Setup {
        let isFree = ["vide", "historique-vide", "historique-gratuit", "reglages", "saisie-limite"].contains(screen) || screen.hasPrefix("abonnement")
        let preferences = Preferences(defaults: nil)
        preferences.isOnboarded = !screen.hasPrefix("accueil-")
        preferences.profile = Profile(activity: .liberalBNC, frequency: .monthly)
        preferences.hasCalculated = !screen.hasSuffix("vide")
        preferences.hasSeenOffer = true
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
            if screen == "saisie-limite" { add(300, 12, 10, "Affiche"); add(120, 12, 11, "Retouches") }
        }
        try! context.save()
        return Setup(container: container, preferences: preferences, store: Store(sampleIsPro: !isFree))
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
