import Foundation
import Security

// Où le pacte est gardé : dans le trousseau de l'iPhone, que l'appli partage avec ses widgets
// (groupe « ÉQUIPE.com.padelup.pouchpact.shared »). Rien ne quitte l'appareil.

enum PactVault {
    private static let service = "pouchpact.pact"
    private static let account = "state"
    #if !WIDGET
    private static let spare = "pouchpact.state"
    #endif

    /// Le groupe de trousseau commun à l'appli et aux widgets, écrit dans Info.plist par project.yml.
    private static var group: String? {
        guard let g = Bundle.main.object(forInfoDictionaryKey: "PactKeychainGroup") as? String, !g.isEmpty, !g.hasPrefix(".") else { return nil }
        return g
    }

    private static func query(_ group: String?) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        if let group { q[kSecAttrAccessGroup as String] = group }
        return q
    }

    private static func read(_ group: String?) -> PactState? {
        var q = query(group)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(PactState.self, from: data)
    }

    /// Le pacte enregistré, ou nil s'il n'y en a pas (ou si l'iPhone n'a pas encore été déverrouillé).
    static func load() -> PactState? {
        if let group, let s = read(group) { return s }
        if let s = read(nil) { return s }
        #if !WIDGET
        // Secours : la copie de l'appli (sans groupe partagé, en développement).
        if let data = UserDefaults.standard.data(forKey: spare) { return try? JSONDecoder().decode(PactState.self, from: data) }
        #endif
        return nil
    }

    private static func write(_ data: Data, _ group: String?) -> OSStatus {
        let q = query(group)
        // Lisible dès le premier déverrouillage : les widgets de l'écran verrouillé en ont besoin.
        let attrs: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        var status = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            var add = q
            add.merge(attrs) { $1 }
            status = SecItemAdd(add as CFDictionary, nil)
        }
        return status
    }

    static func save(_ state: PactState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        #if !WIDGET
        UserDefaults.standard.set(data, forKey: spare)
        #endif
        if group == nil || write(data, group) != errSecSuccess { _ = write(data, nil) }
    }

    static func erase() {
        #if !WIDGET
        UserDefaults.standard.removeObject(forKey: spare)
        #endif
        for g in [group, nil] { SecItemDelete(query(g) as CFDictionary) }
    }
}
