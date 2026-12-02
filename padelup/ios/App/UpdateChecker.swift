import StoreKit
import SwiftUI

// « Mets l'app à jour » : les mises à jour automatiques d'iOS ne passent pas toujours. L'app regarde elle-même s'il
// existe une version plus récente que la sienne, et le dit avec un bouton :
// - installée depuis l'App Store : version publiée sur l'App Store (recherche publique d'Apple, sans clé) ;
// - installée depuis TestFlight : dernière version envoyée sur TestFlight (publiée par la compilation), bouton TestFlight.
// Au plus une vérification toutes les 6 heures ; « Plus tard » la fait taire 3 jours pour cette version.

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    struct Available: Equatable {
        let label: String      // « 1.3 » ou « 39 » (TestFlight)
        let url: URL
        let testFlight: Bool
    }

    @Published private(set) var available: Available?
    /// Vérification faite, rien de plus récent (pour le dire quand on vérifie à la main).
    @Published private(set) var upToDate = false

    /// Dernière version envoyée sur TestFlight (écrite par la compilation : « envoyé : build 39 »).
    static let testFlightLatest = URL(string: "https://raw.githubusercontent.com/padelup-ops/plie/ci-padelup-ios/testflight.txt")!

    var installedVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }
    var installedBuild: Int { Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 }

    func check(force: Bool = false) async {
        guard ShotMode.current == nil else { return }
        let defaults = UserDefaults.standard
        if !force, let last = defaults.object(forKey: "update.lastCheck") as? Date, Date().timeIntervalSince(last) < 6 * 3600 { return }
        defaults.set(Date(), forKey: "update.lastCheck")
        let found: Available?
        switch await source() {
        case .appStore: found = await checkAppStore()
        case .testFlight: found = await checkTestFlight()
        case .none: found = nil
        }
        upToDate = found == nil
        if let found, let snoozed = defaults.object(forKey: "update.snoozed." + found.label) as? Date,
           Date().timeIntervalSince(snoozed) < 3 * 86400, !force {
            available = nil
            return
        }
        available = found
    }

    /// « Plus tard » : plus de message pour cette version pendant 3 jours.
    func snooze() {
        if let a = available { UserDefaults.standard.set(Date(), forKey: "update.snoozed." + a.label) }
        withAnimation(.snappy) { available = nil }
    }

    // MARK: D'où vient l'app installée

    private enum Source { case appStore, testFlight }

    private func source() async -> Source? {
        if let result = try? await AppTransaction.shared, case .verified(let t) = result {
            switch t.environment {
            case .production: return .appStore
            case .sandbox: return .testFlight
            default: return nil            // Xcode : rien à proposer
            }
        }
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" ? .testFlight : .appStore
    }

    private func checkAppStore() async -> Available? {
        guard let bundle = Bundle.main.bundleIdentifier,
              let url = URL(string: "https://itunes.apple.com/lookup?bundleId=\(bundle)&country=fr"),
              let response = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: response.0) as? [String: Any],
              let first = (json["results"] as? [[String: Any]])?.first,
              let version = first["version"] as? String,
              let store = (first["trackViewUrl"] as? String).flatMap(URL.init(string:)) else { return nil }
        return Self.isNewer(version, than: installedVersion) ? Available(label: version, url: store, testFlight: false) : nil
    }

    private func checkTestFlight() async -> Available? {
        var req = URLRequest(url: Self.testFlightLatest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        guard let response = try? await URLSession.shared.data(for: req),
              let text = String(data: response.0, encoding: .utf8),
              let match = text.range(of: #"build (\d+)"#, options: .regularExpression),
              let build = Int(text[match].filter(\.isNumber)),
              build > installedBuild,
              let testFlight = URL(string: "itms-beta://") else { return nil }
        return Available(label: String(build), url: testFlight, testFlight: true)
    }

    /// « 1.10 » > « 1.9 » : comparaison nombre par nombre.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }
}

/// Le message, en haut de l'accueil : une nouvelle version existe, un bouton pour l'installer.
struct UpdateBanner: View {
    @ObservedObject var checker = UpdateChecker.shared
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let a = checker.available {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "arrow.down.circle.fill").font(.system(size: 22)).foregroundStyle(UI.court)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(a.testFlight ? "Nouvelle version de test (\(a.label))" : "Nouvelle version \(a.label) disponible")
                            .font(UI.headline()).foregroundStyle(UI.ink)
                        Text(a.testFlight
                             ? "Les mises à jour automatiques ne passent pas toujours : installe-la dans TestFlight pour avoir les dernières corrections."
                             : "Les mises à jour automatiques ne passent pas toujours : installe-la pour avoir les dernières corrections.")
                            .font(UI.caption()).foregroundStyle(UI.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 10) {
                    Button(a.testFlight ? "Ouvrir TestFlight" : "Mettre à jour") { openURL(a.url) }
                        .buttonStyle(PrimaryButtonStyle())
                    Button("Plus tard") { checker.snooze() }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(UI.raised))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(UI.rule, lineWidth: 1))
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

/// Profil : vérifier à la main, et la réponse (« dernière version » ou le message de mise à jour).
struct UpdateStatus: View {
    @ObservedObject var checker = UpdateChecker.shared
    @State private var checking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button(checking ? "Vérification…" : "Vérifier les mises à jour") {
                    checking = true
                    Task { await checker.check(force: true); checking = false }
                }
                .buttonStyle(LinkButtonStyle())
                .disabled(checking)
                if checker.upToDate && checker.available == nil && !checking {
                    Text("Tu as la dernière version.").font(UI.caption()).foregroundStyle(UI.muted)
                }
            }
            UpdateBanner()
        }
    }
}
