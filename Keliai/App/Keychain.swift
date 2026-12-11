import Foundation
import Security

/// Kurios sesijos žetonas: sistemos (Microsoft), kelionės lapo (SMS, `dsid`) ar savitarnos (SMS, `msid`).
enum SessionKind: String {
    case system = "session"
    case lapas
    case mano
}

/// Sesijos žetonas — tik Keychain, tik šiame įrenginyje (be iCloud sinchronizacijos), atskirai kiekvienam serveriui
/// ir kiekvienai sesijos rūšiai.
enum Keychain {
    private static func query(_ server: ServerEnvironment, _ kind: SessionKind) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "lt.tkeliai.keliai.\(kind.rawValue)",
            kSecAttrAccount as String: server.host,
        ]
    }

    static func token(for server: ServerEnvironment, _ kind: SessionKind = .system) -> String? {
        var q = query(server, kind)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(token: String, for server: ServerEnvironment, _ kind: SessionKind = .system) throws {
        delete(for: server, kind)
        var q = query(server, kind)
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: "Keychain", code: Int(status),
                          userInfo: [NSLocalizedDescriptionKey: "Nepavyko išsaugoti prisijungimo (\(status))."])
        }
    }

    static func delete(for server: ServerEnvironment, _ kind: SessionKind = .system) {
        SecItemDelete(query(server, kind) as CFDictionary)
    }
}
