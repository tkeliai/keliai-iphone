import Foundation

// „Mano valandos" (darbų / projekto vadovo savo valandos) — openapi: FieldMyDay, MyDayInput.

public struct MyDay: Codable, Sendable, Equatable {
    public struct Employee: Codable, Sendable, Equatable {
        public let id: String
        public let name: String
    }

    public struct SiteHours: Codable, Sendable, Equatable, Identifiable {
        public let siteId: String
        public let siteCode: String
        public let siteName: String
        public let mine: Bool
        public var minutes: Int
        /// `nil` | `DRAFT` | `RETURNED` | `SUBMITTED` | `APPROVED` | `MULTIPLE`.
        public let status: String?
        public let previousMinutes: Int

        public var id: String { siteId }

        public init(siteId: String, siteCode: String, siteName: String, mine: Bool = true, minutes: Int = 0,
                    status: String? = nil, previousMinutes: Int = 0) {
            self.siteId = siteId
            self.siteCode = siteCode
            self.siteName = siteName
            self.mine = mine
            self.minutes = minutes
            self.status = status
            self.previousMinutes = previousMinutes
        }

        /// Įrašo nėra, juodraštis arba grąžinta (`canEditMySite`).
        public var canEdit: Bool { status == nil || status == "DRAFT" || status == "RETURNED" }

        public var statusNote: String {
            if status == "MULTIPLE" { return "keli įrašai — keiskite per darbo įrašus" }
            if status == "APPROVED" { return "patvirtinta" }
            return canEdit ? "" : "pateikta tvirtinti"
        }
    }

    public let date: String
    public let previousDate: String
    public let employee: Employee?
    public let locked: Bool
    public var sites: [SiteHours]

    public init(date: String, previousDate: String, employee: Employee?, locked: Bool, sites: [SiteHours]) {
        self.date = date
        self.previousDate = previousDate
        self.employee = employee
        self.locked = locked
        self.sites = sites
    }

    public var total: Int { sites.reduce(0) { $0 + $1.minutes } }
    public var previousTotal: Int { sites.reduce(0) { $0 + $1.previousMinutes } }

    public func editable(_ site: SiteHours) -> Bool { !locked && site.canEdit }
}

/// `PUT /api/field/my-day` — tik pasikeitę objektai, viena transakcija.
public struct MyDayInput: Encodable, Sendable {
    public struct SiteMinutes: Encodable, Sendable, Equatable {
        public let siteId: String
        public let minutes: Int

        public init(siteId: String, minutes: Int) {
            self.siteId = siteId
            self.minutes = minutes
        }
    }

    public let date: String
    public let sites: [SiteMinutes]

    public init(date: String, sites: [SiteMinutes]) {
        self.date = date
        self.sites = sites
    }
}

public enum MyHoursRules {
    /// Greiti mygtukai prie objekto (val.).
    public static let siteChips = [0, 1, 2, 4, 8]
    /// „Paskirstyti" — dažniausios dienos sumos (val.).
    public static let totalChips = [6, 7, 8, 9, 10]

    /// Dienos valandos objektams: nekeičiamas paliekame, likusius pusvalandžius dalijame po lygiai
    /// (`spreadDayMinutes`). `nil` — neįmanoma.
    public static func spread(total: Int, sites: [(minutes: Int, editable: Bool, selected: Bool)]) -> [Int]? {
        let fixed = sites.reduce(0) { $0 + ($1.editable ? 0 : $1.minutes) }
        let count = sites.filter { $0.editable && $0.selected }.count
        let rest = total - fixed
        guard count > 0, total <= Rules.maxDayMinutes, rest >= 0, rest % 30 == 0 else { return nil }
        let steps = rest / 30
        let base = steps / count
        var remainder = steps % count
        return sites.map { site -> Int in
            if !site.editable { return site.minutes }
            if !site.selected { return 0 }
            if remainder == 0 { return base * 30 }
            remainder -= 1
            return (base + 1) * 30
        }
    }

    /// „Kaip vakar": tušti ir keičiami objektai gauna ankstesnės darbo dienos valandas.
    public static func copied(_ day: MyDay) -> [Int] {
        day.sites.map { s in
            day.editable(s) && s.minutes == 0 && s.previousMinutes > 0 ? s.previousMinutes : s.minutes
        }
    }

    /// Kūnas iš naujų minučių (tik pasikeitę objektai); klaida — tekstu.
    public static func input(_ day: MyDay, minutes: [Int]) -> Result<MyDayInput?, APIError> {
        guard day.employee != nil, !day.locked else {
            return .failure(APIError(status: -1, message: "Šios dienos valandų keisti negalima."))
        }
        if minutes.reduce(0, +) > Rules.maxDayMinutes {
            return .failure(APIError(
                status: -1,
                message: "Visuose objektuose kartu galima įrašyti iki \(Format.hours(Rules.maxDayMinutes)) val."))
        }
        var changed: [MyDayInput.SiteMinutes] = []
        for (i, site) in day.sites.enumerated() {
            let next = i < minutes.count ? minutes[i] : site.minutes
            if next == site.minutes { continue }
            if !site.canEdit {
                return .failure(APIError(status: -1, message: "\(site.siteCode): šio objekto valandų keisti negalima."))
            }
            changed.append(.init(siteId: site.siteId, minutes: next))
        }
        return .success(changed.isEmpty ? nil : MyDayInput(date: String(day.date.prefix(10)), sites: changed))
    }
}
