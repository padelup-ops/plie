import Foundation

// MARK: - Le bilan de santé de la charnière
//
// Une fois par mois, trente secondes guidées : Foldly lit l'angle de la charnière pendant trois gestes et compare
// avec le premier bilan (la référence). Rien ne prédit la durée de vie de la charnière (Apple ne publie aucune
// limite de pliages) : on montre seulement si elle se ferme, s'ouvre et tient sa position comme au premier jour.

struct HingeCheckup: Codable, Equatable {
    var date: Date
    /// L'angle lu quand le Duo est complètement fermé (0° au mieux).
    var closed: Double
    /// L'angle le plus ouvert, à plat (180° au mieux).
    var flat: Double
    /// Le plus grand saut d'angle entre deux lectures pendant une ouverture lente (une charnière qui accroche saute).
    var jump: Double
    /// De combien la charnière a glissé en 10 secondes, posée vers 90°.
    var sag: Double

    enum Metric: String, CaseIterable, Codable { case closed, flat, jump, sag }
    enum Level: Int, Codable, Comparable {
        case reference, same, slight, changed
        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }
    struct Finding: Equatable {
        let metric: Metric
        let level: Level
        /// L'écart avec la référence, dans le sens « moins bien » (positif = moins bien).
        let worse: Double
    }

    func value(_ m: Metric) -> Double {
        switch m {
        case .closed: return closed
        case .flat: return flat
        case .jump: return jump
        case .sag: return sag
        }
    }

    /// Les seuils (léger, net) : au-delà de la précision du capteur, en degrés.
    static func limits(_ m: Metric) -> (slight: Double, changed: Double) {
        switch m {
        case .closed: return (1.5, 3)
        case .flat: return (1.5, 3)
        case .jump: return (5, 10)
        case .sag: return (2, 4)
        }
    }

    /// Chaque mesure comparée à la référence. Sans référence, ce bilan devient la référence.
    static func compare(_ now: HingeCheckup, to base: HingeCheckup?) -> [Finding] {
        // La fluidité non mesurée (-1), ici ou dans la référence : pas de ligne.
        Metric.allCases.filter { $0 != .jump || (now.jump >= 0 && (base?.jump ?? 0) >= 0) }.map { m in
            guard let base else { return Finding(metric: m, level: .reference, worse: 0) }
            let worse: Double
            switch m {
            case .flat: worse = base.flat - now.flat
            default: worse = now.value(m) - base.value(m)
            }
            let l = limits(m)
            let level: Level = worse >= l.changed ? .changed : (worse >= l.slight ? .slight : .same)
            return Finding(metric: m, level: level, worse: worse)
        }
    }

    static func overall(_ findings: [Finding]) -> Level { findings.map(\.level).max() ?? .reference }

    // MARK: Mesure

    /// L'ouverture : les lectures (temps, angle) depuis la sortie de la position fermée. L'angle à plat se lit toujours.
    /// La fluidité (le plus grand saut entre deux lectures rapprochées) seulement s'il y a assez de lectures : quand le Duo
    /// s'ouvre, l'app passe de l'écran extérieur à l'écran intérieur et iOS n'envoie presque rien pendant ce passage
    /// (chez nous, chaque essai finissait en « trop rapide »). Sinon : -1, non mesurée, pas comparée.
    static func opening(_ samples: [(t: Double, deg: Double)]) -> (flat: Double, jump: Double)? {
        guard let flat = samples.map(\.deg).max(), flat >= 160 else { return nil }
        var jump = 0.0, dense = 0
        for (p, q) in zip(samples, samples.dropFirst()) where q.t - p.t <= 0.25 && p.deg >= 15 && q.deg <= 175 {
            jump = max(jump, abs(q.deg - p.deg))
            dense += 1
        }
        return (min(180, flat), dense >= 5 ? jump : -1)
    }

    /// Posé vers 90° : de combien l'angle a bougé entre le début et la fin des 10 secondes.
    static func sag(_ samples: [Double]) -> Double {
        guard let f = samples.first, let l = samples.last else { return 0 }
        return abs(l - f)
    }

    // MARK: Historique

    static let storeKey = "hingeCheckups"
    static let interval: TimeInterval = 30 * 86400

    static func load(_ d: UserDefaults = .standard) -> [HingeCheckup] {
        guard let data = d.data(forKey: storeKey) else { return [] }
        return (try? JSONDecoder().decode([HingeCheckup].self, from: data)) ?? []
    }

    static func save(_ list: [HingeCheckup], _ d: UserDefaults = .standard) {
        // La référence (le premier) reste toujours, puis les 23 derniers.
        var keep = list
        if keep.count > 24 { keep = [keep[0]] + keep.suffix(23) }
        if let data = try? JSONEncoder().encode(keep) { d.set(data, forKey: storeKey) }
    }

    /// Foldly+ : autant de bilans qu'on veut. Sans Foldly+ : un essai de 2 bilans (la référence, puis une comparaison).
    static let freeChecks = 2
    static func freeLeft(_ count: Int) -> Int { max(0, freeChecks - count) }
    static func canRun(count: Int, hasPlus: Bool) -> Bool { hasPlus || count < freeChecks }

    /// Un nouveau bilan est conseillé un mois après le dernier.
    static func due(_ list: [HingeCheckup], now: Date = Date()) -> Bool {
        guard let last = list.last else { return true }
        return now.timeIntervalSince(last.date) >= interval
    }
}
