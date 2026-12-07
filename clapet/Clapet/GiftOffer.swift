import SwiftUI
import UserNotifications

// MARK: - Black Friday prolongé
//
// Foldly+ à moitié prix avec le code FOLDLY50 (code d'offre App Store, 1,99 € au lieu de 3,99 € en France),
// jusqu'au jeudi 31 décembre inclus. Le Black Friday (code BLACKFRIDAY, fini le 30 novembre) a si bien marché qu'il
// est prolongé : Apple ne permet pas de repousser la date d'un code, d'où ce deuxième code sur la même offre. Réservé à ceux qui n'ont pas encore acheté Foldly+.
// - Une carte sur l'accueil, pour tous ceux qui n'ont pas Foldly+. On peut la fermer :
//   elle revient une seule fois le dernier jour, puis plus jamais.
// - Un seul rappel, le dernier jour à 18 h, seulement si les notifications sont déjà autorisées.
// - Le bouton ouvre l'App Store avec le code déjà rempli ; l'achat arrive dans l'app par Transaction.updates.

enum GiftOffer {
    static let code = "FOLDLY50"
    static var redeemURL: URL {
        URL(string: "https://apps.apple.com/redeem?ctx=offercodes&id=\(UpdateCheck.appID)&code=\(code)")!
    }

    private static var paris: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        return cal
    }

    private static func day(_ m: Int, _ d: Int, hour: Int = 0) -> Date {
        var c = DateComponents()
        c.year = m == 1 ? 2027 : 2026; c.month = m; c.day = d; c.hour = hour
        return paris.date(from: c) ?? .distantPast
    }

    /// Fin de l'offre : le 1er janvier 2027 à 0 h (heure de Paris).
    static var end: Date { day(1, 1) }
    /// Le dernier jour : le jeudi 31 décembre.
    static var lastDay: Date { day(12, 31) }

    private static let stageKey = "blackFridayExtended2026HiddenStage"
    private static let reminderID = "foldly.blackfridayextended2026"

    /// -demoGift : la carte s'affiche même avec l'historique de démo (captures).
    static var demo: Bool { ProcessInfo.processInfo.arguments.contains("-demoGift") }

    /// Depuis la 1.0.33, l'app ne met plus le code en avant (ni carte, ni mention sur l'écran Foldly+, ni rappel) :
    /// le prix de Foldly+ monte, et la moitié des acheteurs passaient par le code. Le code lui-même reste valable
    /// sur l'App Store jusqu'au 31 décembre, comme annoncé, pour ceux qui l'ont déjà vu.
    static let advertised = false

    static var isOn: Bool { advertised && Date() < end }

    static func shouldShow(_ stats: ClapetStats, hasPlus: Bool, now: Date = Date()) -> Bool {
        if demo { return !hasPlus }
        guard advertised, !hasPlus, !Demo.seeded, now < end else { return false }
        switch UserDefaults.standard.integer(forKey: stageKey) {
        case 0: return true
        case 1: return now >= lastDay
        default: return false
        }
    }

    /// Fermer : la carte revient le dernier jour (une fois), puis disparaît.
    static func hide(now: Date = Date()) {
        let d = UserDefaults.standard
        d.set(now >= lastDay ? 2 : max(1, d.integer(forKey: stageKey) + 1), forKey: stageKey)
    }

    /// Le rappel du dernier jour (31 décembre, 18 h), une seule fois, sans demander l'autorisation.
    static func scheduleReminder(_ stats: ClapetStats, hasPlus: Bool) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["foldly.gift", "foldly.gift2000", "foldly.blackfriday2026"])
        // Plus de rappel : celui déjà programmé par une version précédente est retiré.
        guard advertised else { cancelReminder(); return }
        guard !hasPlus, !Demo.seeded else { return }
        let fire = day(12, 31, hour: 18)
        guard Date() < fire else { return }
        Task {
            let center = UNUserNotificationCenter.current()
            switch await center.notificationSettings().authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                let content = UNMutableNotificationContent()
                content.title = String(localized: "Last day of the Foldly+ offer")
                content.body = String(localized: "Foldly+ is half price until tonight with the code FOLDLY50. Paid once, yours for good.")
                content.userInfo = ["url": "clapet://offer"]
                let comps = paris.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let request = UNNotificationRequest(identifier: reminderID, content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
                try? await center.add(request)
            default:
                break
            }
        }
    }

    static func cancelReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminderID])
    }
}

/// La carte de l'accueil : Black Friday, Foldly+ à moitié prix avec le code.
struct GiftCard: View {
    var onHide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "tag.fill")
                    .font(.title2)
                    .foregroundStyle(Color.dfAccent)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Black Friday extended")
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Foldly+ is half price until December 31 with the code FOLDLY50. Paid once, yours for good.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.dfFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Not now"))
            }
            GiftCodeButton()
        }
    }
}

/// « Utiliser le code FOLDLY50 » : ouvre l'App Store avec le code rempli.
struct GiftCodeButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button { openURL(GiftOffer.redeemURL) } label: {
            Label { Text("Use the code FOLDLY50") } icon: { Image(systemName: "tag") }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .tint(.dfAccent)
        .foregroundStyle(Color.dfOnAccent)
    }
}
