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
    public let operatorName: String?
    public let plate: String?
    public let owned: Bool?
    public let lessor: String?
    public let status: String
    public let note: String?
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
        operatorName = nil
        plate = nil
        owned = nil
        lessor = nil
        self.status = status
        note = nil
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

    public init(id: String, name: String, assignments: [WeekAssignment] = []) {
        self.id = id
        self.name = name
        self.assignments = assignments
    }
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
