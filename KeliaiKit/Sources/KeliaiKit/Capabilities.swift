import Foundation

extension KeyedEncodingContainer {
    /// Kaip vebe: laukas siunčiamas visada, `nil` — kaip `null` (serveriui — „nuimti").
    mutating func encodeOrNull<T: Encodable>(_ value: T?, forKey key: Key) throws {
        if let value { try encode(value, forKey: key) } else { try encodeNil(forKey: key) }
    }
}

public extension Me {
    /// Administratorius (`isAdmin`).
    var isAdmin: Bool { roles.contains(.admin) }

    /// Galimybė pagal roles (`can` iš `permissions.ts`). Čia — tik programėlėje naudojamos galimybės;
    /// serveris vis tiek tikrina pats, tai lemia tik mygtukų rodymą.
    func can(_ capability: String) -> Bool {
        let allowed: [Role]
        switch capability {
        case "materials.prices", "materials.writeoff.book":
            allowed = [.admin, .executive, .manager, .storekeeper, .accountant]
        default:
            allowed = [.admin]
        }
        return roles.contains { allowed.contains($0) }
    }
}
