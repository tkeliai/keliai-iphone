import Foundation
import Security

/// Sesijos žetonas — tik Keychain, tik šiame įrenginyje (be iCloud sinchronizacijos), atskirai kiekvienam serveriui.
enum Keychain {
    private static let service = "lt.tkeliai.keliai.session"

    private static func query(_ server: ServerEnvironment) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: server.host,
        ]
    }

    static func token(for server: ServerEnvironment) -> String? {
        var q = query(server)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(token: String, for server: ServerEnvironment) throws {
        delete(for: server)
        var q = query(server)
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: "Keychain", code: Int(status),
                          userInfo: [NSLocalizedDescriptionKey: "Nepavyko išsaugoti prisijungimo (\(status))."])
        }
    }

    static func delete(for server: ServerEnvironment) {
        SecItemDelete(query(server) as CFDictionary)
    }
}
