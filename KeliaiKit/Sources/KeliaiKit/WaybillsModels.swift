import Foundation

// Kelionės lapai telefone (personalui) — openapi: WaybillDayList, WaybillDayInput, WaybillCreateInput.

public struct WaybillMachine: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let code: String?
    public let name: String
    public let plate: String?
    public let typeName: String
    /// `KM` | `MOTO` | `BOTH` | nil.
    public let meter: String?

    public init(id: String, code: String?, name: String, plate: String?, typeName: String, meter: String?) {
        self.id = id
        self.code = code
        self.name = name
        self.plate = plate
        self.typeName = typeName
        self.meter = meter
    }

    public var title: String { [code, name].compactMap { $0 }.joined(separator: " ") }
}

public struct WaybillDayValues: Codable, Sendable, Equatable {
    public struct Driver: Codable, Sendable, Equatable {
        public let id: String
        public let name: String
    }

    public let date: String
    public let fuel: Double?
    public let fuelOther: Double?
    public let odo: Double?
    public let hours: Double?
    public let oilEngine: Double?
    public let oilHydraulic: Double?
    public let oilTransmission: Double?
    public let grease: Double?
    public let adblue: Double?
    public let driver: Driver?
    public let note: String?
    public let updatedAt: String?

    public func value(_ field: WaybillField) -> Double? {
        switch field {
        case .odo: odo
        case .hours: hours
        case .fuel: fuel
        case .fuelOther: fuelOther
        case .oilEngine: oilEngine
        case .oilHydraulic: oilHydraulic
        case .oilTransmission: oilTransmission
        case .grease: grease
        case .adblue: adblue
        }
    }
}

/// Dienos įrašo skaitiniai laukai.
public enum WaybillField: String, CaseIterable, Sendable, Hashable {
    case odo, hours, fuel, fuelOther, oilEngine, oilHydraulic, oilTransmission, grease, adblue

    public static let fluids: [WaybillField] = [.oilEngine, .oilHydraulic, .oilTransmission, .grease, .adblue]

    /// Rodmenys — 1 skaitmuo po kablelio, skysčiai — 2.
    public var decimals: Int { self == .odo || self == .hours ? 1 : 2 }
    public var max: Double { decimals == 1 ? 9_999_999.9 : 9_999.99 }

    /// Tepalų pavadinimai (`waybillFluidLabels`).
    public var fluidLabel: String {
        switch self {
        case .oilEngine: "Variklio alyva (10W40)"
        case .oilHydraulic: "Hidraulinė alyva"
        case .oilTransmission: "Transmisinė alyva"
        case .grease: "Konsistencinis tepalas"
        case .adblue: "AdBlue"
        default: rawValue
        }
    }
}

public struct WaybillDayRow: Codable, Sendable, Equatable, Identifiable {
    public let machine: WaybillMachine
    public let mine: Bool
    public let waybillId: String?
    public let status: String?
    public let driver: String?
    public let day: WaybillDayValues?
    public let lastOdo: Double?
    public let lastHours: Double?

    public var id: String { machine.id }
    public var closed: Bool { status == "CLOSED" }
}

/// Dienos suvestinės eilutė („Diena · visos mašinos").
public struct WaybillDayActivity: Codable, Sendable, Equatable, Identifiable {
    public struct Work: Codable, Sendable, Equatable {
        public let site: SiteBrief?
        public let text: String
        public let deliveries: Int?
    }

    public let machine: WaybillMachine
    public let drivers: [String]?
    public let work: [Work]?
    public let startedAt: String?
    public let endedAt: String?
    public let active: Bool?
    public let confirmed: Int?
    public let pending: Int?
    public let returned: Int?
    public let minutes: Int?
    public let distance: Double?
    public let motoHours: Double?
    public let fuelIn: Double?

    public var id: String { machine.id }
}

public struct WaybillDayList: Codable, Sendable, Equatable {
    public struct Totals: Codable, Sendable, Equatable {
        public let machines: Int?
        public let minutes: Int?
        public let distance: Double?
        public let motoHours: Double?
        public let fuelIn: Double?
        public let deliveries: Int?
    }

    public let date: String
    public let rows: [WaybillDayActivity]?
    public let totals: Totals?
    public let machines: [WaybillDayRow]
}

public struct WaybillCreateInput: Encodable, Sendable {
    public let machineId: String
    public let month: String

    public init(machineId: String, month: String) {
        self.machineId = machineId
        self.month = month
    }
}

/// `POST /api/waybills` atsakyme reikia tik lapo id.
public struct WaybillRef: Codable, Sendable {
    public let id: String
}

/// `PUT /api/waybills/{id}/day` — visi laukai siunčiami (tuščias — `null`), kaip vebe.
public struct WaybillDayInput: Encodable, Sendable {
    public let date: String
    public let values: [WaybillField: Double]
    public let driverId: String?
    public let note: String?
    /// Dienos `updatedAt`, kai forma atidaryta: jei dieną pakeitė kitas — serveris atmes (409).
    public let expected: String?

    public init(date: String, values: [WaybillField: Double], driverId: String?, note: String?, expected: String?) {
        self.date = date
        self.values = values
        self.driverId = driverId
        self.note = note
        self.expected = expected
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }

        init(_ value: String) { stringValue = value }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(date, forKey: Key("date"))
        for field in WaybillField.allCases {
            if let v = values[field] {
                try c.encode(v, forKey: Key(field.rawValue))
            } else {
                try c.encodeNil(forKey: Key(field.rawValue))
            }
        }
        if let driverId { try c.encode(driverId, forKey: Key("driverId")) } else { try c.encodeNil(forKey: Key("driverId")) }
        if let note { try c.encode(note, forKey: Key("note")) } else { try c.encodeNil(forKey: Key("note")) }
        if let expected { try c.encode(expected, forKey: Key("expected")) } else { try c.encodeNil(forKey: Key("expected")) }
    }
}

/// `GET /api/driver/me` — plytelei: kiek eilučių laukia patvirtinimo.
public struct StaffWaybillMe: Codable, Sendable {
    public let pending: Int?
}

public enum WaybillRules {
    /// Lauko tekstas → skaičius: tuščia — `.empty`, netinkama — `.invalid` (`parseNum`).
    public enum Parsed: Equatable, Sendable {
        case empty
        case invalid
        case value(Double)
    }

    public static func parse(_ text: String, field: WaybillField) -> Parsed {
        let t = text.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00a0}", with: "")
            .replacingOccurrences(of: ",", with: ".")
        if t.isEmpty { return .empty }
        let parts = t.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, let whole = parts.first, !whole.isEmpty, whole.allSatisfy({ $0.isASCII && $0.isNumber }),
              parts.count == 1 || parts[1].allSatisfy({ $0.isASCII && $0.isNumber }),
              let n = Double(t.hasSuffix(".") ? String(t.dropLast()) : t), n.isFinite, n <= field.max
        else { return .invalid }
        let p = pow(10, Double(field.decimals))
        guard abs(n * p - (n * p).rounded()) < 1e-6 else { return .invalid }
        return .value(n)
    }

    /// Skaičius laukui: 12.5 → „12,5".
    public static func text(_ value: Double?) -> String {
        guard let value else { return "" }
        return Format.number(value, maxFraction: 2).replacingOccurrences(of: "\u{00a0}", with: "")
    }

    /// Skaičius rodymui (`lt`): „—", kai nėra.
    public static func show(_ value: Double?, digits: Int = 2) -> String {
        guard let value else { return "—" }
        return Format.number(value, maxFraction: digits)
    }

    public static func hasKm(_ meter: String?) -> Bool { meter != "MOTO" }
    public static func hasMoto(_ meter: String?) -> Bool { meter == "MOTO" || meter == "BOTH" }

    /// Trumpa dienos santrauka sąrašo eilutėje: rodmenys ir kuras.
    public static func summary(_ day: WaybillDayValues?) -> String {
        guard let d = day else { return "" }
        var parts: [String] = []
        if let odo = d.odo { parts.append("\(show(odo, digits: 1)) km") }
        if let hours = d.hours { parts.append("\(show(hours, digits: 1)) mv") }
        let fuel = (d.fuel ?? 0) + (d.fuelOther ?? 0)
        if fuel > 0 { parts.append("\(show(fuel)) l") }
        return parts.joined(separator: " · ")
    }
}
