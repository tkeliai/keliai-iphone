import Foundation

/// Savitarnos „Mano“ rodymo taisyklės (kaip veb `lib/format.ts` ir `SelfApp.tsx`).
public enum ManoFormat {
    /// SMS kodo ilgis (`driverCodeLength`).
    public static let codeLength = 6

    /// Tik skaitmenys, ne daugiau kaip kodo ilgis.
    public static func codeDigits(_ text: String) -> String {
        String(text.filter { $0.isASCII && $0.isNumber }.prefix(codeLength))
    }

    /// Ar numerį jau galima siųsti: bent 8 skaitmenys.
    public static func phoneReady(_ text: String) -> Bool {
        text.filter { $0.isASCII && $0.isNumber }.count >= 8
    }

    /// Dienos: iki 2 skaitmenų po kablelio.
    public static func days(_ value: Double) -> String {
        Format.number(value, maxFraction: 2)
    }

    /// `10-05/11`, `09-28/10-04` arba pilnos datos (`dayRange`); neatpažinus — kaip gauta.
    public static func dayRange(_ from: String, _ to: String) -> String {
        guard let a = LocalDate(from), let b = LocalDate(to) else { return "\(from)/\(to)" }
        return LocalDate.range(a, b)
    }

    /// ISO laikas → `2026-12-11 14:05:33` Vilniaus laiku (kaip `toLocaleString('lt-LT')`).
    public static func dateTime(_ iso: String) -> String {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = parser.date(from: iso)
        if date == nil {
            parser.formatOptions = [.withInternetDateTime]
            date = parser.date(from: iso)
        }
        guard let date else { return iso }
        let out = DateFormatter()
        out.locale = Locale(identifier: "en_US_POSIX")
        out.timeZone = LocalDate.vilnius
        out.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return out.string(from: date)
    }

    /// Mėnuo `YYYY-MM` po `n` mėnesių (gali būti neigiamas); neatpažinus — tas pats.
    public static func shiftMonth(_ month: String, by n: Int) -> String {
        let parts = month.split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]), (1...12).contains(m) else { return month }
        let index = y * 12 + (m - 1) + n
        let year = Int((Double(index) / 12).rounded(.down))
        return String(format: "%04d-%02d", year, index - year * 12 + 1)
    }

    /// Failo dydis: „512 KB“, „1.4 MB“.
    public static func fileSize(_ bytes: Int) -> String {
        if bytes >= 1024 * 1024 { return String(format: "%.1f MB", Double(bytes) / 1024 / 1024) }
        return "\(max(1, Int((Double(bytes) / 1024).rounded()))) KB"
    }

    /// Lietuviška daugiskaita: 1 dokumentas, 2 dokumentai, 10 dokumentų.
    public static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let tens = abs(n) % 100
        let last = abs(n) % 10
        if tens >= 10 && tens <= 20 { return many }
        if last == 1 { return one }
        if last == 0 { return many }
        return few
    }

    /// `#26478b` → 0x26478B; kita forma — `nil`.
    public static func hexColor(_ text: String?) -> UInt32? {
        guard let text else { return nil }
        let hex = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard hex.count == 6 else { return nil }
        return UInt32(hex, radix: 16)
    }
}

/// Neveikimo riba ir programėlėje: serveris sesiją baigia po `idleMinutes` be užklausų, o ekrane duomenys liktų
/// iki kito paspaudimo. Skaičiuojama nuo paskutinio atsakymo — be patikros užklausos (ji pati pratęstų sesiją).
public struct ManoIdleClock: Sendable, Equatable {
    public private(set) var last: Date?
    public private(set) var limit: TimeInterval = 0

    public init() {}

    public mutating func start(minutes: Int, now: Date = Date()) {
        limit = TimeInterval(max(0, minutes) * 60)
        last = now
    }

    public mutating func stop() {
        limit = 0
        last = nil
    }

    public mutating func touch(now: Date = Date()) {
        last = now
    }

    public func over(now: Date = Date()) -> Bool {
        guard limit > 0, let last else { return false }
        return now.timeIntervalSince(last) >= limit
    }
}
