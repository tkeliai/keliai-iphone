import Foundation

/// Kalendorinė diena `YYYY-MM-DD`. Verslo diena, savaitė ir mėnuo — visada pagal Europe/Vilnius,
/// ne pagal telefono laiko juostą (docs/05).
public struct LocalDate: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public static let vilnius = TimeZone(identifier: "Europe/Vilnius")!

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// `"2026-12-11"` → diena; kita forma — `nil`.
    public init?(_ text: String) {
        let parts = text.prefix(10).split(separator: "-")
        guard parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d)
        else { return nil }
        self.init(year: y, month: m, day: d)
    }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let value = LocalDate(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Ne data: \(text)"))
        }
        self = value
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }

    /// Šiandien Vilniuje.
    public static func today(now: Date = Date()) -> LocalDate {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = vilnius
        let c = cal.dateComponents([.year, .month, .day], from: now)
        return LocalDate(year: c.year!, month: c.month!, day: c.day!)
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// `"YYYY-MM"`.
    public var monthString: String { String(format: "%04d-%02d", year, month) }
    /// `"MM-DD"`.
    public var short: String { String(format: "%02d-%02d", month, day) }

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private var utcDate: Date {
        LocalDate.utc.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    public func adding(days: Int) -> LocalDate {
        let d = LocalDate.utc.date(byAdding: .day, value: days, to: utcDate)!
        let c = LocalDate.utc.dateComponents([.year, .month, .day], from: d)
        return LocalDate(year: c.year!, month: c.month!, day: c.day!)
    }

    /// 0 — pirmadienis … 6 — sekmadienis.
    public var weekdayIndex: Int {
        (LocalDate.utc.component(.weekday, from: utcDate) + 5) % 7
    }

    /// Savaitės pirmadienis (`fieldWeekStart`).
    public var weekStart: LocalDate { adding(days: -weekdayIndex) }

    public var monthStart: LocalDate { LocalDate(year: year, month: month, day: 1) }

    public static func < (a: LocalDate, b: LocalDate) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    /// Trumpi savaitės dienų pavadinimai, kaip vebe.
    public static let dayNames = ["Pr", "An", "Tr", "Kt", "Pn", "Š", "S"]

    /// `"Pn · 12-11"` — dienos antraštė.
    public var headerTitle: String { "\(LocalDate.dayNames[weekdayIndex]) · \(short)" }

    /// `09-28/10-04`, `10-05/11`, kitais metais — pilnos datos (`dayRange`).
    public static func range(_ from: LocalDate, _ to: LocalDate) -> String {
        if from.year != to.year { return "\(from)/\(to)" }
        if from.month == to.month { return "\(from.short)/\(String(format: "%02d", to.day))" }
        return "\(from.short)/\(to.short)"
    }
}
