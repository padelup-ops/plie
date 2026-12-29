#if DEBUG
import Foundation
import QuittanceData
import QuittanceEngine
import SwiftData
import UIKit

/// Les écrans des captures : l'app lancée avec `-shot accueil` s'ouvre sur cet écran, avec un bail inventé et une date figée.
/// Rien n'est enregistré, et rien de ceci n'est dans la version publiée.
enum Shot: String {
    case accueil, paye, recu, aide, demo, versement, document, reglages, bail, revision, paywall, rappel
    case bienvenue, logement, loyer, signature

    static let requested: Shot? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-shot"), index + 1 < arguments.count else { return nil }
        return Shot(rawValue: arguments[index + 1])
    }()

    var setupStep: SetupFlow.Step? {
        switch self {
        case .bienvenue: return .landlord
        case .logement: return .home
        case .loyer: return .rent
        case .signature: return .signature
        default: return nil
        }
    }

    /// Les écrans de la version gratuite, et tous les autres comme un abonné les voit.
    @MainActor
    var pro: ProStore { .sample(isPro: ![.accueil, .demo, .paywall].contains(self), used: 1) }

    /// Les rappels sont allumés sur la capture des réglages. Dans l'essai au doigt (`rappel`), c'est le doigt qui les allume.
    @MainActor
    var reminders: Reminders {
        let defaults = UserDefaults(suiteName: "captures")!
        defaults.removeObject(forKey: "rappels")
        if self == .reglages { defaults.set(true, forKey: "rappels") }
        defaults.removeObject(forKey: "rappels.heure")
        return Reminders(defaults: defaults)
    }

    @MainActor
    func prepare(_ context: ModelContext) {
        Today.fixed = Day(2026, 12, 5)
        guard setupStep == nil else { return }
        let landlord = Landlord(name: "Dominique Bernard", address: Address(street: "4 place des Tilleuls", postalCode: "69003", city: "Lyon"))
        let home = Home(address: Address(street: "12 rue des Lilas\n2e étage, porte gauche", postalCode: "69007", city: "Lyon"), energyClass: .c)
        let lease = Lease(
            tenants: ["Camille Martin", "Alex Durand"], start: Day(2025, 7, 20)!, trackedFrom: Day(2026, 8, 1)!, rent: Money(euros: 600),
            charges: Money(euros: 50), chargesKind: .provision, housingAid: self == .aide ? Money(euros: 200) : .zero, dueDay: 5,
            hasRevisionClause: true, referenceQuarter: Quarter(2025, 2))
        context.insert(landlord)
        landlord.signature = Shot.sampleSignature
        landlord.homes.append(home)
        home.leases.append(lease)
        for month in 8...11 {
            let period = RentPeriod(year: 2026, month: month)
            pay(lease, period, month == 10 ? Money(euros: 500) : nil, on: Day(2026, month, 5)!)
        }
        let december = RentPeriod(year: 2026, month: 12)
        switch self {
        case .paye, .document, .paywall: pay(lease, december, nil, on: Day(2026, 12, 5)!)
        case .recu: pay(lease, december, Money(euros: 300), on: Day(2026, 12, 5)!)
        case .aide: pay(lease, december, nil, on: Day(2026, 12, 5)!)
        default: break
        }
        try? context.save()
    }

    private func pay(_ lease: Lease, _ month: RentPeriod, _ amount: Money?, on day: Day) {
        try? lease.receive(amount, on: day, for: month)
        _ = try? lease.issueDocument(for: month, on: day)
    }

    private var opensSheet: Bool { [.versement, .document, .reglages, .bail, .revision, .paywall, .rappel].contains(self) }

    @MainActor
    private static var window: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }

    /// Dit au script de capture que l'écran est en place, avec un fichier `pret` dans Documents. Pour la démonstration, la filme.
    @MainActor
    func report() async {
        if self == .demo { await film() }
        for _ in 0..<200 {
            try? await Task.sleep(for: .seconds(0.3))
            guard let root = Shot.window?.rootViewController else { continue }
            if !opensSheet { break }
            if let sheet = root.presentedViewController, !sheet.isBeingPresented, sheet.transitionCoordinator == nil { break }
        }
        try? await Task.sleep(for: .seconds(3))
        try? Data().write(to: .documentsDirectory.appending(path: "pret"))
    }

    /// L'app se photographie elle-même pendant que la démonstration se joue au ralenti : le nom de l'image est l'instant en millisecondes.
    @MainActor
    private func film() async {
        let folder = URL.documentsDirectory.appending(path: "film")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let start = ContinuousClock.now
        while start.duration(to: .now) < .seconds(4.4 * Motion.pace) {
            if let window = Shot.window {
                let time = start.duration(to: .now)
                let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
                }
                let name = String(format: "%06d.jpg", Int(time / .milliseconds(1)))
                try? image.jpegData(compressionQuality: 0.85)?.write(to: folder.appending(path: name))
            }
            try? await Task.sleep(for: .seconds(0.05))
        }
    }

    /// Un paraphe inventé.
    static let sampleSignature: Signature = {
        let loop = (0...40).map { i -> Signature.Point in
            let t = Double(i) / 40 * 2 * .pi
            return .init(x: 90 + 26 * sin(t) + Double(i) * 0.6, y: 95 - 34 * cos(t))
        }
        let wave = (0...60).map { i -> Signature.Point in
            let t = Double(i) / 60
            return .init(x: 114 + 130 * t, y: 95 + (1 - t) * 20 * sin(t * 8 * .pi))
        }
        let line = (0...20).map { i -> Signature.Point in
            let t = Double(i) / 20
            return .init(x: 80 + 175 * t, y: 136 - 12 * t + 4 * sin(t * .pi))
        }
        return Signature(strokes: [loop, wave, line])
    }()
}
#endif
