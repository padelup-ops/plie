// La fiche de la montre (lib/watch_data.dart) : celle des widgets, avec de quoi dessiner le mois entier.
//
// Ce fichier est compilé dans l'app de la montre et dans ses complications.

import Foundation
import SwiftUI
import UIKit
import WidgetKit

/// Un paiement, tel que la montre l'affiche.
struct Payment: Identifiable, Hashable {
    let id: Int
    /// Le jour, compté depuis le 1er janvier 1970.
    let day: Int
    let name: String
    let price: String
    let cycle: String
    /// La date en peu de place : « jeu. 17 déc. ».
    let date: String
    let service: String?
    let brand: String
    let on: String
    let letter: String
}

struct WatchMonth: Hashable {
    /// Année x 12 + mois, janvier = 0.
    let index: Int
    let title: String
    let total: String

    /// Le jour où il commence, et combien il en a.
    var first: Int { WidgetData.epochDay(year: index / 12, month: index % 12 + 1, day: 1) }
    var days: Int { WidgetData.epochDay(year: (index + 1) / 12, month: (index + 1) % 12 + 1, day: 1) - first }
}

extension WidgetData {
    /// La fiche suffit pour ce jour-là. Contrairement aux complications, l'app de la montre n'attend pas Subflip Pro.
    func covers(_ today: Int) -> Bool {
        guard json != nil, texts != nil else { return false }
        return today <= (json?["until"] as? Int ?? Int.min)
    }

    var months: [WatchMonth] {
        (json?["months"] as? [[Any]] ?? []).compactMap { m in
            guard m.count > 2, let index = m[0] as? Int, let title = m[1] as? String, let total = m[2] as? String
            else { return nil }
            return WatchMonth(index: index, title: title, total: total)
        }
    }

    var weekdays: [String] { json?["w"] as? [String] ?? [] }

    /// La colonne du premier jour d'un mois (0 à 6). Le 1er janvier 1970 était un jeudi.
    func lead(_ month: WatchMonth) -> Int {
        let weekday = (month.first + 3) % 7 + 1
        return (weekday - (json?["ws"] as? Int ?? 1) + 7) % 7
    }

    private func payment(_ index: Int, _ entry: [Any], _ subs: [[String: Any]]) -> Payment? {
        guard entry.count > 4, let day = entry[0] as? Int, let at = entry[1] as? Int, subs.indices.contains(at)
        else { return nil }
        let sub = subs[at]
        return Payment(
            id: index,
            day: day,
            name: sub["n"] as? String ?? "",
            price: sub["p"] as? String ?? "",
            cycle: sub["y"] as? String ?? "",
            date: entry[3] as? String ?? "",
            service: sub["s"] as? String,
            brand: sub["b"] as? String ?? "#0a7a55",
            on: sub["o"] as? String ?? "#ffffff",
            letter: sub["l"] as? String ?? "?"
        )
    }

    /// Les paiements d'un mois, rangés par jour du mois.
    func byDay(_ month: WatchMonth) -> [Int: [Payment]] {
        let subs = self.subs
        var days: [Int: [Payment]] = [:]
        for (index, entry) in due.enumerated() where entry.count > 4 && (entry[4] as? Int) == month.index {
            guard let payment = payment(index, entry, subs) else { continue }
            days[payment.day - month.first + 1, default: []].append(payment)
        }
        return days
    }

    /// Les prochains paiements, à partir du jour `today`.
    func next(_ today: Int, count: Int) -> [Payment] {
        let subs = self.subs
        var found: [Payment] = []
        for (index, entry) in due.enumerated() where (entry.first as? Int ?? Int.min) >= today {
            if let payment = payment(index, entry, subs) { found.append(payment) }
            if found.count == count { break }
        }
        return found
    }

    /// « Aujourd'hui », « Demain », « dans 3 jours ».
    func when(_ payment: Payment, _ today: Int) -> String {
        switch payment.day - today {
        case 0: return text("today")
        case 1: return text("tomorrow")
        case let n where n > 1 && n < 45: return text("in").replacingOccurrences(of: "#", with: String(n))
        default: return payment.date
        }
    }
}

/// Le vert du fil, sur le noir de la montre.
let threadGreen = Color(hex: "#34d399")

/// Les pièces des services, livrées avec la montre dans le dossier « coins ».
enum Coins {
    private static var cache: [String: Image] = [:]

    static func image(_ service: String?) -> Image? {
        guard let service = service else { return nil }
        if let known = cache[service] { return known }
        guard let path = Bundle.main.resourceURL?.appendingPathComponent("coins/\(service).png").path,
              let image = UIImage(contentsOfFile: path)
        else { return nil }
        let ready = Image(uiImage: image)
        cache[service] = ready
        return ready
    }
}

/// La pièce d'un abonnement : celle de son service, ou son initiale sur sa couleur.
struct CoinView: View {
    let payment: Payment
    let size: CGFloat
    /// Vrai sur un cadran : la pièce y garde ses couleurs même quand le cadran est teinté.
    var onFace = false

    var body: some View {
        ZStack {
            if let image = Coins.image(payment.service) {
                if #available(watchOS 11.0, *), onFace {
                    image.resizable().widgetAccentedRenderingMode(.fullColor)
                } else {
                    image.resizable()
                }
            } else {
                Circle().fill(Color(hex: payment.brand))
                Text(payment.letter)
                    .font(.system(size: size * (payment.letter.count > 1 ? 0.38 : 0.5), weight: .bold))
                    .foregroundColor(Color(hex: payment.on))
            }
            // Une pièce noire garde un bord visible sur le noir de l'écran.
            Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: max(0.5, size * 0.02))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
