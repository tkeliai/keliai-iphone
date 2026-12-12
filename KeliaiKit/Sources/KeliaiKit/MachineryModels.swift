import Foundation

// Technikos lenta ir užsakymai („Užsakymai") — openapi: MachineryBoard, NeedInput, MachineMoveInput.

/// Savaitės dienų kaukė (Pr = 1 … Sk = 64), kaip `@keliai/shared` `machinery.ts`.
public enum WeekMask {
    public static let names = ["Pr", "An", "Tr", "Kt", "Pn", "Št", "Sk"]
    /// Pr–Pn.
    public static let workWeek = 0b0011111

    public static func has(_ mask: Int, _ day: Int) -> Bool { mask & (1 << day) != 0 }

    /// „Pr–Pn", „Pr–Tr, Pn", „Št" (`daysLabel`).
    public static func label(_ mask: Int) -> String {
        var parts: [String] = []
        var d = 0
        while d < 7 {
            if has(mask, d) {
                var e = d
                while e + 1 < 7, has(mask, e + 1) { e += 1 }
                parts.append(e == d ? names[d] : "\(names[d])–\(names[e])")
                d = e
            }
            d += 1
        }
        return parts.joined(separator: ", ")
    }
}

public struct WeekAssignment: Codable, Sendable, Equatable {
    public let week: String
    public let siteId: String
    public let days: Int

    public init(week: String, siteId: String, days: Int) {
        self.week = week
        self.siteId = siteId
        self.days = days
    }
}

public struct MachineryType: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public struct MachineRepair: Codable, Sendable, Equatable {
    public let from: String
    public let to: String
    public let status: String?
    public let actualFrom: String?
    public let actualTo: String?

    public init(from: String, to: String, status: String? = nil, actualFrom: String? = nil, actualTo: String? = nil) {
        self.from = from
        self.to = to
        self.status = status
        self.actualFrom = actualFrom
        self.actualTo = actualTo
    }

    /// Baigtą remontą riboja faktinės datos, užsitęsusį — bent ši diena (`repairEffectiveDates`).
    public func effective(today: String) -> (from: String, to: String) {
        let f = actualFrom ?? from
        let t = actualTo ?? ((status == "ACTIVE" && to < today) ? today : to)
        return (String(f.prefix(10)), String(t.prefix(10)))
    }
}

public struct BoardMachine: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let typeId: String
    public let typeName: String?
    public let code: String?
    public let openFaultCount: Int?
    public let repairs: [MachineRepair]?
    public let name: String
    public let `operator`: String?
    public let operatorId: String?
    public let operatorName: String?
    public let withOperator: Bool?
    public let plate: String?
    public let owned: Bool?
    public let lessor: String?
    public let rate: Double?
    public let status: String
    public let note: String?
    public let fuel: String?
    public let meter: String?
    public let normKm: Double?
    public let normHours: Double?
    public let normNote: String?
    public let assignments: [WeekAssignment]

    public init(id: String, typeId: String, name: String, code: String? = nil, status: String = "WORKING",
                repairs: [MachineRepair]? = nil, assignments: [WeekAssignment] = []) {
        self.id = id
        self.typeId = typeId
        typeName = nil
        self.code = code
        openFaultCount = nil
        self.repairs = repairs
        self.name = name
        `operator` = nil
        operatorId = nil
        operatorName = nil
        withOperator = nil
        plate = nil
        owned = nil
        lessor = nil
        rate = nil
        self.status = status
        note = nil
        fuel = nil
        meter = nil
        normKm = nil
        normHours = nil
        normNote = nil
        self.assignments = assignments
    }

    /// Operatorius: susietas darbuotojas arba laisvas tekstas.
    public var driver: String? { operatorName ?? `operator` }
}

public struct MachinerySite: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let code: String
    public let name: String
    public let color: String?
    public let active: Bool
    public let mine: Bool

    public init(id: String, code: String, name: String, active: Bool = true, mine: Bool = false) {
        self.id = id
        self.code = code
        self.name = name
        color = nil
        self.active = active
        self.mine = mine
    }
}

public struct ResourceNeed: Codable, Sendable, Equatable {
    public let siteId: String
    public let week: String
    public let typeId: String?
    public let quantity: Int
    public let days: Int
    public let note: String?

    public init(siteId: String, week: String, typeId: String?, quantity: Int, days: Int = WeekMask.workWeek,
                note: String? = nil) {
        self.siteId = siteId
        self.week = week
        self.typeId = typeId
        self.quantity = quantity
        self.days = days
        self.note = note
    }
}

public struct BoardEmployee: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let assignments: [WeekAssignment]
    /// Pareigos (Vecticum), pvz. „Mechanizatorius".
    public let jobTitle: String?
    /// Kitos įmonės žmogus — įmonės pavadinimas.
    public let company: String?

    public init(id: String, name: String, assignments: [WeekAssignment] = [], jobTitle: String? = nil,
                company: String? = nil) {
        self.id = id
        self.name = name
        self.assignments = assignments
        self.jobTitle = jobTitle
        self.company = company
    }

    /// „Vardas · Įmonė" (`nameWithCompany`).
    public var label: String { (company ?? "").isEmpty ? name : "\(name) · \(company ?? "")" }
}

public struct MachineryBoard: Codable, Sendable, Equatable {
    public let weeks: [String]
    public let types: [MachineryType]
    public let machines: [BoardMachine]
    public let sites: [MachinerySite]
    public let needs: [ResourceNeed]
    public let employees: [BoardEmployee]
    public let canAssign: Bool

    public init(weeks: [String], types: [MachineryType], machines: [BoardMachine], sites: [MachinerySite],
                needs: [ResourceNeed], employees: [BoardEmployee], canAssign: Bool = false) {
        self.weeks = weeks
        self.types = types
        self.machines = machines
        self.sites = sites
        self.needs = needs
        self.employees = employees
        self.canAssign = canAssign
    }
}

/// `PUT /api/machinery/need` — objekto poreikis savaitei; `typeId: null` — žmonės. 0 — pašalinti.
public struct NeedInput: Encodable, Sendable {
    public let siteId: String
    public let week: String
    public let typeId: String?
    public let quantity: Int
    public let days: Int?
    /// Prierašas siunčiamas tik kai keičiamas (`noteOnly`).
    public let note: String?
    public let noteOnly: Bool

    public init(siteId: String, week: String, typeId: String?, quantity: Int, days: Int? = nil) {
        self.siteId = siteId
        self.week = week
        self.typeId = typeId
        self.quantity = quantity
        self.days = days
        note = nil
        noteOnly = false
    }

    /// Tik prierašas: kiekis ir dienos nekeičiami.
    public init(siteId: String, week: String, typeId: String?, quantity: Int, note: String) {
        self.siteId = siteId
        self.week = week
        self.typeId = typeId
        self.quantity = quantity
        days = nil
        self.note = note
        noteOnly = true
    }

    enum CodingKeys: String, CodingKey { case siteId, week, typeId, quantity, days, note, noteOnly }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(siteId, forKey: .siteId)
        try c.encode(week, forKey: .week)
        // `typeId` privalomas ir gali būti `null` (žmonės).
        if let typeId { try c.encode(typeId, forKey: .typeId) } else { try c.encodeNil(forKey: .typeId) }
        try c.encode(quantity, forKey: .quantity)
        try c.encodeIfPresent(days, forKey: .days)
        if noteOnly { try c.encode(note ?? "", forKey: .note) }
        try c.encode(noteOnly, forKey: .noteOnly)
    }
}

/// `PUT /api/machinery/move` — paskirtą mašiną perkelti į kitą objektą pasirinktomis dienomis.
public struct MachineMoveInput: Encodable, Sendable {
    public let machineId: String
    public let week: String
    public let toSiteId: String
    public let days: Int

    public init(machineId: String, week: String, toSiteId: String, days: Int) {
        self.machineId = machineId
        self.week = week
        self.toSiteId = toSiteId
        self.days = days
    }
}

/// `PUT /api/machinery/machines/{id}` — mašinos kortelė (keičia tas, kas skirsto techniką).
public struct MachineInput: Encodable, Sendable {
    public var typeId: String
    public var name: String
    public var plate: String?
    public var code: String?
    public var `operator`: String?
    public var operatorId: String?
    public var withOperator: Bool
    public var owned: Bool
    public var lessor: String?
    public var rate: Double?
    public var status: String
    public var note: String?
    /// Kelionės lapų laukai siunčiami tik kai modulis įjungtas (kitaip — nekeičiami).
    public var waybills: Bool
    public var fuel: String?
    public var meter: String?
    public var normKm: Double?
    public var normHours: Double?
    public var normNote: String?

    public init(typeId: String, name: String, plate: String?, code: String?, operator: String?, operatorId: String?,
                withOperator: Bool, owned: Bool, lessor: String?, rate: Double?, status: String, note: String?,
                waybills: Bool = false, fuel: String? = nil, meter: String? = nil, normKm: Double? = nil,
                normHours: Double? = nil, normNote: String? = nil) {
        self.typeId = typeId
        self.name = name
        self.plate = plate
        self.code = code
        self.operator = `operator`
        self.operatorId = operatorId
        self.withOperator = withOperator
        self.owned = owned
        self.lessor = lessor
        self.rate = rate
        self.status = status
        self.note = note
        self.waybills = waybills
        self.fuel = fuel
        self.meter = meter
        self.normKm = normKm
        self.normHours = normHours
        self.normNote = normNote
    }

    enum CodingKeys: String, CodingKey {
        case typeId, name, plate, code, `operator`, operatorId, withOperator, owned, lessor, rate, status, note, fuel,
             meter, normKm, normHours, normNote
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(typeId, forKey: .typeId)
        try c.encode(name, forKey: .name)
        try c.encodeOrNull(plate, forKey: .plate)
        try c.encodeOrNull(code, forKey: .code)
        try c.encodeOrNull(`operator`, forKey: .operator)
        try c.encodeOrNull(operatorId, forKey: .operatorId)
        try c.encode(withOperator, forKey: .withOperator)
        try c.encode(owned, forKey: .owned)
        try c.encodeOrNull(lessor, forKey: .lessor)
        try c.encodeOrNull(rate, forKey: .rate)
        try c.encode(status, forKey: .status)
        try c.encodeOrNull(note, forKey: .note)
        if waybills {
            try c.encodeOrNull(fuel, forKey: .fuel)
            try c.encodeOrNull(meter, forKey: .meter)
            try c.encodeOrNull(normKm, forKey: .normKm)
            try c.encodeOrNull(normHours, forKey: .normHours)
            try c.encodeOrNull(normNote, forKey: .normNote)
        }
    }
}

/// Pastaba arba gedimas apie mašiną (`MachineConditionNote`).
public struct MachineConditionNote: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let kind: String
    public let text: String
    public let canWork: Bool
    public let author: String
    public let createdAt: String
    public let resolvedBy: String?
    public let resolvedAt: String?
    public let resolution: String?
}

/// Remontas / neprieinamumas mašinos kortelėje (`MachineRepair` su id).
public struct MachineRepairRow: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let from: String
    public let to: String
    public let kind: String
    public let comment: String
    public let status: String
    public let actualFrom: String?
    public let actualTo: String?
    public let noteId: String?
    public let stamp: String?
}

/// `GET /api/machinery/machines/{id}/condition`.
public struct MachineCondition: Codable, Sendable, Equatable {
    public let notes: [MachineConditionNote]
    public let repairs: [MachineRepairRow]
    public let canManage: Bool
    public let machineLabel: String?
}

/// `POST /api/machinery/machines/{id}/notes` — pranešimas apie mašiną.
public struct MachineNoteInput: Encodable, Sendable {
    public let kind: String
    public let text: String
    public let canWork: Bool
    /// Pakartotinis siuntimas to paties pranešimo nedubliuoja.
    public let clientOperationId: String

    public init(kind: String, text: String, canWork: Bool, clientOperationId: String) {
        self.kind = kind
        self.text = text
        self.canWork = canWork
        self.clientOperationId = clientOperationId
    }
}

/// `PUT /api/machinery/notes/{id}/resolve`.
public struct MachineResolutionInput: Encodable, Sendable {
    public let comment: String

    public init(comment: String) {
        self.comment = comment
    }
}

/// `POST /api/machinery/machines/{id}/repairs`, `PUT /api/machinery/repairs/{id}`.
public struct MachineRepairInput: Encodable, Sendable {
    public let from: String
    public let to: String
    public let kind: String
    public let comment: String
    public let status: String
    public let actualFrom: String?
    public let actualTo: String?
    public let noteId: String?
    /// Redaguojant — remonto žyma (pasenusi forma → 409).
    public let expectedStamp: String?

    public init(from: String, to: String, kind: String, comment: String, status: String, actualFrom: String? = nil,
                actualTo: String? = nil, noteId: String? = nil, expectedStamp: String? = nil) {
        self.from = from
        self.to = to
        self.kind = kind
        self.comment = comment
        self.status = status
        // Kaip vebe: faktinės datos — tik pradėtam / baigtam remontui.
        self.actualFrom = status == "PLANNED" ? nil : actualFrom
        self.actualTo = status == "DONE" ? actualTo : nil
        self.noteId = noteId
        self.expectedStamp = expectedStamp
    }

    enum CodingKeys: String, CodingKey {
        case from, to, kind, comment, status, actualFrom, actualTo, noteId, expectedStamp
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(from, forKey: .from)
        try c.encode(to, forKey: .to)
        try c.encode(kind, forKey: .kind)
        try c.encode(comment, forKey: .comment)
        try c.encode(status, forKey: .status)
        try c.encodeOrNull(actualFrom, forKey: .actualFrom)
        try c.encodeOrNull(actualTo, forKey: .actualTo)
        try c.encodeOrNull(noteId, forKey: .noteId)
        try c.encodeIfPresent(expectedStamp, forKey: .expectedStamp)
    }
}

/// `{ok, warnings?}` — atsakymas su perspėjimais.
public struct OkWarnings: Codable, Sendable {
    public let warnings: [String]?
}

/// Objekto × savaitės suvestinė: kiek reikia ir kiek paskirta (`coverOf`).
public struct MachineryCover: Sendable, Equatable {
    public struct TypeCover: Sendable, Equatable {
        public let typeId: String
        public let name: String
        public let need: Int
        public let assigned: Int
        public let days: Int
    }

    public let people: Int
    public let peopleDays: Int
    public let peopleAssigned: Int
    public let types: [TypeCover]
}

public enum MachineryRules {
    public static let statuses = ["WORKING", "REPAIR", "RETIRED"]
    public static let fuels = ["DIESEL", "PETROL", "GAS"]
    public static let meters = ["KM", "MOTO", "BOTH"]
    public static let repairKinds = ["PLANNED", "REPAIR", "INSPECTION", "OTHER"]
    public static let repairStatuses = ["PLANNED", "ACTIVE", "DONE"]

    public static func statusLabel(_ status: String) -> String {
        switch status {
        case "WORKING": "Dirba"
        case "REPAIR": "Remonte"
        case "RETIRED": "Nurašyta"
        default: status
        }
    }

    public static func fuelLabel(_ fuel: String) -> String {
        switch fuel {
        case "DIESEL": "Dyzelinas"
        case "PETROL": "Benzinas"
        case "GAS": "Dujos"
        default: fuel
        }
    }

    public static func meterLabel(_ meter: String) -> String {
        switch meter {
        case "KM": "Spidometras (km)"
        case "MOTO": "Motovalandos"
        case "BOTH": "Spidometras ir motovalandos"
        default: meter
        }
    }

    public static func repairKindLabel(_ kind: String) -> String {
        switch kind {
        case "PLANNED": "Planinis remontas"
        case "REPAIR": "Remontas"
        case "INSPECTION": "TA"
        case "OTHER": "Kita"
        default: kind
        }
    }

    public static func repairStatusLabel(_ status: String) -> String {
        switch status {
        case "PLANNED": "Planuojamas"
        case "ACTIVE": "Vyksta"
        case "DONE": "Baigtas"
        default: status
        }
    }

    /// Ar galima skirti technikos operatoriumi: mechanizatorius arba pareigos nežinomos (`canOperate`).
    public static func canOperate(_ jobTitle: String?) -> Bool {
        let t = (jobTitle ?? "").lowercased()
        let known = t.contains("darbinink") || t.contains("mechanizator") || t.contains("vairuotoj")
        return !known || t.contains("mechanizator")
    }

    /// Formos skaičius („45,50"): tuščia — `nil` (išvalyti); neteisingas — klaida.
    public static func optionalNumber(_ text: String) -> Result<Double?, MachineNumberError> {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return .success(nil) }
        guard let v = Rules.parseNumber(t), v >= 0 else { return .failure(MachineNumberError()) }
        return .success(v)
    }

    /// Remonto dienos savaitėje (kaukė) — `repairMask`.
    public static func repairMask(_ repairs: [MachineRepair]?, week: String, today: String) -> Int {
        guard let repairs, !repairs.isEmpty, let start = LocalDate(week) else { return 0 }
        var mask = 0
        for d in 0..<7 {
            let day = start.adding(days: d).description
            let hit = repairs.contains { r in
                let e = r.effective(today: today)
                return e.from <= day && day <= e.to
            }
            if hit { mask |= 1 << d }
        }
        return mask
    }

    private static func assigned(_ list: [(assignments: [WeekAssignment], repairs: [MachineRepair]?)], siteId: String,
                                 week: String, days: Int, need: Bool, today: String) -> Int {
        if !need {
            return list.filter { r in r.assignments.contains { $0.week == week && $0.siteId == siteId } }.count
        }
        var best: Int?
        for d in 0..<7 where WeekMask.has(days, d) {
            let n = list.filter { r in
                r.assignments.contains { $0.week == week && $0.siteId == siteId && WeekMask.has($0.days, d) }
                    && !WeekMask.has(repairMask(r.repairs, week: week, today: today), d)
            }.count
            best = min(best ?? n, n)
        }
        return best ?? 0
    }

    public static func cover(_ board: MachineryBoard, siteId: String, week: String,
                             today: String = LocalDate.today().description) -> MachineryCover {
        func need(_ typeId: String?) -> ResourceNeed? {
            board.needs.first { $0.siteId == siteId && $0.week == week && $0.typeId == typeId }
        }
        let p = need(nil)
        let people = board.employees.map { (assignments: $0.assignments, repairs: nil as [MachineRepair]?) }
        var types: [MachineryCover.TypeCover] = []
        for t in board.types {
            let n = need(t.id)
            let days = n?.days ?? WeekMask.workWeek
            // Remonte / nurašyta mašina poreikio nepadengia, net jei paskyrimas liko.
            let list = board.machines.filter { $0.typeId == t.id && $0.status == "WORKING" }
                .map { (assignments: $0.assignments, repairs: $0.repairs) }
            let a = assigned(list, siteId: siteId, week: week, days: days, need: n != nil, today: today)
            let q = n?.quantity ?? 0
            if q > 0 || a > 0 {
                types.append(.init(typeId: t.id, name: t.name, need: q, assigned: a, days: days))
            }
        }
        let peopleDays = p?.days ?? WeekMask.workWeek
        return MachineryCover(
            people: p?.quantity ?? 0, peopleDays: peopleDays,
            peopleAssigned: assigned(people, siteId: siteId, week: week, days: peopleDays, need: p != nil,
                                     today: today),
            types: types)
    }

    /// Ar mašina tinka paieškai (`machineMatches` be tipo).
    public static func matches(_ m: BoardMachine, search: String) -> Bool {
        let s = search.trimmingCharacters(in: .whitespaces).lowercased()
        if s.isEmpty { return true }
        let compact = s.replacingOccurrences(of: " ", with: "")
        let fields: [String?] = [m.code, m.name, m.plate, m.driver, m.lessor, m.note]
        return fields.contains { v in
            let t = (v ?? "").lowercased()
            return t.contains(s) || t.replacingOccurrences(of: " ", with: "").contains(compact)
        }
    }

    /// Šiandienos savaitės dienos numeris Vilniuje: Pr = 0 … Sk = 6.
    public static func todayIndex(_ today: LocalDate = LocalDate.today()) -> Int { today.weekdayIndex }
}

/// Neteisingas skaičius formos lauke.
public struct MachineNumberError: Error, Sendable, Equatable {
    public init() {}
}
