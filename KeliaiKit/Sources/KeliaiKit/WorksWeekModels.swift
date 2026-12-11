import Foundation

// Darbų savaitės vaizdas — tie patys `GET /api/field/day` ir `GET /api/field/works`, savaitės laukai.

/// Sąmatos eilutė su savaitės planu ir faktu (`FieldWork` su `weekPlan` / `weekDone`).
public struct WeekWork: Codable, Sendable, Identifiable, Equatable {
    public let estimateLineId: String
    public let no: String?
    public let description: String
    public let unit: String
    public let contractQty: Double
    public let plannedToDateQty: Double
    public let doneToDateQty: Double
    public let doneExceptWeekQty: Double
    public let weekPlan: [Double]
    public var weekDone: [Double]
    public let section: String?
    public let lockedUntil: String?

    public var id: String { estimateLineId }

    public init(estimateLineId: String, no: String? = nil, description: String, unit: String, contractQty: Double = 0,
                plannedToDateQty: Double = 0, doneToDateQty: Double = 0, doneExceptWeekQty: Double = 0,
                weekPlan: [Double] = [], weekDone: [Double] = [], lockedUntil: String? = nil) {
        self.estimateLineId = estimateLineId
        self.no = no
        self.description = description
        self.unit = unit
        self.contractQty = contractQty
        self.plannedToDateQty = plannedToDateQty
        self.doneToDateQty = doneToDateQty
        self.doneExceptWeekQty = doneExceptWeekQty
        self.weekPlan = weekPlan
        self.weekDone = weekDone
        section = nil
        self.lockedUntil = lockedUntil
    }

    enum CodingKeys: String, CodingKey {
        case estimateLineId, no, description, unit, contractQty, plannedToDateQty, doneToDateQty, doneExceptWeekQty,
             weekPlan, weekDone, section, lockedUntil
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        estimateLineId = try c.decode(String.self, forKey: .estimateLineId)
        no = try c.decodeIfPresent(String.self, forKey: .no)
        description = try c.decode(String.self, forKey: .description)
        unit = try c.decode(String.self, forKey: .unit)
        contractQty = try c.decodeIfPresent(Double.self, forKey: .contractQty) ?? 0
        plannedToDateQty = try c.decodeIfPresent(Double.self, forKey: .plannedToDateQty) ?? 0
        doneToDateQty = try c.decodeIfPresent(Double.self, forKey: .doneToDateQty) ?? 0
        doneExceptWeekQty = try c.decodeIfPresent(Double.self, forKey: .doneExceptWeekQty) ?? 0
        weekPlan = try c.decodeIfPresent([Double].self, forKey: .weekPlan) ?? []
        weekDone = try c.decodeIfPresent([Double].self, forKey: .weekDone) ?? []
        section = try c.decodeIfPresent(String.self, forKey: .section)
        lockedUntil = try c.decodeIfPresent(String.self, forKey: .lockedUntil)
    }

    public func plan(_ i: Int) -> Double { i < weekPlan.count ? weekPlan[i] : 0 }
    public func done(_ i: Int) -> Double { i < weekDone.count ? weekDone[i] : 0 }

    public var planTotal: Double { Rules.round4(weekPlan.reduce(0, +)) }
    public var doneTotal: Double { Rules.round4(weekDone.reduce(0, +)) }
    /// Atlikta iš viso su šia savaite.
    public var total: Double { Rules.round4(doneExceptWeekQty + doneTotal) }
    /// Likutis pagal sąmatą, neskaičiuojant šios savaitės.
    public var rest: Double { Rules.round4(max(0, contractQty - doneExceptWeekQty)) }
    public var inWeek: Bool { weekPlan.contains { $0 > 0 } || weekDone.contains { $0 > 0 } }
    public var missing: Double { Rules.round4(max(0, plannedToDateQty - doneToDateQty)) }
}

public struct WeekDayInfo: Codable, Sendable, Equatable {
    public let date: String
    public let locked: Bool

    public init(date: String, locked: Bool) {
        self.date = date
        self.locked = locked
    }
}

/// `GET /api/field/day` — tik tai, ko reikia savaitės vaizdui.
public struct WeekSiteDay: Codable, Sendable {
    public let siteId: String
    public let locked: Bool?
    public let weekDays: [WeekDayInfo]?
    public let works: [WeekWork]
    public let behindWorks: [WeekWork]
    public let otherWorks: [WeekWork]

    /// Visi objekto darbai be pasikartojimų.
    public var all: [WeekWork] {
        var seen = Set<String>()
        return (works + behindWorks + otherWorks).filter { seen.insert($0.id).inserted }
    }
}

/// `GET /api/field/works` — mano objektai, savaitės laukai.
public struct WeekSites: Codable, Sendable {
    public struct SiteWeek: Codable, Sendable, Identifiable {
        public let siteId: String
        public let siteCode: String
        public let siteName: String
        public let weekWorks: [WeekWork]?
        public let behindWorks: [WeekWork]?
        public let weekDays: [WeekDayInfo]?

        public var id: String { siteId }
    }

    public let sites: [SiteWeek]
}

/// `PUT /api/field/progress/week` — vieno darbo savaitės dienų kiekiai (tik pasikeitusios dienos).
public struct ProgressWeekInput: Encodable, Sendable {
    public struct Day: Encodable, Sendable, Equatable {
        public let date: String
        public let quantity: Double
        /// Kiekis, kurį matė vartotojas — serveris atmes, jei tuo metu pakeitė kitas.
        public let was: Double?

        public init(date: String, quantity: Double, was: Double?) {
            self.date = date
            self.quantity = quantity
            self.was = was
        }
    }

    public let estimateLineId: String
    public let days: [Day]

    public init(estimateLineId: String, days: [Day]) {
        self.estimateLineId = estimateLineId
        self.days = days
    }
}

public enum WeekRules {
    /// Kodėl dienos keisti negalima (`dayClosed` + `lineDayClosed`); `nil` — galima.
    public static func closed(_ day: WeekDayInfo, work: WeekWork, today: String) -> String? {
        if day.locked { return "uždaryta" }
        if day.date > today { return "dar neatėjo" }
        if let until = work.lockedUntil, day.date <= String(until.prefix(10)) { return "sulyginta" }
        return nil
    }

    private static func decimals(_ n: Double) -> Int {
        for p in 0..<4 {
            let x = n * pow(10, Double(p))
            if abs(x.rounded() - x) < 1e-6 { return p }
        }
        return 4
    }

    /// Paskirsto `total` pagal svorius didžiausių liekanų metodu (`spreadByWeights`). Suma lygi `total`.
    public static func spreadByWeights(_ total: Double, _ weights: [Double]) -> [Double] {
        if weights.isEmpty { return [] }
        let w = weights.contains { $0 > 0 } ? weights.map { max(0, $0) } : weights.map { _ in 1.0 }
        let count = w.filter { $0 > 0 }.count
        var p = decimals(total)
        while p < 4, Int((total * pow(10, Double(p))).rounded()) < count { p += 1 }
        let scale = pow(10, Double(p))
        let units = Int((total * scale).rounded())
        let sum = w.reduce(0, +)
        let raw = w.map { Double(units) * $0 / sum }
        var out = raw.map { Int($0.rounded(.down)) }
        var left = units - out.reduce(0, +)
        let order = raw.indices.filter { w[$0] > 0 }.sorted { a, b in
            let fa = raw[a] - raw[a].rounded(.down)
            let fb = raw[b] - raw[b].rounded(.down)
            return fa != fb ? fa > fb : a < b
        }
        for i in order {
            if left <= 0 { break }
            out[i] += 1
            left -= 1
        }
        return out.map { Rules.round4(Double($0) / scale) }
    }

    /// Savaitės suma → dienos: uždarų dienų faktas lieka, likutis dalijamas atviroms dienoms pagal
    /// esamą faktą, kitaip planą, kitaip po lygiai darbo dienoms (`spreadWeek`). `nil` — neįmanoma.
    public static func spreadWeek(total: Double, days: [(current: Double, plan: Double, open: Bool)]) -> [Double]? {
        let fixed = days.reduce(0.0) { $0 + ($1.open ? 0 : $1.current) }
        let target = Rules.round4(total - fixed)
        let open = days.indices.filter { days[$0].open }
        if target < 0 || (target > 0 && open.isEmpty) { return nil }
        var out = days.map { $0.current }
        if open.isEmpty { return out }
        if target == 0 {
            for i in open { out[i] = 0 }
            return out
        }
        let candidates: [[Double]] = [
            open.map { days[$0].current },
            open.map { days[$0].plan },
            open.map { $0 < 5 ? 1.0 : 0.0 },
        ]
        let weights = candidates.first { $0.contains { $0 > 0 } } ?? open.map { _ in 1.0 }
        let shares = spreadByWeights(target, weights)
        for (k, i) in open.enumerated() { out[i] = shares[k] }
        return out
    }

    /// Pakeitimai įrašymui: tik dienos, kurių kiekis pasikeitė.
    public static func changes(work: WeekWork, days: [WeekDayInfo], next: [Double]) -> [ProgressWeekInput.Day] {
        var out: [ProgressWeekInput.Day] = []
        for (i, d) in days.enumerated() where i < next.count {
            let was = work.done(i)
            if abs(next[i] - was) > 1e-9 {
                out.append(.init(date: d.date, quantity: Rules.round4(next[i]), was: was))
            }
        }
        return out
    }
}
