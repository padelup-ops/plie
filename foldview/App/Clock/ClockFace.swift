import Foundation
import SceneKit

/// Ce que l'utilisateur règle sur une horloge, quel que soit son style.
struct ClockOptions: Codable, Equatable {
    var showDate = true
    var use24Hour = true
    var showSeconds = false
}

/// L'heure à afficher.
struct ClockReading: Equatable {
    /// De 0 à 23.
    var hour: Int
    var minute: Int
    var second: Int
    /// Où l'on en est dans la seconde en cours, de 0 à 1 (pour les aiguilles qui glissent).
    var fraction: Double
    var date: Date

    /// Les heures telles qu'on les écrit : « 09 » sur 24 heures, « 9 » sur 12 heures.
    func hourText(_ options: ClockOptions) -> String {
        if options.use24Hour { return String(format: "%02d", hour) }
        let h = hour % 12
        return String(h == 0 ? 12 : h)
    }

    var minuteText: String { String(format: "%02d", minute) }
    var secondText: String { String(format: "%02d", second) }

    /// « AM » ou « PM » sur 12 heures, rien sur 24 heures.
    func suffix(_ options: ClockOptions) -> String? {
        options.use24Hour ? nil : (hour < 12 ? "AM" : "PM")
    }

    /// La date en une ligne courte : « sam. 5 déc. », « Sat, Dec 5 ».
    var dateText: String { ClockSource.dateFormatter.string(from: date) }

    /// Les angles des aiguilles, en radians, dans le sens des aiguilles d'une montre depuis midi.
    var hourAngle: Double { (Double(hour % 12) + Double(minute) / 60) / 12 * 2 * .pi }
    var minuteAngle: Double { (Double(minute) + Double(second) / 60) / 60 * 2 * .pi }
    var secondAngle: Double { (Double(second) + fraction) / 60 * 2 * .pi }
}

/// D'où vient l'heure : de l'horloge de l'appareil, ou d'une heure figée pour les captures.
enum ClockSource {
    /// Une heure imposée (captures, démonstrations). `nil` : l'heure réelle.
    static var frozen: Date?

    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Lang.french ? "fr_FR" : "en_US")
        formatter.setLocalizedDateFormatFromTemplate("EEEdMMM")
        return formatter
    }()

    static func now() -> ClockReading {
        let date = frozen ?? Date()
        let parts = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        return ClockReading(hour: parts.hour ?? 0, minute: parts.minute ?? 0, second: parts.second ?? 0,
                            fraction: frozen == nil ? Double(parts.nanosecond ?? 0) / 1_000_000_000 : 0, date: date)
    }
}

/// Une horloge posée dans la pièce. Elle lit l'heure elle-même à chaque image (`ClockSource.now()`).
///
/// Elle se construit dans son propre repère (voir `RoomAnchors.transform`) : posée sur le sol, les pieds à l'origine,
/// y vers le haut, tournée vers +z ; l'unité vaut le petit côté de la pièce. Elle tient dans une boîte d'environ
/// 0,7 de large, 0,4 de haut et 0,25 de profondeur, et penche un peu en arrière pour faire face au spectateur, qui la
/// regarde d'en haut.
protocol ClockFace: Placeable {
    var options: ClockOptions { get set }
}

extension ClockFace {
    var slot: Slot { .clock }
}
