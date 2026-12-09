import Foundation
import Security

enum Keychain {
    // Made on each use: a stored [String: Any] isn't Sendable, which Swift 6 requires.
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "io.github.quesadillazilla.haclicker",
            kSecAttrAccount as String: "ha-token",
        ]
    }

    /// True when a token is saved but macOS didn't hand it over: the user clicked Deny,
    /// or the app's signature changed with an update and access wasn't granted again.
    /// Settings says so, instead of looking like a first run.
    nonisolated(unsafe) private(set) static var readFailed = false

    static func read() -> String {
        var q = query
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        readFailed = status != errSecSuccess && status != errSecItemNotFound
        guard status == errSecSuccess, let data = item as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Replaces the token in place, so a failed save leaves the old one where it was.
    /// An empty token removes it.
    @discardableResult
    static func save(_ token: String) -> Bool {
        guard !token.isEmpty else {
            let status = SecItemDelete(query as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let data = Data(token.utf8)
        var status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var q = query
            q[kSecValueData as String] = data
            status = SecItemAdd(q as CFDictionary, nil)
        }
        if status == errSecSuccess { readFailed = false }
        return status == errSecSuccess
    }
}
