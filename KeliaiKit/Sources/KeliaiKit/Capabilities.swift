import Foundation

extension KeyedEncodingContainer {
    /// Kaip vebe: laukas siunčiamas visada, `nil` — kaip `null` (serveriui — „nuimti").
    mutating func encodeOrNull<T: Encodable>(_ value: T?, forKey key: Key) throws {
        if let value { try encode(value, forKey: key) } else { try encodeNil(forKey: key) }
    }
}

/// Programėlėje naudojamos galimybės (`capabilities` iš serverio `permissions.ts`) ir rolės, kurioms jos
/// suteiktos (`rolePolicies[rolė].caps`). Lentelė aiški: nauja galimybė programėlėje — nauja eilutė čia ir
/// teste (`CapabilitiesTests`); numatytosios reikšmės nėra, neįrašyta galimybė nesuteikiama niekam.
public enum Capability: String, CaseIterable, Sendable {
    /// Įrašyti medžiagų pirkimo kainas.
    case materialsPrices = "materials.prices"
    /// Nurašymas: pažymėti „nurašyta apskaitoje“.
    case materialsWriteoffBook = "materials.writeoff.book"

    /// Rolės, turinčios šią galimybę.
    public var roles: [Role] {
        switch self {
        case .materialsPrices:
            return [.admin, .executive, .manager, .storekeeper, .accountant]
        case .materialsWriteoffBook:
            return [.admin, .executive, .manager, .storekeeper, .accountant]
        }
    }
}

public extension Me {
    /// Administratorius (`isAdmin`).
    var isAdmin: Bool { roles.contains(.admin) }

    /// Galimybė pagal roles (`can` iš `permissions.ts`). Serveris vis tiek tikrina pats — tai lemia tik
    /// mygtukų rodymą.
    func can(_ capability: Capability) -> Bool {
        let allowed = capability.roles
        return roles.contains { allowed.contains($0) }
    }
}
