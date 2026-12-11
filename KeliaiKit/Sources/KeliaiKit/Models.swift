import Foundation

// Modeliai pagal `keliai-app/docs/openapi.json` (components.schemas). Atsakymuose nežinomi laukai
// ignoruojami; laukai, kurių schema nežada (`required` nėra), — neprivalomi. Pervardinti negalima:
// serveris laukus tik prideda (keliai-app CLAUDE.md → „API suderinamumas su iPhone programėle").

/// Atvira reikšmių aibė: nežinoma serverio reikšmė neišmeta dekodavimo klaidos.
public protocol OpenEnum: RawRepresentable, Codable, Hashable, Sendable where RawValue == String {
    init(rawValue: String)
}

public extension OpenEnum {
    init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }
}

public struct Role: OpenEnum {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let admin = Role(rawValue: "ADMIN")
    public static let executive = Role(rawValue: "EXECUTIVE")
    public static let manager = Role(rawValue: "MANAGER")
    public static let foreman = Role(rawValue: "FOREMAN")
    public static let dispatcher = Role(rawValue: "DISPATCHER")
    public static let storekeeper = Role(rawValue: "STOREKEEPER")
    public static let accountant = Role(rawValue: "ACCOUNTANT")
    public static let payrollViewer = Role(rawValue: "PAYROLL_VIEWER")
    public static let hr = Role(rawValue: "HR")

    public var label: String {
        switch rawValue {
        case "ADMIN": "Administratorius"
        case "EXECUTIVE": "Vadovybė"
        case "MANAGER": "Projektų vadovas"
        case "FOREMAN": "Darbų vadovas"
        case "DISPATCHER": "Dispečeris"
        case "STOREKEEPER": "Sandėlininkas–apskaitininkas"
        case "ACCOUNTANT": "Apskaitininkas"
        case "PAYROLL_VIEWER": "Mato atlyginimus"
        case "HR": "Personalas"
        default: rawValue
        }
    }
}

public struct Position: OpenEnum {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let pv = Position(rawValue: "PV")
    public static let dv = Position(rawValue: "DV")
    public static let td = Position(rawValue: "TD")

    public var label: String {
        switch rawValue {
        case "DIR": "Direktorius"
        case "DPVV": "Dir. pavaduotojas veiklos valdymui"
        case "TD": "Techninis direktorius"
        case "PV": "Projektų vadovas"
        case "DV": "Darbų vadovas"
        case "PK": "Projektavimo koordinatorius"
        case "FIN": "Finansai / apskaita"
        case "SK": "Sąmatininkas"
        case "DISPATCHER": "Dispečeris"
        default: rawValue
        }
    }
}

// MARK: - Prisijungimas

public struct Mode: Codable, Sendable, Equatable {
    public struct Notice: Codable, Sendable, Equatable {
        public let kind: String
        public let text: String?
    }

    public struct Preview: Codable, Sendable, Equatable {
        public let branch: String
        public let commit: String
    }

    public struct Rules: Codable, Sendable, Equatable {
        public let oneSitePerDay: Bool
    }

    public struct Clients: Codable, Sendable, Equatable {
        public struct IOS: Codable, Sendable, Equatable {
            public let minVersion: String?
            public let latestVersion: String?
            public let updateUrl: String?
        }

        public let ios: IOS?
    }

    public let demo: Bool
    public let prototype: Bool?
    public let notice: Notice?
    public let preview: Preview?
    public let features: [String]
    public let rules: Rules?
    public let clients: Clients?

    public func has(_ feature: String) -> Bool { features.contains(feature) }
    public var oneSitePerDay: Bool { rules?.oneSitePerDay ?? false }
}

public struct Me: Codable, Sendable, Equatable {
    public struct ViewAs: Codable, Sendable, Equatable {
        public let id: String
        public let name: String
    }

    public let id: String
    public let email: String
    public let name: String
    public let roles: [Role]
    public let crewId: String?
    public let position: Position?
    public let viewAs: ViewAs?
    public let canViewAs: Bool?

    public init(id: String, email: String, name: String, roles: [Role], crewId: String? = nil,
                position: Position? = nil, viewAs: ViewAs? = nil, canViewAs: Bool? = nil) {
        self.id = id
        self.email = email
        self.name = name
        self.roles = roles
        self.crewId = crewId
        self.position = position
        self.viewAs = viewAs
        self.canViewAs = canViewAs
    }

    /// ADMIN / EXECUTIVE / MANAGER (`hasManagerRole`).
    public var isManager: Bool {
        roles.contains { [.admin, .executive, .manager].contains($0) }
    }

    /// „Techninis direktorius · Projektų vadovas" (`whoLabel`).
    public var whoLabel: String {
        let roles = roles.map(\.label).joined(separator: ", ")
        guard let position else { return roles }
        return "\(position.label) · \(roles)"
    }
}

public struct NativeSession: Codable, Sendable {
    public let token: String
    public let expiresAt: String
    public let me: Me
}

public struct NativeTokenInput: Encodable, Sendable {
    public let code: String
    public let verifier: String
    public let device: String?

    public init(code: String, verifier: String, device: String?) {
        self.code = code
        self.verifier = verifier
        self.device = device.map { String($0.prefix(100)) }
    }
}

public struct NativeDemoInput: Encodable, Sendable {
    public let persona: String
    public let device: String?

    public init(persona: String, device: String?) {
        self.persona = persona
        self.device = device.map { String($0.prefix(100)) }
    }
}

// MARK: - Objektai

public struct Site: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let code: String
    public let name: String
    public let shortName: String?
    public let status: String
    public let entries: Int
    public let mine: Bool
    public let hasEstimate: Bool

    public init(id: String, code: String, name: String, shortName: String? = nil, status: String = "ACTIVE",
                entries: Int = 0, mine: Bool = false, hasEstimate: Bool = false) {
        self.id = id
        self.code = code
        self.name = name
        self.shortName = shortName
        self.status = status
        self.entries = entries
        self.mine = mine
        self.hasEstimate = hasEstimate
    }

    /// Pavadinimas telefonui (`siteShort`).
    public var short: String {
        let s = shortName?.trimmingCharacters(in: .whitespaces) ?? ""
        return s.isEmpty ? name : s
    }
}

/// `GET /api/workspace` — telefonui reikia tik objektų sąrašo.
public struct Workspace: Codable, Sendable {
    public let sites: [Site]
}

// MARK: - Laukas (žmonės ir darbai)

public struct RecordWho: Codable, Sendable, Equatable {
    public let createdBy: String?
    public let createdAt: String?
    public let updatedBy: String?
    public let updatedAt: String?
}

public struct SiteMove: Codable, Sendable, Equatable {
    public let id: String
    public let date: String
    public let direction: String
    public let siteCode: String
    public let siteName: String

    /// „iš 2605 nuo 12-01" / „→ 2605 nuo 12-01" (`moveNote`).
    public var note: String {
        "\(direction == "IN" ? "iš" : "→") \(siteCode) nuo \(String(date.dropFirst(5).prefix(5)))"
    }
}

public struct Elsewhere: Codable, Sendable, Equatable {
    public let siteCode: String
    public let minutes: Int
}

public struct FieldPerson: Codable, Sendable, Identifiable, Equatable {
    public let employeeId: String
    public let name: String
    public let crew: String?
    public let company: String?
    public let entryId: String?
    public var minutes: Int
    public var startTime: String?
    public var endTime: String?
    public let status: String?
    public let version: Int?
    public let who: RecordWho?
    public let previousMinutes: Int
    public let previousStartTime: String?
    public let previousEndTime: String?
    public let elsewhereMinutes: Int
    public let elsewhere: [Elsewhere]
    public let isSelf: Bool
    public let moved: SiteMove?

    public var id: String { employeeId }

    enum CodingKeys: String, CodingKey {
        case employeeId, name, crew, company, entryId, minutes, startTime, endTime, status, version, who,
             previousMinutes, previousStartTime, previousEndTime, elsewhereMinutes, elsewhere, moved
        case isSelf = "self"
    }

    public init(employeeId: String, name: String, minutes: Int = 0, startTime: String? = nil, endTime: String? = nil,
                status: String? = nil, company: String? = nil, previousMinutes: Int = 0,
                previousStartTime: String? = nil, previousEndTime: String? = nil, elsewhere: [Elsewhere] = [],
                isSelf: Bool = false) {
        self.employeeId = employeeId
        self.name = name
        crew = nil
        self.company = company
        entryId = nil
        self.minutes = minutes
        self.startTime = startTime
        self.endTime = endTime
        self.status = status
        version = nil
        who = nil
        self.previousMinutes = previousMinutes
        self.previousStartTime = previousStartTime
        self.previousEndTime = previousEndTime
        elsewhereMinutes = elsewhere.reduce(0) { $0 + $1.minutes }
        self.elsewhere = elsewhere
        self.isSelf = isSelf
        moved = nil
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        employeeId = try c.decode(String.self, forKey: .employeeId)
        name = try c.decode(String.self, forKey: .name)
        crew = try c.decodeIfPresent(String.self, forKey: .crew)
        company = try c.decodeIfPresent(String.self, forKey: .company)
        entryId = try c.decodeIfPresent(String.self, forKey: .entryId)
        minutes = try c.decodeIfPresent(Int.self, forKey: .minutes) ?? 0
        startTime = try c.decodeIfPresent(String.self, forKey: .startTime)
        endTime = try c.decodeIfPresent(String.self, forKey: .endTime)
        status = try c.decodeIfPresent(String.self, forKey: .status)
        version = try c.decodeIfPresent(Int.self, forKey: .version)
        who = try c.decodeIfPresent(RecordWho.self, forKey: .who)
        previousMinutes = try c.decodeIfPresent(Int.self, forKey: .previousMinutes) ?? 0
        previousStartTime = try c.decodeIfPresent(String.self, forKey: .previousStartTime)
        previousEndTime = try c.decodeIfPresent(String.self, forKey: .previousEndTime)
        elsewhereMinutes = try c.decodeIfPresent(Int.self, forKey: .elsewhereMinutes) ?? 0
        elsewhere = try c.decodeIfPresent([Elsewhere].self, forKey: .elsewhere) ?? []
        isSelf = try c.decodeIfPresent(Bool.self, forKey: .isSelf) ?? false
        moved = try c.decodeIfPresent(SiteMove.self, forKey: .moved)
    }

    /// Pateikta / patvirtinta tvirtinti — keisti nebegalima.
    public var isLocked: Bool { Rules.isLocked(status) }
}

public struct FieldPersonRef: Codable, Sendable, Identifiable, Equatable {
    public let employeeId: String
    public let name: String
    public let company: String?
    public let active: Bool?

    public var id: String { employeeId }

    public init(employeeId: String, name: String, company: String?) {
        self.employeeId = employeeId
        self.name = name
        self.company = company
        active = nil
    }
}

public struct FieldWeekDay: Codable, Sendable, Equatable {
    public let date: String
    public let locked: Bool
}

public struct FieldProgress: Codable, Sendable, Equatable {
    public let day: Double
    public let dayAdded: Double
    public let week: Double
    public let weekAdded: Double
}

public struct FieldWork: Codable, Sendable, Identifiable, Equatable {
    public let estimateLineId: String
    public let no: String?
    public let description: String
    public let unit: String
    public let contractQty: Double
    public let plannedQty: Double
    public var doneQty: Double
    public let doneTotalQty: Double
    public let plannedToDateQty: Double
    public let doneToDateQty: Double
    public let previousQty: Double
    public let lastQty: Double
    public let lastDate: String?
    public let section: String
    public let part: String
    public let order: Double
    public let lockedUntil: String?
    public let note: String?

    public var id: String { estimateLineId }

    public init(estimateLineId: String, no: String?, description: String, unit: String, contractQty: Double = 0,
                plannedQty: Double = 0, doneQty: Double = 0, doneTotalQty: Double = 0, plannedToDateQty: Double = 0,
                doneToDateQty: Double = 0, lastQty: Double = 0, lastDate: String? = nil, section: String = "",
                part: String = "", order: Double = 0) {
        self.estimateLineId = estimateLineId
        self.no = no
        self.description = description
        self.unit = unit
        self.contractQty = contractQty
        self.plannedQty = plannedQty
        self.doneQty = doneQty
        self.doneTotalQty = doneTotalQty
        self.plannedToDateQty = plannedToDateQty
        self.doneToDateQty = doneToDateQty
        previousQty = 0
        self.lastQty = lastQty
        self.lastDate = lastDate
        self.section = section
        self.part = part
        self.order = order
        lockedUntil = nil
        note = nil
    }
}

public struct FieldDay: Codable, Sendable, Equatable {
    public let siteId: String
    public let siteCode: String
    public let siteName: String
    public let date: String
    public let previousDate: String?
    public let locked: Bool
    public let estimateId: String?
    public var people: [FieldPerson]
    public let otherPeople: [FieldPersonRef]
    public var works: [FieldWork]
    public var behindWorks: [FieldWork]
    public let otherWorks: [FieldWork]
    public let progress: FieldProgress?
}

public struct FieldWeek: Codable, Sendable, Equatable {
    public struct Cell: Codable, Sendable, Equatable {
        public let date: String
        public var minutes: Int
        public var status: String?
        public let elsewhereMinutes: Int
    }

    public struct Person: Codable, Sendable, Identifiable, Equatable {
        public let employeeId: String
        public let name: String
        public let company: String?
        public let isSelf: Bool
        public var cells: [Cell]

        public var id: String { employeeId }

        enum CodingKeys: String, CodingKey {
            case employeeId, name, company, cells
            case isSelf = "self"
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            employeeId = try c.decode(String.self, forKey: .employeeId)
            name = try c.decode(String.self, forKey: .name)
            company = try c.decodeIfPresent(String.self, forKey: .company)
            isSelf = try c.decodeIfPresent(Bool.self, forKey: .isSelf) ?? false
            cells = try c.decode([Cell].self, forKey: .cells)
        }
    }

    public let siteId: String
    public let from: String
    public let days: [String]
    public let locked: [Bool]
    public var people: [Person]
    public let otherPeople: [FieldPersonRef]
}

public struct FieldWorks: Codable, Sendable {
    public struct SiteWorks: Codable, Sendable, Identifiable {
        public let siteId: String
        public let siteCode: String
        public let siteName: String
        public let locked: Bool
        public var works: [FieldWork]
        public var behindWorks: [FieldWork]
        public let progress: FieldProgress?

        public var id: String { siteId }
    }

    public let date: String
    public var sites: [SiteWorks]
}

// MARK: - Įrašymas

/// Darbo laikas ląstelėje: nesiųsti (palikti), `null` (nuimti) ar nauja reikšmė.
public enum TimePatch: Sendable, Equatable {
    case keep
    case clear
    case set(start: String, end: String)
}

/// `PUT /api/timesheet/cell` — nustato ląstelės (žmogus × objektas × diena) valandas, ne prideda.
/// Serveris tikrina `.strict()`: siunčiami tik schemos laukai, laikas — tik kai keičiamas.
public struct CellInput: Encodable, Sendable {
    public let employeeId: String
    public let siteId: String
    public let workDate: String
    public let durationMinutes: Int
    public let times: TimePatch
    public let clientOperationId: String

    public init(employeeId: String, siteId: String, workDate: String, durationMinutes: Int, times: TimePatch = .keep,
                clientOperationId: String = UUID().uuidString.lowercased()) {
        self.employeeId = employeeId
        self.siteId = siteId
        self.workDate = workDate
        self.durationMinutes = durationMinutes
        self.times = times
        self.clientOperationId = clientOperationId
    }

    enum CodingKeys: String, CodingKey {
        case employeeId, siteId, workDate, durationMinutes, startTime, endTime, clientOperationId
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(employeeId, forKey: .employeeId)
        try c.encode(siteId, forKey: .siteId)
        try c.encode(workDate, forKey: .workDate)
        try c.encode(durationMinutes, forKey: .durationMinutes)
        switch times {
        case .keep:
            break
        case .clear:
            try c.encodeNil(forKey: .startTime)
            try c.encodeNil(forKey: .endTime)
        case let .set(start, end):
            try c.encode(start, forKey: .startTime)
            try c.encode(end, forKey: .endTime)
        }
        try c.encode(clientOperationId, forKey: .clientOperationId)
    }
}

public struct Cell: Codable, Sendable {
    public let entryId: String
    public let minutes: Int
    public let startTime: String?
    public let endTime: String?
    public let status: String
}

public struct CellResult: Codable, Sendable {
    public let cell: Cell?
}

public struct ProgressInput: Encodable, Sendable {
    public let estimateLineId: String
    public let date: String
    public let quantity: Double

    public init(estimateLineId: String, date: String, quantity: Double) {
        self.estimateLineId = estimateLineId
        self.date = date
        self.quantity = quantity
    }
}

public struct Ok: Codable, Sendable {}

// MARK: - Technika

public struct PersonRef: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
}

public struct MachineHoursRow: Codable, Sendable, Identifiable, Equatable {
    public let machineId: String
    public let code: String?
    public let name: String
    public let typeName: String
    public let status: String
    public let withOperator: Bool
    public let defaultOperator: PersonRef?
    public let assigned: Bool
    public var minutes: Int
    public var `operator`: PersonRef?
    public let note: String?
    public let elsewhere: [Elsewhere]
    public let elsewhereMinutes: Int

    public var id: String { machineId }

    /// „123 · Ekskavatorius" — kodas (jei yra) ir pavadinimas.
    public var title: String { [code, name].compactMap { $0 }.joined(separator: " · ") }
}

public struct MachineOther: Codable, Sendable, Identifiable, Equatable {
    public let machineId: String
    public let code: String?
    public let name: String
    public let plate: String?
    public let typeName: String
    public let recent: Bool?

    public init(machineId: String, code: String?, name: String, plate: String?, typeName: String, recent: Bool?) {
        self.machineId = machineId
        self.code = code
        self.name = name
        self.plate = plate
        self.typeName = typeName
        self.recent = recent
    }

    public var id: String { machineId }
    public var title: String { [code, name].compactMap { $0 }.joined(separator: " · ") }
}

public struct MachinePerson: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let name: String
    public let jobTitle: String?
    public let company: String?
    public let here: Bool
}

public struct MachineHoursDay: Codable, Sendable, Equatable {
    public let siteId: String
    public let date: String
    public let locked: Bool
    public var machines: [MachineHoursRow]
    public let others: [MachineOther]
    public let people: [MachinePerson]
}

/// Operatorius mašinos įraše: nesiųsti (serveris palieka esamą / parenka nuolatinį), be operatoriaus, kitas.
public enum OperatorPatch: Sendable, Equatable {
    case keep
    case none
    case person(String)
}

/// `PUT /api/machinery/hours` — nustato mašinos valandas dienai (minutės kas 30).
public struct MachineHoursInput: Encodable, Sendable {
    public let machineId: String
    public let siteId: String
    public let date: String
    public let minutes: Int
    public let operatorPatch: OperatorPatch
    public let operatorHours: Bool

    public init(machineId: String, siteId: String, date: String, minutes: Int, operator: OperatorPatch = .keep,
                operatorHours: Bool) {
        self.machineId = machineId
        self.siteId = siteId
        self.date = date
        self.minutes = minutes
        operatorPatch = `operator`
        self.operatorHours = operatorHours
    }

    enum CodingKeys: String, CodingKey { case machineId, siteId, date, minutes, operatorId, operatorHours }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(machineId, forKey: .machineId)
        try c.encode(siteId, forKey: .siteId)
        try c.encode(date, forKey: .date)
        try c.encode(minutes, forKey: .minutes)
        switch operatorPatch {
        case .keep: break
        case .none: try c.encodeNil(forKey: .operatorId)
        case let .person(id): try c.encode(id, forKey: .operatorId)
        }
        try c.encode(operatorHours, forKey: .operatorHours)
    }
}

public struct MachineHoursResult: Codable, Sendable {
    public let day: MachineHoursDay
    public let operatorEntry: String
}

// MARK: - Pranešimai

public struct FeedbackInput: Encodable, Sendable {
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

public struct Feedback: Codable, Sendable {
    public let id: String
    public let no: Int
}
