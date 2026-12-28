import Foundation
import ReserveEngine
import SwiftData

/// Un encaissement enregistré.
@Model
final class Income {
    var cents: Int = 0
    /// Le jour, sous la forme 20261228 : il ne bouge pas si l'iPhone change de fuseau horaire.
    var dayKey: Int = 20260101
    var label: String = ""
    /// Le type d'activité choisi en mode mixte. Nil : l'activité principale du profil, même si elle est corrigée plus tard.
    var activityCode: String?
    var paymentCode: String?
    var createdAt: Date = Date()

    init(amount: Money, day: Day, label: String = "", activity: Activity? = nil, payment: PaymentMethod? = nil) {
        cents = amount.cents
        dayKey = day.key
        self.label = label
        activityCode = activity?.rawValue
        paymentCode = payment?.rawValue
        createdAt = Date()
    }

    var amount: Money {
        get { Money(cents: cents) }
        set { cents = newValue.cents }
    }
    var day: Day {
        get { Day(key: dayKey) ?? Day(2026, 1, 1)! }
        set { dayKey = newValue.key }
    }
    var activity: Activity? {
        get { activityCode.flatMap(Activity.init(rawValue:)) }
        set { activityCode = newValue?.rawValue }
    }
    var payment: PaymentMethod? {
        get { paymentCode.flatMap(PaymentMethod.init(rawValue:)) }
        set { paymentCode = newValue?.rawValue }
    }

    func receipt(for profile: Profile) -> Receipt {
        Receipt(amount: amount, day: day, activity: activity ?? profile.activity)
    }

    /// Du plus récent au plus ancien.
    static let newestFirst = [SortDescriptor(\Income.dayKey, order: .reverse), SortDescriptor(\Income.createdAt, order: .reverse)]

    static func container(inMemory: Bool, url: URL? = nil) -> ModelContainer {
        let schema = Schema([Income.self])
        let configuration: ModelConfiguration
        if let url {
            configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Les encaissements ne peuvent pas être ouverts : \(error)")
        }
    }
}

enum PaymentMethod: String, CaseIterable, Identifiable {
    case virement, carte, especes, cheque, autre

    var id: Self { self }
    var name: String {
        switch self {
        case .virement: return "Virement"
        case .carte: return "Carte"
        case .especes: return "Espèces"
        case .cheque: return "Chèque"
        case .autre: return "Autre"
        }
    }
}
