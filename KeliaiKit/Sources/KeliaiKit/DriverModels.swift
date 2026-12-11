import Foundation

// „Kelionės lapas" (`/api/driver`, OpenAPI schemos `Driver*`). Viskas, ko serveris gali negrąžinti ar
// grąžinti `null`, — neprivaloma; išvardijimai — tekstu (nežinoma reikšmė nelaužo programėlės).

/// Kas prisijungęs kelionės lape.
public struct DriverMe: Codable, Sendable, Equatable {
    /// `driver` | `staff`.
    public let kind: String
    /// `sms` | `staff`.
    public let sessionSource: String
    public let actorId: String
    public let name: String
    public let phone: String?
    public let canConfirm: Bool
    public let pending: Int?

    public init(kind: String, sessionSource: String, actorId: String, name: String, phone: String? = nil,
                canConfirm: Bool = false, pending: Int? = nil) {
        self.kind = kind
        self.sessionSource = sessionSource
        self.actorId = actorId
        self.name = name
        self.phone = phone
        self.canConfirm = canConfirm
        self.pending = pending
    }

    public var isStaff: Bool { kind == "staff" }
    public var isSms: Bool { sessionSource == "sms" }
}

public struct DriverCodeSent: Codable, Sendable, Equatable {
    public let phone: String
    public let retryAfter: Double
    public let demoCode: String?
}

/// Objektas telefone: kodas ir trumpas pavadinimas (jo nesant — pilnas).
public struct DriverSiteRef: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let code: String
    public let name: String
    public let shortName: String?

    public init(id: String, code: String, name: String, shortName: String? = nil) {
        self.id = id
        self.code = code
        self.name = name
        self.shortName = shortName
    }

    /// `siteShort`.
    public var short: String {
        let s = (shortName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? name : s
    }

    /// `siteLabel`: „2641 · Kelias".
    public var label: String { "\(code) · \(short)" }
}

public struct DriverBusy: Codable, Sendable, Equatable {
    public let by: String?
    public let since: String
    public let place: String?
}

public struct DriverMachine: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let code: String?
    public let name: String
    public let plate: String?
    public let typeName: String?
    /// `KM` | `MOTO` | `BOTH`.
    public let meter: String?
    public let `operator`: String?
    public let routes: Bool?
    public let mine: Bool?
    public let openFaultCount: Int?
    public let latestFaultText: String?
    public let cannotWorkFault: Bool?
    public let repairUntil: String?
    public let startBlockedReason: String?
    public let myWork: Bool?
    public let busy: DriverBusy?

    public init(id: String, code: String? = nil, name: String, plate: String? = nil, typeName: String? = nil,
                meter: String? = nil, operator: String? = nil, routes: Bool? = nil, mine: Bool? = nil,
                openFaultCount: Int? = nil, latestFaultText: String? = nil, cannotWorkFault: Bool? = nil,
                repairUntil: String? = nil, startBlockedReason: String? = nil, myWork: Bool? = nil,
                busy: DriverBusy? = nil) {
        self.id = id
        self.code = code
        self.name = name
        self.plate = plate
        self.typeName = typeName
        self.meter = meter
        self.operator = `operator`
        self.routes = routes
        self.mine = mine
        self.openFaultCount = openFaultCount
        self.latestFaultText = latestFaultText
        self.cannotWorkFault = cannotWorkFault
        self.repairUntil = repairUntil
        self.startBlockedReason = startBlockedReason
        self.myWork = myWork
        self.busy = busy
    }

    /// `hasKm`: viskas, kas ne tik motovalandos.
    public var hasKm: Bool { meter != "MOTO" }
    /// `hasMoto`.
    public var hasMoto: Bool { meter == "MOTO" || meter == "BOTH" }

    /// Kodas ir pavadinimas; kai kodas — tas pats valstybinis numeris, jo nekartojame (`machineTitle`).
    public var title: String {
        func bare(_ s: String?) -> String {
            (s ?? "").filter { !$0.isWhitespace }.uppercased()
        }
        if let code, !code.isEmpty, bare(code) != bare(plate) { return "\(code) · \(name)" }
        return name
    }
}

/// `GET /api/driver/machines`.
public struct DriverMachineList: Codable, Sendable, Equatable {
    public let machines: [DriverMachine]
}

public struct DriverChange: Codable, Sendable, Equatable {
    public let by: String?
    public let at: String
}

public struct DriverReturned: Codable, Sendable, Equatable {
    public let by: String?
    public let at: String?
    public let note: String
}

/// Žiniaraščio eilutė (ir laukiančių sąraše — su mašina ir „mano").
public struct DriverTrip: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let isHaul: Bool?
    public let activityId: String?
    public let activityDetail: String?
    public let haulPlantKey: String?
    public let shiftStartedAt: String?
    public let haulCount: Int?
    public let date: String
    public let site: DriverSiteRef?
    public let text: String
    public let minutes: Int?
    public let distance: Double?
    public let labourMinutes: Int?
    public let startedAt: String?
    public let endedAt: String?
    public let open: Bool
    public let confirmed: Bool
    public let manager: String?
    public let driver: String?
    public let confirmedBy: String?
    public let confirmedAt: String?
    public let confirmedOnPaper: Bool?
    public let canConfirm: Bool?
    /// `KM` | `MOTO`.
    public let distanceUnit: String?
    public let stamp: String?
    public let documentChange: DriverChange?
    public let returned: DriverReturned?
    /// Tik laukiančių sąraše.
    public let machine: DriverMachine?
    public let mine: Bool?

    public init(id: String, isHaul: Bool? = nil, activityId: String? = nil, activityDetail: String? = nil,
                haulPlantKey: String? = nil, shiftStartedAt: String? = nil, haulCount: Int? = nil, date: String,
                site: DriverSiteRef? = nil, text: String = "", minutes: Int? = nil, distance: Double? = nil,
                labourMinutes: Int? = nil, startedAt: String? = nil, endedAt: String? = nil, open: Bool = false,
                confirmed: Bool = false, manager: String? = nil, driver: String? = nil, confirmedBy: String? = nil,
                confirmedAt: String? = nil, confirmedOnPaper: Bool? = nil, canConfirm: Bool? = nil,
                distanceUnit: String? = nil, stamp: String? = nil, documentChange: DriverChange? = nil,
                returned: DriverReturned? = nil, machine: DriverMachine? = nil, mine: Bool? = nil) {
        self.id = id
        self.isHaul = isHaul
        self.activityId = activityId
        self.activityDetail = activityDetail
        self.haulPlantKey = haulPlantKey
        self.shiftStartedAt = shiftStartedAt
        self.haulCount = haulCount
        self.date = date
        self.site = site
        self.text = text
        self.minutes = minutes
        self.distance = distance
        self.labourMinutes = labourMinutes
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.open = open
        self.confirmed = confirmed
        self.manager = manager
        self.driver = driver
        self.confirmedBy = confirmedBy
        self.confirmedAt = confirmedAt
        self.confirmedOnPaper = confirmedOnPaper
        self.canConfirm = canConfirm
        self.distanceUnit = distanceUnit
        self.stamp = stamp
        self.documentChange = documentChange
        self.returned = returned
        self.machine = machine
        self.mine = mine
    }

    /// Reisų eilutė (turi gamyklą).
    public var hasPlant: Bool { !(haulPlantKey ?? "").isEmpty }
    /// `placeOf`: objektas arba tekstas.
    public var place: String { site?.label ?? text }
}

public struct DriverEvent: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let op: String?
    public let at: String
    /// `START` | `ARRIVE` | `FUEL` | `FINISH`.
    public let kind: String
    public let checkedByMe: Bool?
    public let text: String?
    public let by: String?
    public let located: Bool?
    public let accuracy: Double?
    public let odo: Double?
    public let hours: Double?
    public let fuel: Double?
    public let fuelOther: Double?
    public let minutes: Int?
}

/// Dienos rodmenys, kuras ir tepalai.
public struct DriverDayValues: Codable, Sendable, Equatable {
    public let fuel: Double?
    public let fuelOther: Double?
    public let odo: Double?
    public let hours: Double?
    public let oilEngine: Double?
    public let oilHydraulic: Double?
    public let oilTransmission: Double?
    public let grease: Double?
    public let adblue: Double?
    public let note: String?
    public let fuelOdo: Double?
    public let fuelHours: Double?

    /// Reikšmė pagal lauko pavadinimą (`fuel`, `fuelOther`, tepalai).
    public func value(_ key: String) -> Double? {
        switch key {
        case "fuel": fuel
        case "fuelOther": fuelOther
        case "oilEngine": oilEngine
        case "oilHydraulic": oilHydraulic
        case "oilTransmission": oilTransmission
        case "grease": grease
        case "adblue": adblue
        default: nil
        }
    }
}

public struct DriverOtherMachine: Codable, Sendable, Equatable {
    public let machine: String
    public let places: [String]
    public let minutes: Int
}

public struct DriverTimesheetEntry: Codable, Sendable, Equatable {
    public let site: String
    public let minutes: Int
    public let status: String
    public let fromWaybill: Bool
}

/// Žmogaus darbo diena (v72, v76).
public struct DriverWorkday: Codable, Sendable, Equatable {
    public let employee: String?
    public let minutes: Int?
    public let startTime: String?
    public let endTime: String?
    public let breakMinutes: Int?
    public let rowsMinutes: Int
    public let otherMachines: [DriverOtherMachine]
    public let timesheet: [DriverTimesheetEntry]

    public init(employee: String? = nil, minutes: Int? = nil, startTime: String? = nil, endTime: String? = nil,
                breakMinutes: Int? = nil, rowsMinutes: Int = 0, otherMachines: [DriverOtherMachine] = [],
                timesheet: [DriverTimesheetEntry] = []) {
        self.employee = employee
        self.minutes = minutes
        self.startTime = startTime
        self.endTime = endTime
        self.breakMinutes = breakMinutes
        self.rowsMinutes = rowsMinutes
        self.otherMachines = otherMachines
        self.timesheet = timesheet
    }
}

/// Geotaškas (v74).
public struct DriverLocation: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let kind: String
    public let name: String
    public let address: String?
    public let lat: Double?
    public let lng: Double?
    public let radius: Double?
    /// Tik „arti jūsų" atsakyme.
    public let meters: Double?
    public let here: Bool?

    public init(id: String, kind: String, name: String, address: String? = nil, lat: Double? = nil,
                lng: Double? = nil, radius: Double? = nil, meters: Double? = nil, here: Bool? = nil) {
        self.id = id
        self.kind = kind
        self.name = name
        self.address = address
        self.lat = lat
        self.lng = lng
        self.radius = radius
        self.meters = meters
        self.here = here
    }
}

public struct DriverActivity: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let requiresText: Bool
    public let requiresDriving: Bool?
}

public struct DriverLastHaul: Codable, Sendable, Equatable {
    public let plant: String
    public let siteId: String
}

public struct DriverReturnedRow: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let date: String
    public let place: String
    public let note: String
    public let by: String?
}

public struct DriverPreviousTrip: Codable, Sendable, Equatable {
    public let site: DriverSiteRef?
    public let activityId: String?
    public let activityDetail: String?
    public let text: String
    public let minutes: Int?
    public let labourMinutes: Int?
}

public struct DriverPrevious: Codable, Sendable, Equatable {
    public let date: String
    public let trips: [DriverPreviousTrip]
}

/// Vienos mašinos diena: rodmenys, kuras, eilutės, įvykiai ir pasiūlymai.
public struct DriverDay: Codable, Sendable, Equatable {
    public let date: String
    public let today: String
    public let machine: DriverMachine
    public let waybillId: String?
    public let version: Int?
    public let status: String?
    public let editable: Bool
    public let reason: String?
    public let driver: String?
    public let day: DriverDayValues?
    public let lastOdo: Double?
    public let lastHours: Double?
    public let distance: Double?
    public let motoHours: Double?
    public let factMinutes: Int?
    public let trips: [DriverTrip]
    public let open: DriverTrip?
    public let events: [DriverEvent]
    public let suggested: [DriverSiteRef]
    public let startPlace: String?
    public let workday: DriverWorkday?
    public let lastSite: DriverSiteRef?
    public let sites: [DriverSiteRef]
    public let recent: [String]
    public let locations: [DriverLocation]?
    public let activities: [DriverActivity]?
    public let lastHaul: DriverLastHaul?
    public let haulPlants: [String]?
    public let returned: [DriverReturnedRow]?
    public let previous: DriverPrevious?
}

public struct DriverNearPlace: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let code: String
    public let name: String
    public let shortName: String?
    public let meters: Double

    public var site: DriverSiteRef { DriverSiteRef(id: id, code: code, name: name, shortName: shortName) }
}

public struct DriverNear: Codable, Sendable, Equatable {
    public let places: [DriverNearPlace]
    public let base: Bool?
    public let locations: [DriverLocation]?
}

// MARK: - Mėnuo

public struct DriverSheetTotals: Codable, Sendable, Equatable {
    public let distance: Double?
    public let motoHours: Double?
    public let fuelIn: Double
    public let fuelEndByNorm: Double?
    public let minutes: Int
    public let labourMinutes: Int
}

public struct DriverSheetDay: Codable, Sendable, Equatable, Identifiable {
    public let date: String
    public let places: [String]
    public let minutes: Int
    public let factMinutes: Int?
    public let labourMinutes: Int?
    public let distance: Double?
    public let motoHours: Double?
    public let odo: Double?
    public let hours: Double?
    public let fuel: Double?
    public let trips: Int
    public let entries: [DriverTrip]?
    public let haulCount: Int?
    public let confirmed: Int
    public let open: Bool

    public var id: String { date }
}

public struct DriverIssue: Codable, Sendable, Equatable {
    public let level: String
    public let date: String?
    public let text: String
}

public struct DriverSheet: Codable, Sendable, Equatable {
    public let month: String
    public let today: String
    public let machine: DriverMachine
    public let waybillId: String?
    public let no: String?
    public let status: String?
    public let driver: String?
    public let printable: Bool?
    public let odoStart: Double?
    public let hoursStart: Double?
    public let fuelStart: Double?
    public let totals: DriverSheetTotals
    public let days: [DriverSheetDay]
    public let issues: [DriverIssue]
}

// MARK: - Tvirtinimas

public struct DriverPending: Codable, Sendable, Equatable {
    public let today: String
    public let own: Bool
    public let mine: Int
    public let total: Int
    public let confirmable: Int?
    public let trips: [DriverTrip]
    public let returned: [DriverTrip]
    public let changedDocuments: [DriverTrip]?

    /// Kiek laukia šio žmogaus (`waiting` — antraštės ženkliukui).
    public var waiting: Int { confirmable ?? (own ? mine : total) }
}

// MARK: - Reisai

public struct DriverHaulMetrics: Codable, Sendable, Equatable {
    public let deliveries: Double
    public let seconds: [String: Double]
}

public struct DriverHaulInterval: Codable, Sendable, Equatable {
    public let phase: String
    public let from: String
    public let to: String
    public let seconds: Double?
}

public struct DriverHaulDocumentRef: Codable, Sendable, Equatable {
    public let id: String
    public let docNo: String
    public let tonnes: Double?
}

public struct DriverHaulMark: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let revision: Int?
    public let action: String
    public let at: String
    public let targetMarkId: String?
    public let reason: String?
    public let document: DriverHaulDocumentRef?

    public init(id: String, revision: Int? = nil, action: String, at: String, targetMarkId: String? = nil,
                reason: String? = nil, document: DriverHaulDocumentRef? = nil) {
        self.id = id
        self.revision = revision
        self.action = action
        self.at = at
        self.targetMarkId = targetMarkId
        self.reason = reason
        self.document = document
    }
}

/// Reisų eilutės būsena (`DriverHaul`).
public struct DriverHaul: Codable, Sendable, Equatable {
    public let phase: String
    public let phaseAt: String
    public let lastMarkId: String?
    public let metrics: DriverHaulMetrics
    public let intervals: [DriverHaulInterval]
    public let tripId: String
    public let tripStamp: String
    public let returnNote: String?
    public let revision: Int
    public let shiftMetrics: DriverHaulMetrics?
    public let shiftStartedAt: String?
    public let plant: String
    public let site: DriverSiteRef?
    public let marks: [DriverHaulMark]

    public var totals: DriverHaulMetrics { shiftMetrics ?? metrics }
}

public struct DriverHaulDocument: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let docNo: String
    public let tonnes: Double?
    public let dispatchLocal: String
    public let loadAddress: String?
    public let unloadAddress: String?
    public let vehicle: String?
    /// `exact` | `similar`.
    public let match: String
    public let reviewReason: String?
    public let tripIds: [String]?

    public init(id: String, docNo: String, tonnes: Double? = nil, dispatchLocal: String, loadAddress: String? = nil,
                unloadAddress: String? = nil, vehicle: String? = nil, match: String = "exact",
                reviewReason: String? = nil, tripIds: [String]? = nil) {
        self.id = id
        self.docNo = docNo
        self.tonnes = tonnes
        self.dispatchLocal = dispatchLocal
        self.loadAddress = loadAddress
        self.unloadAddress = unloadAddress
        self.vehicle = vehicle
        self.match = match
        self.reviewReason = reviewReason
        self.tripIds = tripIds
    }

    public func fits(trip id: String) -> Bool { tripIds?.contains(id) ?? true }
}

public struct DriverHaulLoad: Codable, Sendable, Equatable, Identifiable {
    public let markId: String
    public let tripId: String
    public let revision: Int
    public let at: String
    public let plant: String
    public let site: String

    public var id: String { markId }
}

public struct DriverHaulDocuments: Codable, Sendable, Equatable {
    public let documents: [DriverHaulDocument]
    public let loads: [DriverHaulLoad]

    public init(documents: [DriverHaulDocument] = [], loads: [DriverHaulLoad] = []) {
        self.documents = documents
        self.loads = loads
    }
}

// MARK: - Pranešimai

public struct DriverFeedbackItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let no: Int
    public let kind: String
    public let text: String
    public let status: String
    public let answer: String?
    public let createdAt: String
}

public struct DriverFeedbackList: Codable, Sendable, Equatable {
    public let items: [DriverFeedbackItem]
}

public struct DriverFeedbackCreated: Codable, Sendable, Equatable {
    public let id: String
    public let no: Int
}

// MARK: - Spausdinimas (MS-2)

public struct DriverNamed: Codable, Sendable, Equatable {
    public let name: String
}

public struct DriverWaybillCompany: Codable, Sendable, Equatable {
    public let name: String
    public let legalCode: String?
    public let address: String?
}

public struct DriverWaybillMachine: Codable, Sendable, Equatable {
    public let name: String
    public let code: String?
    public let plate: String?
}

public struct DriverWaybillDay: Codable, Sendable, Equatable {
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
    public let driver: DriverNamed?
    public let note: String?

    public func fluid(_ key: String) -> Double? {
        switch key {
        case "oilEngine": oilEngine
        case "oilHydraulic": oilHydraulic
        case "oilTransmission": oilTransmission
        case "grease": grease
        case "adblue": adblue
        default: nil
        }
    }
}

public struct DriverWaybillTrip: Codable, Sendable, Equatable {
    public let id: String
    public let date: String
    public let site: DriverSiteRef?
    public let text: String
    public let minutes: Int?
    public let distance: Double?
    public let labourMinutes: Int?
    public let manager: DriverNamed?
    public let confirmed: Bool
    public let startedAt: String?
    public let endedAt: String?
    public let confirmedBy: String?
    public let confirmedAt: String?
    public let confirmedOnPaper: Bool?
    public let distanceUnit: String?
    public let shiftPlate: String?
    public let haulPlantKey: String?
    public let haulCount: Int?
    public let returnedAt: String?
    public let documentChange: DriverChange?
}

public struct DriverWaybillFact: Codable, Sendable, Equatable {
    public let date: String
    public let siteId: String
    public let siteCode: String
    public let siteName: String
    public let minutes: Int
    public let by: String?
}

public struct DriverWaybillTotals: Codable, Sendable, Equatable {
    public let odoEnd: Double?
    public let distance: Double?
    public let hoursEnd: Double?
    public let motoHours: Double?
    public let fuelOwn: Double?
    public let fuelOther: Double?
    public let fuelIn: Double?
    public let normFuel: Double?
    public let fuelUsed: Double?
    public let diff: Double?
    public let fluids: [String: Double]?
}

/// Lapas MS-2 formai (`GET /api/driver/waybills/{id}/print`) — tik tai, ko reikia spaudiniui.
public struct DriverWaybill: Codable, Sendable, Equatable {
    public let id: String
    public let month: String
    public let dates: [String]
    public let machine: DriverWaybillMachine
    public let company: DriverWaybillCompany?
    public let no: String?
    public let driver: DriverNamed?
    public let driverText: String?
    public let odoStart: Double?
    public let hoursStart: Double?
    public let fuelStart: Double?
    public let fuelEnd: Double?
    public let normKm: Double?
    public let normHours: Double?
    public let normNote: String?
    public let note: String?
    public let days: [DriverWaybillDay]
    public let trips: [DriverWaybillTrip]
    public let facts: [DriverWaybillFact]?
    public let totals: DriverWaybillTotals
}
