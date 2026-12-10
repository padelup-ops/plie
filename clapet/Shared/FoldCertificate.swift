import Foundation

/// Le certificat de pliage, pour vendre son Duo d'occasion : le nombre de plis de cette charnière, depuis quand, la
/// moyenne par jour et le dernier bilan de la charnière. Compté par Foldly sur ce téléphone : ce n'est pas un document
/// du fabricant, et le certificat le dit. S'il y a eu des corrections à la main ou un import, il le dit aussi.
struct FoldCertificate: Equatable {
    /// Les plis de ce Duo (depuis « J'ai un nouvel iPhone Duo », sinon depuis le début), dans l'unité choisie.
    let folds: Int
    /// Le premier jour compté pour ce Duo.
    let since: Date?
    /// Les jours écoulés depuis (le premier compris).
    let days: Int
    let perDay: Double
    /// La part des 100 000 plis du test public d'endurance (0…1).
    let benchmarkShare: Double
    /// Le dernier bilan de santé de cette charnière, comparé au premier.
    let checkupDate: Date?
    let checkupLevel: HingeCheckup.Level?
    let handEdited: Bool
    let issued: Date

    static let benchmark = 100_000

    init(stats: ClapetStats, checkups: [HingeCheckup], now: Date = Date()) {
        let start = stats.duoSince ?? stats.firstDay.flatMap(ClapetStats.date)
        folds = FoldUnit.shown(stats.duoCloses)
        since = start
        let cal = Calendar.current
        days = start.map { max(1, (cal.dateComponents([.day], from: cal.startOfDay(for: $0), to: cal.startOfDay(for: now)).day ?? 0) + 1) } ?? 0
        perDay = days > 0 ? Double(folds) / Double(days) : 0
        benchmarkShare = Double(stats.duoCloses) / Double(Self.benchmark)
        let mine = checkups.filter { $0.date >= (stats.duoSince ?? .distantPast) }.sorted { $0.date < $1.date }
        if let last = mine.last {
            checkupDate = last.date
            checkupLevel = mine.count > 1 ? HingeCheckup.overall(HingeCheckup.compare(last, to: mine.first)) : .reference
        } else {
            checkupDate = nil
            checkupLevel = nil
        }
        handEdited = stats.handEdited
        issued = now
    }
}
