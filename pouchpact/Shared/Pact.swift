import Foundation

// MARK: - Le cœur de PouchPact
//
// Tout ce que l'appli sait calculer : l'argent mis de côté, la jauge vers l'objectif, le plan de réduction,
// les séries. Rien d'autre que Foundation : ce fichier sert à l'appli, aux widgets et aux essais (Tests/main.swift).
// Chaque calcul reçoit l'heure et le calendrier : les essais rejouent des journées entières.

enum QuitMode: String, Codable, CaseIterable {
    /// Arrêt net : plus aucun sachet à partir du départ.
    case coldTurkey
    /// Réduction progressive : une limite par jour qui baisse chaque semaine, pendant 4 semaines.
    case taper
}

/// Des sachets pris, déclarés par l'utilisateur (un écart en arrêt net, un sachet du jour en réduction).
struct UseEvent: Codable, Equatable {
    var t: Date
    var n: Int
}

/// Ce que contient le porte-monnaie : l'argent mis de côté vers l'objectif, en vrais billets et en vraies pièces.
/// Les billets valent 5, 10, 20, 50 ou 100 dollars ; les pièces 1 dollar (dorée) ou 25, 10, 5 et 1 cents.
struct Purse: Equatable {
    /// La valeur de chaque billet, du plus gros au plus petit.
    var bills: [Int] = []
    /// La valeur de chaque pièce en cents, de la plus grosse à la plus petite (100 : la pièce d'un dollar).
    var coins: [Int] = []
    var count: Int { bills.count + coins.count }
    /// Ce que tout cela vaut, en cents.
    var cents: Int { bills.reduce(0, +) * 100 + coins.reduce(0, +) }

    static let billValues = [100, 50, 20, 10, 5]
    static let coinValues = [100, 25, 10, 5, 1]

    /// Le plus gros billet utilisé pour un objectif : assez gros pour qu'une trentaine de billets le remplissent.
    static func topBill(for goal: Double) -> Int {
        if goal <= 180 { return 5 }
        if goal <= 360 { return 10 }
        if goal <= 720 { return 20 }
        if goal <= 1800 { return 50 }
        return 100
    }

    /// La monnaie d'une somme en cents : le moins de billets et de pièces possible, sans billet plus gros que `top`.
    init(cents: Int, top: Int) {
        var left = max(0, cents)
        for v in Self.billValues where v <= top {
            bills += Array(repeating: v, count: left / (v * 100))
            left %= v * 100
        }
        for v in Self.coinValues {
            coins += Array(repeating: v, count: left / v)
            left %= v
        }
    }
    init(bills: [Int] = [], coins: [Int] = []) {
        self.bills = bills
        self.coins = coins
    }
}

/// Une journée de l'historique.
struct DayLine: Equatable {
    let day: Date
    let used: Int
    let limit: Int
    var onPlan: Bool { used <= limit }
}

struct PactState: Codable, Equatable {
    static let planWeeks = 4

    var onboarded = false
    /// Sachets par jour avant de commencer.
    var pouchesPerDay = 8
    /// Prix d'une boîte, en dollars.
    var canPrice = 5.5
    var pouchesPerCan = 15
    /// Ce que l'argent mis de côté va acheter.
    var goalName = "Weekend trip"
    var goalAmount = 400.0
    /// L'argent déjà compté pour les objectifs précédents : la jauge repart de là.
    var goalBase = 0.0
    var mode = QuitMode.coldTurkey
    /// Le départ : l'argent se compte à partir de là.
    var start: Date?
    /// Le premier jour du plan de réduction.
    var planStart: Date?
    /// La limite par jour, semaine après semaine.
    var weekly = [6, 4, 2, 1]
    var events: [UseEvent] = []
    /// Les limites des jours passés, figées : changer le plan ne réécrit pas l'historique.
    var frozen: [String: Int] = [:]
    /// Les envies surmontées avec le SOS.
    var cravings: [Date] = []
    /// Duo (maquette) : mon code, le code du partenaire, les encouragements envoyés.
    var inviteCode = ""
    var partnerCode: String?
    var partnerSince: Date?
    var nudges: [Date] = []
    /// Maquette de l'abonnement : aucun achat, seulement un aperçu.
    var premiumPreview = false

    init() {}

    /// Lecture tolérante : une version plus ancienne des données s'ouvre toujours.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? false
        pouchesPerDay = try c.decodeIfPresent(Int.self, forKey: .pouchesPerDay) ?? 8
        canPrice = try c.decodeIfPresent(Double.self, forKey: .canPrice) ?? 5.5
        pouchesPerCan = try c.decodeIfPresent(Int.self, forKey: .pouchesPerCan) ?? 15
        goalName = try c.decodeIfPresent(String.self, forKey: .goalName) ?? "Weekend trip"
        goalAmount = try c.decodeIfPresent(Double.self, forKey: .goalAmount) ?? 400
        goalBase = try c.decodeIfPresent(Double.self, forKey: .goalBase) ?? 0
        mode = try c.decodeIfPresent(QuitMode.self, forKey: .mode) ?? .coldTurkey
        start = try c.decodeIfPresent(Date.self, forKey: .start)
        planStart = try c.decodeIfPresent(Date.self, forKey: .planStart)
        weekly = try c.decodeIfPresent([Int].self, forKey: .weekly) ?? [6, 4, 2, 1]
        events = try c.decodeIfPresent([UseEvent].self, forKey: .events) ?? []
        frozen = try c.decodeIfPresent([String: Int].self, forKey: .frozen) ?? [:]
        cravings = try c.decodeIfPresent([Date].self, forKey: .cravings) ?? []
        inviteCode = try c.decodeIfPresent(String.self, forKey: .inviteCode) ?? ""
        partnerCode = try c.decodeIfPresent(String.self, forKey: .partnerCode)
        partnerSince = try c.decodeIfPresent(Date.self, forKey: .partnerSince)
        nudges = try c.decodeIfPresent([Date].self, forKey: .nudges) ?? []
        premiumPreview = try c.decodeIfPresent(Bool.self, forKey: .premiumPreview) ?? false
        if weekly.count != Self.planWeeks { weekly = Self.suggestedPlan(for: pouchesPerDay) }
    }
}

// MARK: - L'argent

extension PactState {
    var pricePerPouch: Double { pouchesPerCan > 0 ? canPrice / Double(pouchesPerCan) : 0 }
    /// Ce que l'habitude coûtait par jour.
    var dailySpend: Double { Double(pouchesPerDay) * pricePerPouch }
    var yearlySpend: Double { dailySpend * 365 }
    var totalUsed: Int { events.reduce(0) { $0 + $1.n } }

    /// Jours écoulés depuis le départ, avec la fraction du jour en cours.
    func elapsedDays(_ now: Date) -> Double {
        guard let start else { return 0 }
        return max(0, now.timeIntervalSince(start)) / 86_400
    }

    /// L'argent mis de côté : ce que l'habitude aurait coûté depuis le départ, moins les sachets réellement pris.
    /// Un écart retire le prix d'un sachet, jamais le reste.
    func saved(_ now: Date) -> Double {
        max(0, dailySpend * elapsedDays(now) - Double(totalUsed) * pricePerPouch)
    }

    /// Les sachets qui n'ont pas été pris.
    func avoided(_ now: Date) -> Int {
        max(0, Int((Double(pouchesPerDay) * elapsedDays(now)).rounded(.down)) - totalUsed)
    }

    /// L'argent mis de côté pour l'objectif en cours.
    func goalSaved(_ now: Date) -> Double { max(0, saved(now) - goalBase) }

    /// La jauge vers l'objectif, de 0 à 1.
    func goalProgress(_ now: Date) -> Double {
        goalAmount > 0 ? min(1, goalSaved(now) / goalAmount) : 0
    }

    /// Le plus gros billet du porte-monnaie, et combien il en faut pour l'objectif.
    var topBill: Int { Purse.topBill(for: goalAmount) }
    var billsToGoal: Int { max(1, Int((goalAmount / Double(topBill)).rounded(.up))) }

    /// Ce qu'il y a dans le porte-monnaie : l'argent de l'objectif en cours, au cent près, jamais plus que l'objectif.
    func purse(_ now: Date) -> Purse {
        let amount = min(goalSaved(now), max(0, goalAmount))
        return Purse(cents: Int((amount * 100 + 1e-6).rounded(.down)), top: topBill)
    }

    /// L'objectif est atteint : un nouveau commence, le porte-monnaie repart vide. L'argent mis de côté reste compté.
    mutating func nextGoal(_ name: String, _ amount: Double, _ now: Date) {
        if goalProgress(now) >= 1 { goalBase += goalAmount }
        goalName = name
        goalAmount = max(1, amount)
    }

    /// Le jour où l'objectif sera atteint si le plan est tenu. nil si rien ne permet de le dire.
    func goalDate(_ now: Date, _ cal: Calendar = .current) -> Date? {
        var left = goalAmount - goalSaved(now)
        if left <= 0 { return now }
        guard start != nil, dailySpend > 0 else { return nil }
        let today = cal.startOfDay(for: now)
        guard let tomorrow = cal.date(byAdding: .day, value: 1, to: today) else { return nil }
        // Le reste d'aujourd'hui : le temps qui passe, moins les sachets que le plan laisse encore prendre.
        let rest = tomorrow.timeIntervalSince(now) / 86_400
        let allowed = max(0, limit(on: today, cal) - used(on: today, cal))
        left -= max(0, dailySpend * rest - Double(allowed) * pricePerPouch)
        if left <= 0 { return today }
        var day = tomorrow
        for _ in 0..<3650 {
            left -= Double(max(0, pouchesPerDay - limit(on: day, cal))) * pricePerPouch
            if left <= 0 { return day }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = next
        }
        return nil
    }
}

// MARK: - Le plan

extension PactState {
    static func dayKey(_ date: Date, _ cal: Calendar = .current) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Un plan sur 4 semaines proposé d'après la consommation de départ : environ 75 %, 50 %, 25 %, 10 %.
    /// Toujours plus bas que le départ quand c'est possible, jamais une semaine plus haute que la précédente.
    static func suggestedPlan(for perDay: Int) -> [Int] {
        let base = max(1, perDay)
        var w = [0.75, 0.5, 0.25, 0.1].map { Int((Double(base) * $0).rounded()) }
        w[0] = max(1, min(base - 1, w[0]))
        w[1] = max(1, w[1])
        for i in 1..<w.count { w[i] = min(w[i], w[i - 1]) }
        return w
    }

    /// Change la limite d'une semaine. Les semaines d'avant ne peuvent pas être plus basses, celles d'après pas plus hautes.
    mutating func setWeek(_ index: Int, _ value: Int) {
        guard weekly.indices.contains(index) else { return }
        let v = min(max(0, value), max(1, pouchesPerDay))
        weekly[index] = v
        for j in weekly.indices {
            if j < index { weekly[j] = max(weekly[j], v) }
            if j > index { weekly[j] = min(weekly[j], v) }
        }
    }

    /// Le numéro du jour dans le plan (0 le premier jour), nil avant le plan.
    func planDay(_ day: Date, _ cal: Calendar = .current) -> Int? {
        guard let planStart else { return nil }
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: planStart), to: cal.startOfDay(for: day)).day ?? 0
        return n >= 0 ? n : nil
    }

    /// La semaine du plan en cours (0 à 3), nil en arrêt net ou une fois les 4 semaines passées.
    func planWeek(_ day: Date, _ cal: Calendar = .current) -> Int? {
        guard mode == .taper, let d = planDay(day, cal), d / 7 < weekly.count else { return nil }
        return d / 7
    }

    /// Le premier jour sans aucun sachet prévu par le plan.
    func quitDay(_ cal: Calendar = .current) -> Date? {
        guard mode == .taper, let planStart else { return start }
        return cal.date(byAdding: .day, value: weekly.count * 7, to: cal.startOfDay(for: planStart))
    }

    /// La limite d'un jour d'après le plan en cours, sans regarder les jours figés.
    private func plannedLimit(on day: Date, _ cal: Calendar) -> Int {
        guard mode == .taper, let d = planDay(day, cal), d / 7 < weekly.count else { return 0 }
        return weekly[d / 7]
    }

    /// La limite du jour : 0 en arrêt net et après le plan. Un jour passé garde la limite qu'il avait.
    func limit(on day: Date, _ cal: Calendar = .current) -> Int {
        frozen[Self.dayKey(day, cal)] ?? plannedLimit(on: day, cal)
    }

    func used(on day: Date, _ cal: Calendar = .current) -> Int {
        events.reduce(0) { cal.isDate($1.t, inSameDayAs: day) ? $0 + $1.n : $0 }
    }

    /// Fige la limite des jours passés (jusqu'à hier). À appeler avant de changer le plan ou le mode.
    mutating func freezePast(_ now: Date, _ cal: Calendar = .current) {
        guard let start else { return }
        let today = cal.startOfDay(for: now)
        var day = cal.startOfDay(for: start)
        while day < today {
            let key = Self.dayKey(day, cal)
            if frozen[key] == nil { frozen[key] = plannedLimit(on: day, cal) }
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
    }

    /// Passe de l'arrêt net à la réduction (le plan repart d'aujourd'hui) ou l'inverse. L'historique ne bouge pas.
    mutating func setMode(_ new: QuitMode, _ now: Date, _ cal: Calendar = .current) {
        guard new != mode else { return }
        freezePast(now, cal)
        mode = new
        if new == .taper { planStart = now }
    }
}

// MARK: - Les séries et l'historique

extension PactState {
    /// Le dernier sachet déclaré, sinon le départ.
    var pouchFreeSince: Date? { events.map(\.t).max() ?? start }

    /// Le temps sans sachet, en secondes.
    func pouchFreeSeconds(_ now: Date) -> TimeInterval {
        guard let since = pouchFreeSince else { return 0 }
        return max(0, now.timeIntervalSince(since))
    }

    /// La plus longue période sans sachet depuis le départ, celle en cours comprise.
    func bestPouchFreeSeconds(_ now: Date) -> TimeInterval {
        guard let start else { return 0 }
        var best = 0.0, from = start
        for e in events.sorted(by: { $0.t < $1.t }) {
            best = max(best, e.t.timeIntervalSince(from))
            from = max(from, e.t)
        }
        return max(best, now.timeIntervalSince(from))
    }

    /// Les jours d'affilée dans le plan, aujourd'hui compris tant qu'il tient.
    func onPlanStreak(_ now: Date, _ cal: Calendar = .current) -> Int {
        guard let start else { return 0 }
        let first = cal.startOfDay(for: start)
        var day = cal.startOfDay(for: now), n = 0
        while day >= first, used(on: day, cal) <= limit(on: day, cal) {
            n += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return n
    }

    /// Les jours du départ à aujourd'hui, le plus récent d'abord.
    func history(_ now: Date, days: Int = 14, _ cal: Calendar = .current) -> [DayLine] {
        guard let start else { return [] }
        let first = cal.startOfDay(for: start)
        var day = cal.startOfDay(for: now), out: [DayLine] = []
        while day >= first, out.count < days {
            out.append(DayLine(day: day, used: used(on: day, cal), limit: limit(on: day, cal)))
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return out
    }

    /// Tous les jours tenus depuis le départ : un écart ne les efface pas.
    func daysOnPlan(_ now: Date, _ cal: Calendar = .current) -> Int {
        history(now, days: 100_000, cal).filter(\.onPlan).count
    }

    /// Les envies surmontées avec le SOS.
    var cravingsBeaten: Int { cravings.count }
}

// MARK: - Ce que l'utilisateur fait

extension PactState {
    /// La fin de l'installation : le pacte commence maintenant.
    mutating func begin(_ now: Date) {
        pouchesPerDay = min(max(1, pouchesPerDay), 60)
        pouchesPerCan = max(1, pouchesPerCan)
        canPrice = max(0, canPrice)
        goalAmount = max(1, goalAmount)
        if weekly.count != Self.planWeeks || weekly.contains(where: { $0 > pouchesPerDay }) {
            weekly = Self.suggestedPlan(for: pouchesPerDay)
        }
        start = now
        planStart = now
        goalBase = 0
        events = []
        frozen = [:]
        cravings = []
        onboarded = true
    }

    /// Déclare des sachets pris. En arrêt net c'est un écart : la série repart, le reste demeure.
    mutating func log(_ count: Int, _ now: Date) {
        events.append(UseEvent(t: now, n: max(1, count)))
    }

    /// Annule la dernière déclaration (un toucher de trop), seulement si elle date de moins de 10 minutes.
    @discardableResult
    mutating func undoLast(_ now: Date) -> Bool {
        guard let last = events.last, now.timeIntervalSince(last.t) < 600 else { return false }
        events.removeLast()
        return true
    }

    mutating func beatCraving(_ now: Date) {
        cravings.append(now)
        if cravings.count > 2000 { cravings.removeFirst(cravings.count - 2000) }
    }

    /// Un code d'invitation de 6 caractères, sans lettres ni chiffres qui se confondent.
    static func newInviteCode(using generator: inout some RandomNumberGenerator) -> String {
        let alphabet = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
        return String((0..<6).map { _ in alphabet.randomElement(using: &generator) ?? "A" })
    }

    /// Un code tapé par l'utilisateur, remis au propre. nil s'il n'a pas 6 caractères.
    static func cleanCode(_ raw: String) -> String? {
        let code = raw.uppercased().filter { $0.isLetter || $0.isNumber }
        return code.count == 6 ? code : nil
    }
}

// MARK: - L'affichage des nombres (le même dans l'appli et les widgets)

enum PactFormat {
    /// « $12.34 », toujours en dollars : l'appli est pensée pour le marché américain.
    static func money(_ value: Double) -> String {
        let cents = Int((max(0, value) * 100 + 1e-6).rounded(.down))
        return "$" + grouped(cents / 100) + "." + String(format: "%02d", cents % 100)
    }

    /// « $1,284 », sans les cents, pour les montants ronds.
    static func dollars(_ value: Double) -> String {
        "$" + grouped(Int(max(0, value).rounded()))
    }

    /// Les trois chiffres après les cents : ceux qui bougent sous les yeux.
    static func micro(_ value: Double) -> String {
        let v = max(0, value) * 100 + 1e-6
        return String(format: "%03d", min(999, Int(((v - v.rounded(.down)) * 1000).rounded(.down))))
    }

    static func grouped(_ n: Int) -> String {
        var out = "", digits = String(abs(n))
        while digits.count > 3 {
            out = "," + digits.suffix(3) + out
            digits = String(digits.dropLast(3))
        }
        return (n < 0 ? "-" : "") + digits + out
    }

    /// « 3d 04:12:08 » ou « 04:12:08 » : le temps sans sachet.
    static func clock(_ seconds: TimeInterval) -> String {
        let s = Int(max(0, seconds))
        let hms = String(format: "%02d:%02d:%02d", (s % 86_400) / 3600, (s % 3600) / 60, s % 60)
        return s >= 86_400 ? "\(s / 86_400)d \(hms)" : hms
    }

    /// « 3 days », « 5 h », « 12 min » : le temps en un mot.
    static func span(_ seconds: TimeInterval) -> String {
        let s = Int(max(0, seconds))
        if s >= 86_400 { return s / 86_400 == 1 ? "1 day" : "\(s / 86_400) days" }
        if s >= 3600 { return "\(s / 3600) h" }
        return "\(s / 60) min"
    }
}
