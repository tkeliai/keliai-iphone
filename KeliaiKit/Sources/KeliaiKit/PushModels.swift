import Foundation

// Pranešimai į telefoną (APNs): `POST /api/reminders/push/apns`, `push/apns/remove`, `push/test`.

/// Įrenginio žetono registracija. `environment` — `sandbox` (iš Xcode) arba `production` (TestFlight, App Store).
public struct ApnsRegisterInput: Encodable, Sendable, Equatable {
    public let token: String
    public let environment: String

    public init(token: String, environment: String) {
        self.token = token
        self.environment = environment
    }
}

public struct ApnsRemoveInput: Encodable, Sendable, Equatable {
    public let token: String

    public init(token: String) {
        self.token = token
    }
}

/// Atsakymas į registraciją ir pašalinimą: kiek žmogaus įrenginių gauna pranešimus.
public struct PushDevices: Codable, Sendable, Equatable {
    public let devices: Int
}

/// `POST /api/reminders/push/test`.
public struct PushTestResult: Codable, Sendable, Equatable {
    public let sent: Int
    public let failed: Int?
    public let devices: Int?
}

public enum ApnsToken {
    /// iOS duoda žetoną baitais; serveriui — šešioliktainis, mažosiomis raidėmis.
    public static func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    /// Ar tekstas tinka serveriui (`apnsRegisterInput`: 64–200 šešioliktainių ženklų).
    public static func isValid(_ token: String) -> Bool {
        (64...200).contains(token.count) && token.allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}

/// Kur atidaryti programėlę palietus pranešimą (`url` iš pranešimo — veb kelias).
public enum PushRoute: Equatable, Sendable {
    case reminders
    /// Kelionės lapai — laukia patvirtinimo.
    case waybills
    /// Pranešta apie mašinos gedimą.
    case machine(id: String)
    case home

    public static func parse(_ url: String?) -> PushRoute {
        guard let url, let parts = URLComponents(string: url) else { return .home }
        let path = parts.path.hasSuffix("/") && parts.path.count > 1 ? String(parts.path.dropLast()) : parts.path
        switch path {
        case "/priminimai", "/m/priminimai":
            return .reminders
        case "/m/keliones-lapai", "/keliones-lapai":
            return .waybills
        case "/technika":
            if let id = parts.queryItems?.first(where: { $0.name == "machineId" })?.value, !id.isEmpty {
                return .machine(id: id)
            }
            return .home
        default:
            return .home
        }
    }
}
