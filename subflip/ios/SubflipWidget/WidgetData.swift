// La fiche que l'app donne à ses widgets, et l'endroit où elle la dépose.
//
// Ce fichier est compilé dans l'app, qui écrit la fiche, et dans les widgets, l'app de la montre et ses complications,
// qui la lisent.

import Foundation
import Security
import SwiftUI

/// Vrai si le téléphone est en français : les rares textes que la fiche de l'app ne porte pas suivent sa langue.
let french = Locale.preferredLanguages.first?.hasPrefix("fr") ?? false

extension Color {
    /// Une couleur écrite « #rrggbb ».
    init(hex: String) {
        let value = UInt64(hex.hasPrefix("#") ? String(hex.dropFirst()) : hex, radix: 16) ?? 0
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

/// Un paiement à venir, tel que le widget l'affiche.
struct WidgetRow: Identifiable {
    let id: Int
    let name: String
    let price: String
    let when: String
    /// Le service dont le dessin est livré avec le widget, ou rien pour un abonnement saisi à la main.
    let service: String?
    let color: String
    let ink: String
    let letter: String
}

/// La fiche que l'app écrit pour ses widgets (lib/widget_data.dart), lue pour un jour donné : les prix, les dates
/// et ce qui reste à payer y sont déjà écrits, il ne reste qu'à regarder quel jour on est.
struct WidgetData {
    enum State {
        /// L'app n'a encore rien écrit.
        case setup
        /// Sans Subflip Pro : la fiche ne contient aucun abonnement.
        case locked
        /// L'app n'a pas été ouverte depuis si longtemps que la fiche ne suffit plus.
        case stale
        case ready
    }

    let json: [String: Any]?
    let texts: [String: Any]?

    init(text: String?) {
        var object: [String: Any]?
        if let text = text, let data = text.data(using: .utf8) {
            object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        }
        json = object
        texts = object?["t"] as? [String: Any]
    }

    func text(_ key: String) -> String {
        texts?[key] as? String ?? ""
    }

    func state(today: Int) -> State {
        guard let json = json, texts != nil else { return .setup }
        guard (json["pro"] as? Bool) == true else { return .locked }
        if let until = json["until"] as? Int, today > until { return .stale }
        return .ready
    }

    var due: [[Any]] {
        json?["due"] as? [[Any]] ?? []
    }

    var subs: [[String: Any]] {
        json?["subs"] as? [[String: Any]] ?? []
    }

    /// Vrai si la personne n'a encore aucun abonnement.
    var empty: Bool {
        subs.isEmpty
    }

    private func firstIndex(in due: [[Any]], from today: Int) -> Int? {
        due.firstIndex { entry in (entry.first as? Int ?? Int.min) >= today }
    }

    /// Ce qui reste à payer dans le mois `month` (année x 12 + mois, janvier = 0), à partir du jour `today`.
    func amount(today: Int, month: Int) -> String {
        let due = self.due
        guard let first = firstIndex(in: due, from: today), due[first].count > 4,
              (due[first][4] as? Int) == month, let left = due[first][2] as? String
        else { return text("zero") }
        return left
    }

    /// Les `count` prochains paiements à partir du jour `today`.
    func rows(today: Int, count: Int) -> [WidgetRow] {
        let due = self.due
        let subs = self.subs
        guard let first = firstIndex(in: due, from: today) else { return [] }
        var rows: [WidgetRow] = []
        for index in first..<min(due.count, first + count) {
            let entry = due[index]
            guard entry.count > 3, let day = entry[0] as? Int, let at = entry[1] as? Int, at >= 0, at < subs.count
            else { continue }
            let sub = subs[at]
            let when: String
            switch day - today {
            case 0: when = text("today")
            case 1: when = text("tomorrow")
            default: when = entry[3] as? String ?? ""
            }
            rows.append(WidgetRow(
                id: index,
                name: sub["n"] as? String ?? "",
                price: sub["p"] as? String ?? "",
                when: when,
                service: sub["s"] as? String,
                color: sub["c"] as? String ?? "#3b5bdb",
                ink: sub["f"] as? String ?? "#ffffff",
                letter: sub["l"] as? String ?? "?"
            ))
        }
        return rows
    }

    /// Le nombre de jours entre le 1er janvier 1970 et une date du calendrier, comme l'app les compte.
    static func epochDay(year: Int, month: Int, day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146097 + dayOfEra - 719468
    }

    /// Le calendrier des dates de l'app : grégorien, à l'heure du téléphone, même si le téléphone en affiche un autre.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        return calendar
    }

    /// Le jour d'une date à l'heure du téléphone, et son mois (année x 12 + mois, janvier = 0).
    static func today(_ date: Date) -> (day: Int, month: Int) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 1970
        let month = parts.month ?? 1
        return (epochDay(year: year, month: month, day: parts.day ?? 1), year * 12 + month - 1)
    }
}

/// Là où l'app dépose la fiche et où le widget la lit : le trousseau du téléphone, dans un groupe que l'app et son
/// widget ont en commun (« ÉQUIPE.com.padelup.subflip.shared »). Rien ne quitte le téléphone.
enum WidgetStore {
    private static let service = "com.padelup.subflip"
    private static let account = "subflip.widget"

    /// Le groupe commun, tel que l'écrit Info.plist ; sans lui (app non signée), le groupe par défaut.
    private static var sharedGroup: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "SubflipKeychainGroup") as? String,
              !value.isEmpty, !value.hasPrefix("."), !value.hasPrefix("$")
        else { return nil }
        return value
    }

    private static func query(in group: String?) -> [String: Any] {
        var item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let group = group { item[kSecAttrAccessGroup as String] = group }
        return item
    }

    static func load() -> String? {
        let shared = sharedGroup
        for candidate in [shared, nil] {
            var search = query(in: candidate)
            search[kSecReturnData as String] = true
            search[kSecMatchLimit as String] = kSecMatchLimitOne
            var found: AnyObject?
            if SecItemCopyMatching(search as CFDictionary, &found) == errSecSuccess, let data = found as? Data {
                return String(data: data, encoding: .utf8)
            }
            if shared == nil { break }
        }
        return nil
    }

    static func save(_ text: String) {
        guard let data = text.data(using: .utf8) else { return }
        let shared = sharedGroup
        if write(data, in: shared) != errSecSuccess, shared != nil {
            _ = write(data, in: nil)
        }
    }

    private static func write(_ data: Data, in group: String?) -> OSStatus {
        let item = query(in: group)
        let status = SecItemUpdate(item as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status != errSecItemNotFound { return status }
        var added = item
        added[kSecValueData as String] = data
        // Lisible par le widget même téléphone verrouillé, et jamais copié ailleurs (ni sauvegarde ni autre appareil).
        added[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(added as CFDictionary, nil)
    }
}
