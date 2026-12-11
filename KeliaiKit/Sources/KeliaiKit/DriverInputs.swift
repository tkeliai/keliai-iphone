import Foundation

// Užklausų kūnai `/api/driver` — tiksliai pagal Zod `.strict()` schemas (`packages/shared/src/driver.ts`,
// `driver-haul.ts`). Kur veb siunčia aiškų `null` (reikšmė išvaloma), čia irgi rašomas `null`.

public struct DriverCodeInput: Encodable, Sendable {
    public let phone: String
    public init(phone: String) { self.phone = phone }
}

/// `subscription` (Web Push) nesiunčiamas — programėlėje jo nėra.
public struct DriverVerifyInput: Encodable, Sendable {
    public let phone: String
    public let code: String
    public init(phone: String, code: String) {
        self.phone = phone
        self.code = code
    }
}

public struct DriverHaulRouteChange: Encodable, Sendable, Equatable {
    public let plant: String
    public let atPlant: Bool
    public init(plant: String, atPlant: Bool) {
        self.plant = plant
        self.atPlant = atPlant
    }
}

/// Įvykis: `START` / `ARRIVE` / `FUEL` / `FINISH`. Tušti laukai nesiunčiami (schemoje — `nullish`).
public struct DriverEventInput: Encodable, Sendable, Equatable {
    public var machineId: String
    public var kind: String
    public var at: String?
    public var lat: Double?
    public var lng: Double?
    public var accuracy: Double?
    public var tripId: String?
    public var haulRevision: Int?
    public var haulRoute: DriverHaulRouteChange?
    public var siteId: String?
    public var activityId: String?
    public var activityDetail: String?
    public var text: String?
    public var odo: Double?
    public var hours: Double?
    public var fuel: Double?
    public var fuelOther: Double?
    public var breakMinutes: Int?
    public var techOk: Bool?
    public var note: String?
    public var clientOperationId: String

    public init(machineId: String = "", kind: String, at: String? = nil, tripId: String? = nil,
                haulRevision: Int? = nil, haulRoute: DriverHaulRouteChange? = nil, siteId: String? = nil,
                activityId: String? = nil, activityDetail: String? = nil, text: String? = nil, odo: Double? = nil,
                hours: Double? = nil, fuel: Double? = nil, fuelOther: Double? = nil, breakMinutes: Int? = nil,
                techOk: Bool? = nil, note: String? = nil, clientOperationId: String = "") {
        self.machineId = machineId
        self.kind = kind
        self.at = at
        self.tripId = tripId
        self.haulRevision = haulRevision
        self.haulRoute = haulRoute
        self.siteId = siteId
        self.activityId = activityId
        self.activityDetail = activityDetail
        self.text = text
        self.odo = odo
        self.hours = hours
        self.fuel = fuel
        self.fuelOther = fuelOther
        self.breakMinutes = breakMinutes
        self.techOk = techOk
        self.note = note
        self.clientOperationId = clientOperationId
    }

    /// Turinio parašas be operacijos rakto ir vietos — pagal jį sprendžiama, ar tai tas pats veiksmas.
    public var signature: String {
        let parts: [String?] = [
            kind, at, tripId, haulRevision.map(String.init), haulRoute.map { "\($0.plant)|\($0.atPlant)" }, siteId,
            activityId, activityDetail, text, odo.map { String($0) }, hours.map { String($0) },
            fuel.map { String($0) }, fuelOther.map { String($0) }, breakMinutes.map(String.init),
            techOk.map { String($0) }, note,
        ]
        return parts.map { $0 ?? "∅" }.joined(separator: "¦")
    }
}

/// Dienos laukai formoje; visi skaičiai siunčiami (tuščias — `null`, t. y. išvaloma).
public struct DriverDayFields: Encodable, Sendable, Equatable {
    public var date: String
    public var fuel: Double?
    public var fuelOther: Double?
    public var odo: Double?
    public var hours: Double?
    public var oilEngine: Double?
    public var oilHydraulic: Double?
    public var oilTransmission: Double?
    public var grease: Double?
    public var adblue: Double?
    public var note: String?
    public var fuelOdo: Double?
    public var fuelHours: Double?

    public init(date: String) { self.date = date }

    /// Tepalų ir kuro laukas pagal pavadinimą.
    public mutating func set(_ key: String, _ value: Double?) {
        switch key {
        case "fuel": fuel = value
        case "fuelOther": fuelOther = value
        case "oilEngine": oilEngine = value
        case "oilHydraulic": oilHydraulic = value
        case "oilTransmission": oilTransmission = value
        case "grease": grease = value
        case "adblue": adblue = value
        default: break
        }
    }

    enum CodingKeys: String, CodingKey {
        case date, fuel, fuelOther, odo, hours, oilEngine, oilHydraulic, oilTransmission, grease, adblue, note
        case fuelOdo, fuelHours
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(date, forKey: .date)
        try c.encode(fuel, forKey: .fuel)
        try c.encode(fuelOther, forKey: .fuelOther)
        try c.encode(odo, forKey: .odo)
        try c.encode(hours, forKey: .hours)
        try c.encode(oilEngine, forKey: .oilEngine)
        try c.encode(oilHydraulic, forKey: .oilHydraulic)
        try c.encode(oilTransmission, forKey: .oilTransmission)
        try c.encode(grease, forKey: .grease)
        try c.encode(adblue, forKey: .adblue)
        try c.encode(note, forKey: .note)
        try c.encode(fuelOdo, forKey: .fuelOdo)
        try c.encode(fuelHours, forKey: .fuelHours)
    }
}

/// Žiniaraščio eilutė formoje; `id` — esama eilutė (`null` — nauja).
public struct DriverTripInput: Encodable, Sendable, Equatable {
    public var id: String?
    public var siteId: String?
    public var activityId: String?
    /// Tik darbo rūšiai su aprašymu (kitaip nesiunčiama).
    public var activityDetail: String?
    public var text: String
    public var minutes: Int?
    public var distance: Double?
    public var labourMinutes: Int?

    public init(id: String? = nil, siteId: String? = nil, activityId: String? = nil, activityDetail: String? = nil,
                text: String = "", minutes: Int? = nil, distance: Double? = nil, labourMinutes: Int? = nil) {
        self.id = id
        self.siteId = siteId
        self.activityId = activityId
        self.activityDetail = activityDetail
        self.text = text
        self.minutes = minutes
        self.distance = distance
        self.labourMinutes = labourMinutes
    }

    enum CodingKeys: String, CodingKey {
        case id, siteId, activityId, activityDetail, text, minutes, distance, labourMinutes
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(siteId, forKey: .siteId)
        try c.encode(activityId, forKey: .activityId)
        try c.encodeIfPresent(activityDetail, forKey: .activityDetail)
        try c.encode(text, forKey: .text)
        try c.encode(minutes, forKey: .minutes)
        try c.encode(distance, forKey: .distance)
        try c.encode(labourMinutes, forKey: .labourMinutes)
    }
}

/// Žmogaus darbo diena (v72, v76): `minutes` ir `expected` — visada (ir `null`).
public struct DriverWorkdayInput: Encodable, Sendable, Equatable {
    public var minutes: Int?
    public var expected: Int?
    public var startTime: String?
    public var endTime: String?
    public var breakMinutes: Int?

    public init(minutes: Int?, expected: Int?, startTime: String?, endTime: String?, breakMinutes: Int?) {
        self.minutes = minutes
        self.expected = expected
        self.startTime = startTime
        self.endTime = endTime
        self.breakMinutes = breakMinutes
    }

    enum CodingKeys: String, CodingKey {
        case minutes, expected, startTime, endTime, breakMinutes
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(minutes, forKey: .minutes)
        try c.encode(expected, forKey: .expected)
        try c.encode(startTime, forKey: .startTime)
        try c.encode(endTime, forKey: .endTime)
        try c.encode(breakMinutes, forKey: .breakMinutes)
    }
}

/// `PUT /api/driver/day/{date}`: `version` — visada (`null` — lapo dar nebuvo).
public struct DriverDayInput: Encodable, Sendable, Equatable {
    public var machineId: String
    public var version: Int?
    public var day: DriverDayFields
    public var trips: [DriverTripInput]
    public var deletedTripIds: [String]
    public var workday: DriverWorkdayInput?

    public init(machineId: String, version: Int?, day: DriverDayFields, trips: [DriverTripInput],
                deletedTripIds: [String] = [], workday: DriverWorkdayInput? = nil) {
        self.machineId = machineId
        self.version = version
        self.day = day
        self.trips = trips
        self.deletedTripIds = deletedTripIds
        self.workday = workday
    }

    enum CodingKeys: String, CodingKey {
        case machineId, version, day, trips, deletedTripIds, workday
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(machineId, forKey: .machineId)
        try c.encode(version, forKey: .version)
        try c.encode(day, forKey: .day)
        try c.encode(trips, forKey: .trips)
        try c.encode(deletedTripIds, forKey: .deletedTripIds)
        try c.encodeIfPresent(workday, forKey: .workday)
    }
}

public struct DriverNearInput: Encodable, Sendable {
    public let machineId: String
    public let lat: Double
    public let lng: Double
    public init(machineId: String, lat: Double, lng: Double) {
        self.machineId = machineId
        self.lat = lat
        self.lng = lng
    }
}

public struct DriverConfirmInput: Encodable, Sendable {
    public let confirmed: Bool
    public let version: Int?
    public init(confirmed: Bool, version: Int?) {
        self.confirmed = confirmed
        self.version = version
    }
}

public struct DriverStampRef: Encodable, Sendable {
    public let id: String
    public let stamp: String
    public init(id: String, stamp: String) {
        self.id = id
        self.stamp = stamp
    }
}

public struct DriverConfirmManyInput: Encodable, Sendable {
    public let trips: [DriverStampRef]
    public init(trips: [DriverStampRef]) { self.trips = trips }
}

public struct DriverReturnInput: Encodable, Sendable {
    public let stamp: String
    public let note: String
    public init(stamp: String, note: String) {
        self.stamp = stamp
        self.note = note
    }
}

/// `POST /api/driver/machines/{id}/notes`.
public struct DriverMachineNoteInput: Encodable, Sendable {
    /// `FAULT` | `NOTE`.
    public let kind: String
    public let text: String
    public let canWork: Bool
    public let clientOperationId: String
    public init(kind: String, text: String, canWork: Bool, clientOperationId: String) {
        self.kind = kind
        self.text = text
        self.canWork = canWork
        self.clientOperationId = clientOperationId
    }
}

/// `POST /api/driver/hauls/start`; `techOk` — tik `true` (kitaip nesiunčiamas).
public struct DriverHaulStartInput: Encodable, Sendable {
    public let machineId: String
    public let siteId: String
    public let plant: String
    public let at: String
    public let atPlant: Bool
    public let techOk: Bool?
    public let clientOperationId: String
    public let odo: Double?
    public let hours: Double?

    public init(machineId: String, siteId: String, plant: String, at: String, atPlant: Bool, techOk: Bool,
                clientOperationId: String, odo: Double?, hours: Double?) {
        self.machineId = machineId
        self.siteId = siteId
        self.plant = plant
        self.at = at
        self.atPlant = atPlant
        self.techOk = techOk ? true : nil
        self.clientOperationId = clientOperationId
        self.odo = odo
        self.hours = hours
    }
}

/// `POST /api/driver/trips/{id}/haul/marks`.
public struct DriverHaulMarkInput: Encodable, Sendable {
    public let action: String
    public let expectedRevision: Int
    public let tripStamp: String?
    public let at: String
    public let clientOperationId: String
    public let targetMarkId: String?
    public let reason: String?
    public let documentId: String?

    public init(action: String, expectedRevision: Int, tripStamp: String? = nil, at: String,
                clientOperationId: String, targetMarkId: String? = nil, reason: String? = nil,
                documentId: String? = nil) {
        self.action = action
        self.expectedRevision = expectedRevision
        self.tripStamp = tripStamp
        self.at = at
        self.clientOperationId = clientOperationId
        self.targetMarkId = targetMarkId
        self.reason = reason
        self.documentId = documentId
    }
}

/// `PUT /api/driver/trips/{id}/haul/documents/{markId}`.
public struct DriverHaulLinkInput: Encodable, Sendable {
    public let expectedRevision: Int
    public let documentId: String
    public init(expectedRevision: Int, documentId: String) {
        self.expectedRevision = expectedRevision
        self.documentId = documentId
    }
}

/// `PUT /api/driver/trips/{id}/haul/route`.
public struct DriverHaulRouteInput: Encodable, Sendable {
    public let tripStamp: String
    public let siteId: String
    public let plant: String
    public let reason: String
    public init(tripStamp: String, siteId: String, plant: String, reason: String) {
        self.tripStamp = tripStamp
        self.siteId = siteId
        self.plant = plant
        self.reason = reason
    }
}

/// `POST /api/driver/feedback` (`context` — iki 20 trumpų eilučių).
public struct DriverFeedbackInput: Encodable, Sendable {
    public let kind: String
    public let text: String
    public let url: String
    public let context: [String: String]
    public init(kind: String, text: String, url: String, context: [String: String]) {
        self.kind = kind
        self.text = text
        self.url = url
        self.context = context
    }
}
