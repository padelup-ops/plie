import Foundation
import Security

/// The person's settings, shared by the app and the Safari extension. The extension keeps them in its own storage
/// (where every open page reads them); a copy lives here, in the keychain group both share, so that the app can show
/// and change them. Each side stamps what it writes with the time, and the latest wins: the extension's background
/// script brings the two together whenever a page opens or comes back (see background.js, `sync`).
///
/// `values`: { prefs: { speed, scrollSpeed, … }, haptics, wide } as the extension stores them.
enum SharedPrefs {
    struct Saved {
        var values: [String: Any]
        var stamp: Double // milliseconds since 1970, as in JavaScript
    }

    // The keychain group of both targets (Foldpad.entitlements, FoldpadExtension.entitlements) is their default
    // group, so nothing below names it: the item lands there.
    private static let service = "com.padelup.foldpad.shared"
    private static let account = "settings"

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func read() -> Saved? {
        var ask = query
        ask[kSecReturnData as String] = true
        ask[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(ask as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let values = object["values"] as? [String: Any] else { return nil }
        let stamp = (object["stamp"] as? NSNumber)?.doubleValue ?? 0
        return Saved(values: values, stamp: stamp)
    }

    @discardableResult
    static func write(_ saved: Saved) -> Bool {
        let object: [String: Any] = ["values": saved.values, "stamp": saved.stamp]
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object) else { return false }
        var status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            status = SecItemAdd(add as CFDictionary, nil)
        }
        return status == errSecSuccess
    }

    static var now: Double { (Date().timeIntervalSince1970 * 1000).rounded() }

    /// The extension brings what it has: the latest of the two is kept here and given back.
    static func meet(values: [String: Any], stamp: Double) -> Saved? {
        let saved = read()
        if !values.isEmpty, saved == nil || stamp > saved!.stamp {
            let theirs = Saved(values: values, stamp: stamp)
            write(theirs)
            return theirs
        }
        return saved
    }
}
