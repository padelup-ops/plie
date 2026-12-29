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
///     -rappels          demande vraiment l'autorisation des notifications
///     -lent             laisse chaque résultat plus longtemps à l'écran : un Mac chargé met parfois plus de 3 s à le lire
enum Demo {
    #if DEBUG
    static let screen: String? = value(after: "-shot")
    static let readingTime: Duration = ProcessInfo.processInfo.arguments.contains("-lent") ? .seconds(12) : .seconds(3)
    #else
    static let screen: String? = nil
    /// Le temps de lire un résultat avant que l'app enchaîne.
    static let readingTime: Duration = .seconds(3)
    #endif

    static var opensEditor: Bool { screen?.hasPrefix("saisie") ?? false }
    static var showsBottom: Bool { screen?.hasPrefix("seuils") ?? false }
    static var typedAmount: AmountInput? {
        guard opensEditor else { return nil }
        var input = AmountInput()
        for digit in [1, 0, 0, 0] { _ = input.type(digit: digit) }
        return input
    }

    /// L'alerte d'exemple : 80 % du seuil de TVA des services.
    static var alert: ThresholdAlert? {
        guard screen == "alerte" else { return nil }
        let receipt = Receipt(amount: Money(euros: 30_520), day: Today.current, activity: .liberalBNC)
        let engine = Engine(profile: Profile(activity: .liberalBNC))
        return ThresholdAlert(engine.crossedThresholds(from: [], to: [receipt], year: Today.current.year), year: Today.current.year)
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
        let reminders: Reminders
    }

    private static func value(after name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    @MainActor
    static func fromLaunchArguments() -> Setup? {
        // Les tests créent leur propre App Store simulé : l'app qui les héberge ne doit pas contacter le vrai avant eux.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return sample("vide") }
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
                     store: isPro ? Store(sampleIsPro: true) : Store(defaults: defaults),
                     reminders: Reminders(isLive: ProcessInfo.processInfo.arguments.contains("-rappels")))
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
        return Setup(container: container, preferences: preferences, store: Store(sampleIsPro: !isFree), reminders: Reminders(isLive: false))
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
