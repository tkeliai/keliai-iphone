import Foundation

/// Įvesto teksto skaičius: tuščia, netinkama arba reikšmė (`parseNum`: `null` / `undefined` / skaičius).
public enum DriverNumber: Equatable, Sendable {
    case empty
    case invalid
    case value(Double)

    public var value: Double? {
        if case let .value(v) = self { return v }
        return nil
    }

    public var isInvalid: Bool { self == .invalid }
}

/// Ranka įvestas laikas: tuščia, netinkama arba „HH:MM" (`parseClock`).
public enum DriverClock: Equatable, Sendable {
    case empty
    case invalid
    case time(String)

    public var time: String? {
        if case let .time(t) = self { return t }
        return nil
    }

    public var isInvalid: Bool { self == .invalid }
}

/// „Kelionės lapo" taisyklės kaip veb versijoje (`@keliai/shared` `driver.ts`, `driver-haul.ts`,
/// `features/waybills/draft.ts`).
public enum DriverRules {
    /// Antraštės `X-Keliai-Lapas` reikšmė (serveris reikalauja ≥ 2).
    public static let lapasVersion = "2"
    /// 409 su šiuo kodu (`lapasUpdateRequired`) — programėlė per sena kelionės lapui.
    public static let updateRequiredCode = "LAPAS_UPDATE_REQUIRED"

    /// Kaip veb: sprendžiama pagal klaidos kodą, ne pagal tekstą.
    public static func isUpdateRequired(_ error: APIError) -> Bool {
        error.status == 409 && error.code == updateRequiredCode
    }

    public static let codeLength = 6
    public static let tripTextMax = 300
    public static let returnNoteMax = 200
    public static let pendingLimit = 200
    public static let atSiteMeters = 300.0
    public static let workdayDefaultStart = 480
    public static let workdayDefaultBreak = 60
    public static let maxDayMinutes = 840
    public static let roundMinutes = 15
    public static let feedbackTextMax = 4000
    public static let feedbackScreenshotMaxBytes = 8 * 1024 * 1024

    public static let fluids = ["oilEngine", "oilHydraulic", "oilTransmission", "grease", "adblue"]
    public static let fluidLabels: [String: String] = [
        "oilEngine": "Variklio alyva (10W40)",
        "oilHydraulic": "Hidraulinė alyva",
        "oilTransmission": "Transmisinė alyva",
        "grease": "Konsistencinis tepalas",
        "adblue": "AdBlue",
    ]
    public static let fluidShort: [String: String] = [
        "oilEngine": "10W40",
        "oilHydraulic": "Hidraul.",
        "oilTransmission": "Transm.",
        "grease": "Konsist.",
        "adblue": "AdBlue",
    ]
    public static let eventLabels: [String: String] = [
        "START": "Pradėjo darbą",
        "ARRIVE": "Atvyko",
        "FUEL": "Pylė kurą",
        "FINISH": "Baigė darbą",
    ]
    public static let placeKindLabels: [String: String] = [
        "BASE": "Bazė",
        "PLANT": "Gamykla",
        "QUARRY": "Karjeras",
        "SUPPLIER": "Tiekėjas",
        "FUEL": "Degalinė",
        "STORE": "Sandėlis",
        "OTHER": "Kita vieta",
    ]
    public static let loadingPlaceKinds = ["PLANT", "QUARRY", "SUPPLIER"]
    public static let timesheetStatus: [String: String] = [
        "DRAFT": "juodraštis, peržiūrės DV",
        "SUBMITTED": "pateikta",
        "APPROVED": "patvirtinta",
        "RETURNED": "grąžinta",
    ]
    public static let distanceLabels: [String: String] = ["KM": "km", "MOTO": "motoval."]
    public static let distanceUnknown = "km / motoval."

    public static func placeKind(_ kind: String) -> String { placeKindLabels[kind] ?? kind }
    public static func distanceLabel(_ unit: String?) -> String { distanceLabels[unit ?? ""] ?? distanceUnknown }

    // MARK: - Skaičiai

    /// Tekstas → skaičius: tarpai šalinami, kablelis — dešimtainis; ne daugiau `decimals` skaitmenų po kablelio.
    public static func parseNum(_ s: String, decimals: Int = 2, max: Double = .infinity) -> DriverNumber {
        var t = s.filter { !$0.isWhitespace }
        if let comma = t.firstIndex(of: ",") { t.replaceSubrange(comma...comma, with: ".") }
        if t.isEmpty { return .empty }
        let parts = t.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, let whole = parts.first, !whole.isEmpty,
              whole.allSatisfy({ $0.isASCII && $0.isNumber }),
              parts.count == 1 || parts[1].allSatisfy({ $0.isASCII && $0.isNumber })
        else { return .invalid }
        let clean = parts.count == 2 && !parts[1].isEmpty ? "\(whole).\(parts[1])" : String(whole)
        guard let n = Double(clean), n.isFinite, n <= max else { return .invalid }
        let p = pow(10, Double(decimals))
        return abs(n * p - (n * p).rounded()) < 1e-6 ? .value(n) : .invalid
    }

    /// Skaitiklio rodmuo (km arba motovalandos): 1 skaitmuo po kablelio.
    public static func reading(_ s: String) -> DriverNumber { parseNum(s, decimals: 1, max: 9_999_999.9) }
    /// Eilutės rida / motovalandos.
    public static func distance(_ s: String) -> DriverNumber { parseNum(s, decimals: 1, max: 99_999.9) }
    /// Litrai.
    public static func litres(_ s: String) -> DriverNumber { parseNum(s, decimals: 2, max: 9_999.99) }

    /// Valandos tekstu („8", „7,5") → minutės (reikšmė — minutėmis).
    public static func parseHours(_ s: String) -> DriverNumber {
        switch parseNum(s, decimals: 2) {
        case .empty: return .empty
        case .invalid: return .invalid
        case let .value(n):
            let m = (n * 60).rounded()
            return m <= 1440 ? .value(m) : .invalid
        }
    }

    /// Minutės iš `parseHours` (`nil` — tuščia ar netinkama).
    public static func minutes(_ s: String) -> Int? { parseHours(s).value.map { Int($0) } }

    /// Skaičius → tekstas įvesties laukui (lietuviškas kablelis).
    public static func text(_ n: Double?) -> String {
        guard let n else { return "" }
        return Format.editable(n)
    }

    /// Minutės → valandos tekstu („7,5").
    public static func hoursText(_ minutes: Int?) -> String {
        guard let minutes else { return "" }
        return text((Double(minutes) / 60 * 100).rounded() / 100)
    }

    /// Rodymui: iki `digits` skaitmenų po kablelio; nėra — „—" (`lt`).
    public static func lt(_ n: Double?, _ digits: Int = 2) -> String {
        guard let n else { return "—" }
        return Format.number(n, maxFraction: digits)
    }

    public static func round1(_ n: Double) -> Double { (n * 10).rounded() / 10 }
    public static func round2(_ n: Double) -> Double { (n * 100).rounded() / 100 }

    /// „7 val. 45 min" / „8 val." / „30 min".
    public static func durationLabel(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        var parts: [String] = []
        if h != 0 { parts.append("\(h) val.") }
        if m != 0 || h == 0 { parts.append("\(m) min") }
        return parts.joined(separator: " ")
    }

    /// Valandos su iki 2 skaitmenų po kablelio (`formatDuration(minutes, 2)`).
    public static func hours2(_ minutes: Int) -> String {
        Format.number(Double(minutes) / 60, maxFraction: 2)
    }

    public static func distanceText(_ n: Double, _ unit: String?) -> String {
        "\(lt(n, 1)) \(distanceLabel(unit))"
    }

    // MARK: - Laikas

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private static let vilnius: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = LocalDate.vilnius
        return cal
    }()

    /// ISO 8601 momentas (`2026-12-11T07:30:00.000Z`, su poslinkiu ar be sekundžių) → `Date`.
    public static func instant(_ text: String) -> Date? {
        let c = Array(text.utf8)
        guard c.count >= 16 else { return nil }
        func num(_ from: Int, _ len: Int) -> Int? {
            guard from + len <= c.count else { return nil }
            var v = 0
            for i in from..<(from + len) {
                guard c[i] >= 48, c[i] <= 57 else { return nil }
                v = v * 10 + Int(c[i] - 48)
            }
            return v
        }
        guard let y = num(0, 4), c[4] == 45, let mo = num(5, 2), c[7] == 45, let d = num(8, 2),
              c[10] == 84 || c[10] == 32, let h = num(11, 2), c[13] == 58, let mi = num(14, 2)
        else { return nil }
        var i = 16
        var s = 0
        var fraction = 0.0
        if i < c.count, c[i] == 58 {
            guard let v = num(i + 1, 2) else { return nil }
            s = v
            i += 3
            if i < c.count, c[i] == 46 {
                i += 1
                var scale = 0.1
                while i < c.count, c[i] >= 48, c[i] <= 57 {
                    fraction += Double(c[i] - 48) * scale
                    scale /= 10
                    i += 1
                }
            }
        }
        var offset = 0
        if i < c.count {
            let sign = c[i]
            if sign == 43 || sign == 45 {
                guard let oh = num(i + 1, 2) else { return nil }
                var om = 0
                var j = i + 3
                if j < c.count, c[j] == 58 { j += 1 }
                if j < c.count {
                    guard let v = num(j, 2) else { return nil }
                    om = v
                }
                offset = (oh * 60 + om) * (sign == 45 ? -1 : 1)
            } else if sign != 90 && sign != 122 {
                return nil
            }
        }
        guard let base = utc.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: s))
        else { return nil }
        return base.addingTimeInterval(fraction - Double(offset * 60))
    }

    /// `Date` → `2026-12-11T07:30:00.000Z`.
    public static func iso(_ date: Date) -> String {
        let ms = Int((date.timeIntervalSince1970 * 1000).rounded())
        let seconds = Int((Double(ms) / 1000).rounded(.down))
        let rest = ms - seconds * 1000
        let c = utc.dateComponents([.year, .month, .day, .hour, .minute, .second],
                                   from: Date(timeIntervalSince1970: Double(seconds)))
        return String(format: "%04d-%02d-%02dT%02d:%02d:%02d.%03dZ", c.year ?? 0, c.month ?? 0, c.day ?? 0,
                      c.hour ?? 0, c.minute ?? 0, c.second ?? 0, rest)
    }

    /// Laikrodžio laikas „HH:MM" Vilniaus laiku (`clockOf`).
    public static func clock(_ date: Date) -> String {
        let c = vilnius.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// `clockOf` ISO tekstui; netinkamas — „—".
    public static func clock(iso text: String?) -> String {
        guard let text, let date = instant(text) else { return "—" }
        return clock(date)
    }

    /// Vilniaus kalendorinė diena `YYYY-MM-DD` (`today(at)`).
    public static func day(_ date: Date) -> String { LocalDate.today(now: date).description }

    /// „2026-12-11 07:30" Vilniaus laiku (`dateTime`).
    public static func dateTime(iso text: String) -> String {
        guard let date = instant(text) else { return text }
        return "\(day(date)) \(clock(date))"
    }

    /// Vilniaus diena ir laikrodžio laikas → momentas (`zonedInstant`). Kaip veb: persukimo naktį
    /// neegzistuojanti valanda paslenkama pirmyn, pasikartojanti (rudenį) — laikoma antrąja.
    public static func zonedInstant(day: String, clock: String) -> Date? {
        guard let d = LocalDate(day) else { return nil }
        let p = clock.split(separator: ":")
        guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]) else { return nil }
        let parts = DateComponents(year: d.year, month: d.month, day: d.day, hour: h, minute: m)
        guard let guess = utc.date(from: parts) else { return nil }
        let zone = LocalDate.vilnius
        let first = guess.addingTimeInterval(-Double(zone.secondsFromGMT(for: guess)))
        // Poslinkis tikrinamas jau pataisytam momentui.
        return guess.addingTimeInterval(-Double(zone.secondsFromGMT(for: first)))
    }

    /// „7" → 07:00, „730" / „7.30" / „7:30" → 07:30 (`parseClock`).
    public static func parseClock(_ text: String) -> DriverClock {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return .empty }
        let digits = t.filter { $0.isASCII && $0.isNumber }
        let separators = t.filter { !($0.isASCII && $0.isNumber) }
        guard separators.count <= 1, separators.allSatisfy({ ":.,  ".contains($0) }) else { return .invalid }
        var hourText = ""
        var minuteText = ""
        if let sep = separators.first, let at = t.firstIndex(of: sep) {
            hourText = String(t[t.startIndex..<at])
            minuteText = String(t[t.index(after: at)...])
            guard minuteText.count == 2 else { return .invalid }
        } else if digits.count <= 2 {
            hourText = digits
        } else {
            hourText = String(digits.dropLast(2))
            minuteText = String(digits.suffix(2))
        }
        guard (1...2).contains(hourText.count), let h = Int(hourText) else { return .invalid }
        let m = minuteText.isEmpty ? 0 : (Int(minuteText) ?? 99)
        guard h < 24, m < 60 else { return .invalid }
        return .time(String(format: "%02d:%02d", h, m))
    }

    /// Dirbta minučių be pertraukos, suapvalinta iki 15 min.; ne daugiau kaip para (`workedMinutes`).
    public static func workedMinutes(from: Date, to: Date, breakMinutes: Double = 0) -> Int {
        let raw = to.timeIntervalSince(from) / 60 - breakMinutes
        let rounded = Int((raw / Double(roundMinutes)).rounded()) * roundMinutes
        return Swift.max(0, Swift.min(1440, rounded))
    }

    /// Darbo laikas iš valandų: pradžia + valandos + pertrauka (`workdayFromMinutes`).
    public static func workdayFromMinutes(_ minutes: Int, start: Int = workdayDefaultStart,
                                          breakMinutes: Int = workdayDefaultBreak) -> (start: Int, end: Int, breakMinutes: Int) {
        let pause = Swift.min(breakMinutes, Swift.max(0, 1440 - minutes))
        return (start, (start + minutes + pause) % 1440, pause)
    }

    /// Dirbta tarp pradžios ir pabaigos be pertraukos (`workdayWorked`).
    public static func workdayWorked(start: Int, end: Int, breakMinutes: Int) -> Int {
        Rules.spanMinutes(start, end) - breakMinutes
    }

    /// Reiso žymos telpa į parą nuo pamainos pradžios (`withinHaulDay`).
    public static func withinHaulDay(start: Date, at: Date = Date()) -> Bool {
        let elapsed = at.timeIntervalSince(start)
        return elapsed >= 0 && elapsed <= 86_400
    }

    // MARK: - Kalendorius

    private static let weekdays = ["Pr", "An", "Tr", "Kt", "Pn", "Št", "Sk"]

    /// `09-28` iš `YYYY-MM-DD`.
    public static func md(_ day: String) -> String { String(day.dropFirst(5).prefix(5)) }

    /// „Pn · 12-11".
    public static func dayShort(_ day: String) -> String {
        guard let d = LocalDate(day) else { return day }
        return "\(weekdays[d.weekdayIndex]) · \(d.short)"
    }

    public static func addDays(_ day: String, _ n: Int) -> String {
        LocalDate(day)?.adding(days: n).description ?? day
    }

    /// Visos mėnesio `YYYY-MM` dienos.
    public static func daysOf(month: String) -> [String] {
        guard let first = LocalDate(month + "-01") else { return [] }
        var out: [String] = []
        var d = first
        while d.month == first.month {
            out.append(d.description)
            d = d.adding(days: 1)
        }
        return out
    }

    /// Mėnuo ± n (`YYYY-MM`).
    public static func shiftMonth(_ month: String, _ n: Int) -> String {
        guard let first = LocalDate(month + "-01") else { return month }
        let index = first.year * 12 + (first.month - 1) + n
        return String(format: "%04d-%02d", index / 12, index % 12 + 1)
    }

    /// Velykų sekmadienis (grigališkasis algoritmas).
    static func easterSunday(_ year: Int) -> LocalDate {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = (h + l - 7 * m + 114) % 31 + 1
        return LocalDate(year: year, month: month, day: day)
    }

    /// Lietuvos švenčių dienos (DK 123 str.) su pavadinimais.
    public static func holidays(_ year: Int) -> [String: String] {
        func firstSunday(_ month: Int) -> String {
            let first = LocalDate(year: year, month: month, day: 1)
            return first.adding(days: (6 - first.weekdayIndex) % 7).description
        }
        func fixed(_ month: Int, _ day: Int) -> String { LocalDate(year: year, month: month, day: day).description }
        let easter = easterSunday(year)
        let list: [(String, String)] = [
            (fixed(1, 1), "Naujieji metai"),
            (fixed(2, 16), "Lietuvos valstybės atkūrimo diena"),
            (fixed(3, 11), "Lietuvos nepriklausomybės atkūrimo diena"),
            (easter.description, "Velykos"),
            (easter.adding(days: 1).description, "Antroji Velykų diena"),
            (fixed(5, 1), "Tarptautinė darbo diena"),
            (firstSunday(5), "Motinos diena"),
            (firstSunday(6), "Tėvo diena"),
            (fixed(6, 24), "Joninės (Rasos)"),
            (fixed(7, 6), "Valstybės (Lietuvos karaliaus Mindaugo karūnavimo) diena"),
            (fixed(8, 15), "Žolinė"),
            (fixed(11, 1), "Visų šventųjų diena"),
            (fixed(11, 2), "Mirusiųjų atminimo (Vėlinių) diena"),
            (fixed(12, 24), "Kūčios"),
            (fixed(12, 25), "Kalėdos"),
            (fixed(12, 26), "Kalėdos"),
        ]
        var names: [String: String] = [:]
        for (date, name) in list {
            if let other = names[date] { names[date] = "\(other), \(name)" } else { names[date] = name }
        }
        return names
    }

    public static func holidayName(_ day: String) -> String? {
        guard let d = LocalDate(day) else { return nil }
        return holidays(d.year)[day]
    }

    /// `work` | `rest` | `holiday`.
    public static func dayKind(_ day: String) -> String {
        guard let d = LocalDate(day) else { return "work" }
        if holidays(d.year)[d.description] != nil { return "holiday" }
        return d.weekdayIndex >= 5 ? "rest" : "work"
    }

    /// Dienos spalva mėnesio vaizde (v71): `ok` / `wait` / `back` / `live` / `gap` / `off` / tuščia.
    public static func dayTone(_ date: String, _ d: DriverSheetDay?) -> String {
        if d?.open == true { return "live" }
        if d?.entries?.contains(where: { $0.returned != nil }) == true { return "back" }
        if let d, d.trips > 0 { return d.confirmed == d.trips ? "ok" : "wait" }
        if dayKind(date) != "work" { return "off" }
        return d == nil ? "gap" : ""
    }

    // MARK: - Eilutės

    /// `site` | `route` | `activity` (`driverTripKind`).
    public static func tripKind(_ t: DriverTrip) -> String {
        if !(t.activityId ?? "").isEmpty { return "activity" }
        return t.site != nil && !(t.isHaul ?? t.hasPlant) ? "site" : "route"
    }

    /// Dienos minutės pagal darbo rūšį (`driverTripMinutesByKind`).
    public static func minutesByKind(_ trips: [DriverTrip], labour: Bool = false) -> [String: Int] {
        var out = ["site": 0, "route": 0, "activity": 0]
        for t in trips { out[tripKind(t), default: 0] += (labour ? t.labourMinutes : t.minutes) ?? 0 }
        return out
    }

    /// Mechanizmo valandos su DV įvestomis (`waybillWorkMinutes`).
    public static func workMinutes(_ trips: [DriverTrip], factMinutes: Int? = nil) -> Int {
        trips.reduce(0) { $0 + ($1.minutes ?? 0) } + (factMinutes ?? 0)
    }

    /// Maršruto „iš" dienos sąraše (v73).
    public static func routeFrom(_ day: DriverDay, _ index: Int) -> String? {
        let t = day.trips[index]
        if t.hasPlant || t.isHaul == true { return t.text.isEmpty ? nil : t.text }
        if let prev = day.trips[..<index].last(where: { ($0.activityId ?? "").isEmpty }) { return prev.place }
        return day.startPlace
    }

    /// Ridos sumos pagal vienetą (`waybillDistanceSums`): `KM`, `MOTO`, `unknown`.
    public static func distanceSums(_ rows: [(distance: Double?, unit: String?)]) -> [(unit: String, total: Double)] {
        var out: [(unit: String, total: Double)] = []
        for unit in ["KM", "MOTO", "unknown"] {
            let values = rows.filter { $0.distance != nil && ($0.unit ?? "unknown") == unit }
            if !values.isEmpty {
                out.append((unit, round2(values.reduce(0) { $0 + ($1.distance ?? 0) })))
            }
        }
        return out
    }

    /// „12,5 km · 3 motoval." (`monthMeterText`).
    public static func meterText(distance: Double?, motoHours: Double?) -> String {
        var parts: [String] = []
        if let distance { parts.append(distanceText(distance, "KM")) }
        if let motoHours { parts.append(distanceText(motoHours, "MOTO")) }
        return parts.joined(separator: " · ")
    }

    static func deliveryWord(_ count: Int) -> String {
        let n10 = count % 10
        let n100 = count % 100
        if n10 == 1 && n100 != 11 { return "pristatymas" }
        if n10 >= 2 && !(11...19).contains(n100) { return "pristatymai" }
        return "pristatymų"
    }

    /// Žiniaraščio vieta mėnesio įraše ir spaudinyje (`tripPlace`).
    public static func tripPlace(site: DriverSiteRef?, siteName: String? = nil, text: String, haulPlantKey: String?,
                                 haulCount: Int?) -> String {
        let siteText = site.map { "\($0.code) · \(siteName ?? $0.name)" } ?? ""
        guard let plant = haulPlantKey, !plant.isEmpty else {
            return [siteText, text].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        let count = haulCount ?? 0
        return "\(text.isEmpty ? plant : text) → \(siteText.isEmpty ? "—" : siteText) · \(count) \(deliveryWord(count))"
    }

    /// „Patvirtinta · Vardas · data" arba „pasirašyta popieriuje" (`confirmedSignature`).
    public static func confirmedSignature(onPaper: Bool?, by: String?, at: String?, change: DriverChange?) -> String {
        var parts: [String] = []
        if onPaper == true {
            parts.append("pasirašyta popieriuje")
        } else {
            parts.append("Patvirtinta")
            if let by, !by.isEmpty { parts.append(by) }
            if let at, !at.isEmpty { parts.append(dateTime(iso: at)) }
        }
        if let change {
            parts.append("Važtaraštis pakeistas po patvirtinimo: \(change.by ?? "nežinomas naudotojas"), \(dateTime(iso: change.at))")
        }
        return parts.joined(separator: " · ")
    }

    /// Eilutės esmė viena eilute laukiančių sąraše: laikas, valandos, rida, valandos rankomis.
    public static func pendingFacts(_ t: DriverTrip) -> [String] {
        var out: [String] = []
        if let s = t.startedAt, let e = t.endedAt { out.append("\(clock(iso: s))–\(clock(iso: e))") }
        if let m = t.minutes { out.append(durationLabel(m)) }
        if let d = t.distance { out.append(distanceText(d, t.distanceUnit)) }
        if let l = t.labourMinutes, l != 0 { out.append("rankomis \(durationLabel(l))") }
        return out
    }

    /// Vieta laukiančių sąraše (`PendingRoute`).
    public static func pendingRoute(_ t: DriverTrip) -> String {
        let site = t.site?.label ?? ""
        if !(t.activityId ?? "").isEmpty { return "Kitas darbas · \(t.text)" }
        guard let plant = t.haulPlantKey, !plant.isEmpty else { return site.isEmpty ? t.text : site }
        return "\(t.text.isEmpty ? plant : t.text) → \(site) · Pristatymai: \(t.haulCount ?? 0)"
    }

    // MARK: - Vieta

    /// Atstumas metrais tarp dviejų taškų (haversine).
    public static func metersBetween(lat1: Double, lng1: Double, lat2: Double, lng2: Double) -> Double {
        let r = 6_371_000.0
        func rad(_ deg: Double) -> Double { deg * .pi / 180 }
        let dLat = rad(lat2 - lat1)
        let dLng = rad(lng2 - lng1)
        let h = pow(sin(dLat / 2), 2) + cos(rad(lat1)) * cos(rad(lat2)) * pow(sin(dLng / 2), 2)
        return 2 * r * asin(Swift.min(1, sqrt(h)))
    }

    /// „350 m" / „1,2 km".
    public static func metersText(_ m: Double) -> String {
        m < 1000 ? "\(Int(m.rounded())) m" : "\(lt(m / 1000, 1)) km"
    }

    /// Pavadinimo raktas (`normalizeHaulPlant` / `placeKey`).
    public static func placeKey(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .lowercased()
    }

    /// „Gamykla" pasirinkimai (v74): pirma vieta, kurioje esate, tada naudotos gamyklos, tada kitos pagal atstumą.
    public static func plantChoices(locations: [DriverLocation], haulPlants: [String], lat: Double?, lng: Double?)
        -> [(name: String, here: Bool)] {
        let loading: [(location: DriverLocation, meters: Double)] = locations
            .filter { loadingPlaceKinds.contains($0.kind) }
            .map { (l: DriverLocation) -> (location: DriverLocation, meters: Double) in
                if let lat, let lng, let a = l.lat, let b = l.lng {
                    return (l, metersBetween(lat1: lat, lng1: lng, lat2: a, lng2: b))
                }
                return (l, Double.infinity)
            }
        var out: [(name: String, here: Bool)] = []
        var seen = Set<String>()
        func add(_ name: String, _ here: Bool = false) {
            if seen.insert(placeKey(name)).inserted { out.append((name, here)) }
        }
        for item in loading where item.meters <= (item.location.radius ?? atSiteMeters) { add(item.location.name, true) }
        for name in haulPlants { add(name) }
        for item in loading.sorted(by: { $0.meters < $1.meters }) { add(item.location.name) }
        return out
    }

    // MARK: - Pradžios patikra

    static func canWorkOnSite(_ activity: DriverActivity?) -> Bool {
        guard let activity else { return false }
        return !(activity.requiresDriving ?? (activity.name == "Pervažiavimas"))
    }

    /// Ar darbui galima rinktis „dirbsiu vietoje" (`canWorkOnSite`).
    public static func stationaryAllowed(_ activity: DriverActivity?) -> Bool { canWorkOnSite(activity) }

    /// Šiandien jau patikrinta (`alreadyChecked`).
    public static func alreadyChecked(day: DriverDay, at: Date = Date()) -> Bool {
        guard self.day(at) == day.date else { return false }
        return day.events.contains { e in
            guard e.checkedByMe == true, let t = instant(e.at) else { return false }
            return t <= at
        }
    }

    /// `startTechOk`: `.blocked` — pradėti negalima, `.none` — darbas vietoje, `.ok` — patikrinta.
    public enum TechCheck: Equatable, Sendable {
        case blocked
        case none
        case ok
    }

    /// `choice`: `unchecked` | `roadworthy` | `stationary`.
    public static func startTechOk(activity: DriverActivity?, choice: String) -> TechCheck {
        if choice == "roadworthy" { return .ok }
        if canWorkOnSite(activity) && choice == "stationary" { return .none }
        return .blocked
    }

    // MARK: - Reisai

    public static let haulWorkPhases = ["TO_PLANT", "WAIT_LOAD", "LOADING", "TO_SITE", "WAIT_UNLOAD", "UNLOADING"]
    public static let haulNextAction: [String: String] = [
        "TO_PLANT": "ARRIVE_PLANT",
        "WAIT_LOAD": "START_LOAD",
        "LOADING": "LOADED",
        "TO_SITE": "ARRIVE_SITE",
        "WAIT_UNLOAD": "START_UNLOAD",
        "UNLOADING": "UNLOADED",
        "BREAK": "RESUME",
    ]
    public static let haulQuickAction: [String: String] = ["TO_PLANT": "LOAD_NOW", "TO_SITE": "UNLOAD_NOW"]
    public static let haulSkipAction: [String: String] = [
        "TO_PLANT": "SKIP_TO_PLANT",
        "WAIT_LOAD": "SKIP_WAIT_LOAD",
        "LOADING": "SKIP_LOADING",
        "TO_SITE": "SKIP_TO_SITE",
        "WAIT_UNLOAD": "SKIP_WAIT_UNLOAD",
        "UNLOADING": "SKIP_UNLOADING",
    ]
    public static let haulPhaseLabels: [String: String] = [
        "TO_PLANT": "Važiuoju į gamyklą",
        "WAIT_LOAD": "Laukiu gamykloje",
        "LOADING": "Kraunu",
        "TO_SITE": "Vežu krovinį į objektą",
        "WAIT_UNLOAD": "Laukiu prie klotuvo",
        "UNLOADING": "Iškraunu",
        "BREAK": "Pertrauka",
        "DONE": "Reisai baigti",
        "UNKNOWN": "Nežinoma",
    ]
    public static let haulActionLabels: [String: String] = [
        "START_TO_PLANT": "Važiuoju į gamyklą",
        "ARRIVE_PLANT": "Atvykau į gamyklą",
        "START_LOAD": "Pradėjau krauti",
        "LOADED": "Pakroviau · važiuoju į objektą",
        "ARRIVE_SITE": "Atvykau prie klotuvo",
        "START_UNLOAD": "Pradėjau iškrauti",
        "UNLOADED": "Iškroviau · grįžtu",
        "UNLOADED_STAY": "Iškroviau · lieku",
        "LOAD_NOW": "Kraunu iškart",
        "UNLOAD_NOW": "Iškraunu iškart",
        "PAUSE": "Pertrauka",
        "RESUME": "Tęsti",
        "FINISH": "Baigti darbą",
        "CORRECT_TIME": "Taisyti laiką",
        "SKIP_TO_PLANT": "Praleidau žingsnį · važiuoju į gamyklą",
        "SKIP_WAIT_LOAD": "Praleidau žingsnį · laukiu gamykloje",
        "SKIP_LOADING": "Praleidau žingsnį · kraunu",
        "SKIP_TO_SITE": "Praleidau žingsnį · vežu krovinį",
        "SKIP_WAIT_UNLOAD": "Praleidau žingsnį · laukiu prie klotuvo",
        "SKIP_UNLOADING": "Praleidau žingsnį · iškraunu",
    ]

    public static func haulPhaseLabel(_ phase: String) -> String { haulPhaseLabels[phase] ?? phase }
    public static func haulActionLabel(_ action: String) -> String { haulActionLabels[action] ?? action }

    /// Išvykimas į objektą ar gamyklą, taip pat po pertraukos ar praleisto žingsnio (`haulStartsDriving`).
    public static func haulStartsDriving(_ action: String, intervals: [DriverHaulInterval]) -> Bool {
        if action == "RESUME" {
            let previous = intervals.last(where: { $0.phase != "BREAK" })?.phase
            return previous == "TO_PLANT" || previous == "TO_SITE"
        }
        return ["LOADED", "UNLOADED", "SKIP_TO_PLANT", "SKIP_TO_SITE"].contains(action)
    }

    /// Visų pamainos segmentų eilės ir tebesitęsiantis laukimas — „0:45" (`haulWaitLabel`).
    public static func haulWaitLabel(_ h: DriverHaul, now: Date = Date()) -> String {
        let seconds = h.totals.seconds
        let waiting = h.phase == "WAIT_LOAD" || h.phase == "WAIT_UNLOAD"
        let asOf = instant(h.intervals.last?.to ?? h.phaseAt) ?? now
        let started = instant(h.shiftStartedAt ?? h.intervals.first?.from ?? h.phaseAt) ?? now
        let until = Swift.min(now, started.addingTimeInterval(86_400))
        let elapsed = waiting ? Swift.max(0, until.timeIntervalSince(asOf)) : 0
        let total = (seconds["WAIT_LOAD"] ?? 0) + (seconds["WAIT_UNLOAD"] ?? 0) + elapsed
        let minutes = Int((total / 60).rounded(.down))
        return "\(minutes / 60):\(String(format: "%02d", minutes % 60))"
    }

    /// Pažymėtos pertraukos trukmė minutėmis iki `until`; `nil` — pertrauka nežymėta (`haulMarkedBreakMinutes`).
    public static func haulMarkedBreakMinutes(_ marks: [DriverHaulMark], until: Date = Date()) -> Double? {
        guard marks.contains(where: { $0.action == "PAUSE" }) else { return nil }
        // Laiko taisymai pritaikomi taisomai žymai; likusios — iš eilės.
        var steps: [(id: String, action: String, at: Date)] = []
        for m in marks {
            guard let at = instant(m.at) else { continue }
            if m.action == "CORRECT_TIME" {
                if let i = steps.lastIndex(where: { $0.id == m.targetMarkId }) { steps[i].at = at }
            } else {
                steps.append((m.id, m.action, at))
            }
        }
        guard let first = steps.first else { return nil }
        var total = 0.0
        var pausedAt: Date?
        var finished = false
        for step in steps.dropFirst() {
            if let from = pausedAt {
                total += Swift.max(0, step.at.timeIntervalSince(from))
                pausedAt = nil
            }
            if step.action == "PAUSE" { pausedAt = step.at }
            if step.action == "FINISH" { finished = true }
        }
        if let from = pausedAt, !finished {
            let end = Swift.min(until, first.at.addingTimeInterval(86_400))
            if end > from { total += end.timeIntervalSince(from) }
        }
        return total / 60
    }

    /// Numatyta pietų pertrauka baigiant: 1 val., jei dirbta ilgiau nei 5 val. (v76).
    public static func autoLunch(since: Date?, end: Date) -> Int {
        guard let since else { return 0 }
        return end.timeIntervalSince(since) > 5 * 3600 ? workdayDefaultBreak : 0
    }

    public static func tonnesLabel(_ tonnes: Double?) -> String {
        guard let tonnes else { return "—" }
        return "\(Format.qty(tonnes)) t"
    }

    /// „Važtaraštis Nr. … · 07:30 · 12 t · iš … į …" (`documentLabel`).
    public static func documentLabel(_ doc: DriverHaulDocument, day: String) -> String {
        let date = String(doc.dispatchLocal.prefix(10))
        let time = String(doc.dispatchLocal.dropFirst(11).prefix(5))
        let when = date == day ? time : "\(md(date)) \(time)"
        let from = (doc.loadAddress ?? "").isEmpty ? "—" : doc.loadAddress!
        let to = (doc.unloadAddress ?? "").isEmpty ? "—" : doc.unloadAddress!
        return "Važtaraštis Nr. \(doc.docNo) · \(when) · \(tonnesLabel(doc.tonnes)) · iš \(from) į \(to)"
    }
}

// MARK: - Vieta ir formos eilutės

/// Pasirinkta vieta eilutei ar įvykiui: objektas, vieta tekstu arba kitas darbas (`Place`).
public struct DriverPlace: Equatable, Sendable {
    public var siteId: String?
    public var activityId: String?
    /// `nil` — darbo aprašymo nereikia; tekstas (ir tuščias) — privalomas aprašymas.
    public var activityDetail: String?
    public var activityName: String?
    public var label: String
    public var text: String

    public init(siteId: String? = nil, activityId: String? = nil, activityDetail: String? = nil,
                activityName: String? = nil, label: String, text: String) {
        self.siteId = siteId
        self.activityId = activityId
        self.activityDetail = activityDetail
        self.activityName = activityName
        self.label = label
        self.text = text
    }

    /// `sitePlace`.
    public static func site(_ s: DriverSiteRef) -> DriverPlace {
        DriverPlace(siteId: s.id, label: s.label, text: "")
    }

    /// Vieta ar maršrutas tekstu.
    public static func free(_ text: String) -> DriverPlace {
        DriverPlace(label: text, text: text)
    }

    /// Kitas darbas (`ActivityChoices.pick`).
    public static func activity(_ a: DriverActivity, detail: String = "") -> DriverPlace {
        DriverPlace(activityId: a.id, activityDetail: a.requiresText ? detail : nil, activityName: a.name,
                    label: detail.isEmpty ? a.name : "\(a.name): \(detail)", text: detail)
    }

    /// `savedPlace`: iš išsaugotos eilutės.
    public static func saved(site: DriverSiteRef?, activityId: String?, activityDetail: String?, text: String)
        -> DriverPlace {
        var name: String?
        if let detail = activityDetail, !detail.isEmpty, text.hasSuffix(": " + detail) {
            name = String(text.dropLast(detail.count + 2))
        }
        return DriverPlace(siteId: site?.id, activityId: activityId, activityDetail: activityDetail,
                           activityName: name, label: site?.label ?? text, text: activityDetail ?? text)
    }

    public static func saved(_ t: DriverTrip) -> DriverPlace {
        saved(site: t.site, activityId: t.activityId, activityDetail: t.activityDetail, text: t.text)
    }

    public var isActivity: Bool { !(activityId ?? "").isEmpty }

    /// Pavadinimas: darbo rūšis (su aprašymu) arba vieta (`placeTitle`).
    public var title: String {
        guard let activityName else { return label }
        let detail = (activityDetail ?? "").trimmingCharacters(in: .whitespaces)
        return detail.isEmpty ? activityName : "\(activityName): \(detail)"
    }
}

/// Dienos formos eilutė (`Row`): skaičiai — tekstu, kaip įvesta.
public struct DriverRow: Equatable, Sendable, Identifiable {
    public var key: String
    /// Esamos eilutės id (`nil` — nauja).
    public var tripId: String?
    public var place: DriverPlace?
    public var hours: String
    public var distance: String
    public var distanceUnit: String?
    /// Skaitiklio parodymas grįžus.
    public var end: String
    public var labour: String
    public var locked: Bool
    public var confirmed: Bool
    public var haul: Bool
    public var returned: String?

    public var id: String { key }

    public init(key: String, tripId: String? = nil, place: DriverPlace? = nil, hours: String = "",
                distance: String = "", distanceUnit: String? = nil, end: String = "", labour: String = "",
                locked: Bool = false, confirmed: Bool = false, haul: Bool = false, returned: String? = nil) {
        self.key = key
        self.tripId = tripId
        self.place = place
        self.hours = hours
        self.distance = distance
        self.distanceUnit = distanceUnit
        self.end = end
        self.labour = labour
        self.locked = locked
        self.confirmed = confirmed
        self.haul = haul
        self.returned = returned
    }

    /// `rowOf`: iš išsaugotos eilutės.
    public init(trip t: DriverTrip, lockConfirmed: Bool) {
        self.init(key: t.id, tripId: t.id, place: DriverPlace.saved(t), hours: DriverRules.hoursText(t.minutes),
                  distance: DriverRules.text(t.distance), distanceUnit: t.distanceUnit, end: "",
                  labour: DriverRules.hoursText(t.labourMinutes), locked: t.confirmed && lockConfirmed,
                  confirmed: t.confirmed, haul: t.hasPlant, returned: t.returned?.note)
    }

    /// Parodymo keisti negalima: patvirtinta arba reisų eilutė (`fixedRow`).
    public var fixed: Bool { locked || haul }
}

/// Eilutės vieta parodymų grandinėje (`Link`).
public struct DriverLink: Equatable, Sendable {
    public let start: Double?
    public let end: DriverNumber
    public let low: Bool
    public let diff: Double?
}

public extension DriverRules {
    /// Eilučių grandinė: kiekvienos pradžia — ankstesnės pabaiga (`chainOf`).
    static func chain(_ rows: [DriverRow], first: Double?) -> (links: [DriverLink], dayEnd: Double?) {
        var at = first
        var links: [DriverLink] = []
        for r in rows {
            let start = at
            let end = reading(r.end)
            var low = false
            var diff: Double?
            if let e = end.value, let s = start {
                low = e < s
                if !low { diff = round1(e - s) }
            }
            if let e = end.value, !low { at = e }
            links.append(DriverLink(start: start, end: end, low: low, diff: diff))
        }
        let known = links.contains { $0.end.value != nil }
        return (links, at != nil && known ? at : nil)
    }

    /// Eilutė su klaida (`rowBad`).
    static func rowBad(_ r: DriverRow, _ c: DriverLink) -> Bool {
        guard let place = r.place else { return true }
        if let detail = place.activityDetail, detail.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        return parseHours(r.hours).isInvalid || c.end.isInvalid || c.low
    }

    /// Maršruto „iš" formoje (`rowFrom`).
    static func rowFrom(_ rows: [DriverRow], _ index: Int, trips: [DriverTrip], startPlace: String?) -> String? {
        guard rows.indices.contains(index) else { return startPlace }
        let r = rows[index]
        if r.haul, let text = trips.first(where: { $0.id == r.tripId })?.text, !text.isEmpty { return text }
        if let prev = rows[..<index].last(where: { $0.place != nil && !$0.place!.isActivity })?.place {
            return prev.label
        }
        return startPlace
    }

    /// Pradinės formos eilutės su apskaičiuotais „grįžus" parodymais (kaip `FormTab` pradžioje).
    static func initialRows(day: DriverDay, lockConfirmed: Bool, primaryOdo: Bool) -> [DriverRow] {
        var rows = day.trips.filter { !$0.open }.map { DriverRow(trip: $0, lockConfirmed: lockConfirmed) }
        let last = primaryOdo ? day.lastOdo : day.lastHours
        let dayReading = primaryOdo ? day.day?.odo : day.day?.hours
        var sum: Double? = 0
        for r in rows {
            if let s = sum, !r.distance.trimmingCharacters(in: .whitespaces).isEmpty, let d = distance(r.distance).value {
                sum = s + d
            } else {
                sum = nil
            }
        }
        var at: Double? = last
        if at == nil, let dayReading, let sum, !rows.isEmpty { at = round1(dayReading - sum) }
        for i in rows.indices {
            let d = distance(rows[i].distance).value
            let end: Double? = i == rows.count - 1 ? dayReading : nil
            var known = end
            if known == nil, let a = at, let d { known = round1(a + d) }
            if let k = known, at == nil || k >= at! {
                rows[i].end = text(k)
                at = k
            }
        }
        return rows
    }
}

// MARK: - Darbo diena formoje

/// Žmogaus darbo dienos juodraštis (v76): valandos, pradžia, pabaiga, pietūs (`useWorkday`).
public struct DriverWorkdayDraft: Equatable, Sendable {
    public struct Values: Equatable, Sendable {
        public var hours: String
        public var start: String
        public var end: String
        public var pause: Int
    }

    /// Dienos minutės: nėra, netinkama arba reikšmė.
    public enum Minutes: Equatable, Sendable {
        case none
        case invalid
        case value(Int)
    }

    public private(set) var initial: Values
    public var values: Values
    /// Įrašyta be laiko (iki v76) — išsaugant laikas papildomas.
    public let legacy: Bool

    static func fromHours(_ minutes: Int, start: Int, pause: Int) -> Values {
        let t = DriverRules.workdayFromMinutes(minutes, start: start, breakMinutes: pause)
        return Values(hours: DriverRules.hoursText(minutes), start: Rules.fromMinute(t.start),
                      end: Rules.fromMinute(t.end), pause: t.breakMinutes)
    }

    public init(_ workday: DriverWorkday?) {
        let empty = Values(hours: "", start: "", end: "", pause: DriverRules.workdayDefaultBreak)
        var v = empty
        if let w = workday {
            let minutes = w.minutes ?? (w.rowsMinutes != 0 ? w.rowsMinutes : nil)
            if let s = w.startTime, let e = w.endTime, !s.isEmpty, !e.isEmpty {
                v = Values(hours: DriverRules.hoursText(minutes), start: s, end: e,
                           pause: w.breakMinutes ?? DriverRules.workdayDefaultBreak)
            } else if let minutes, minutes != 0 {
                v = Self.fromHours(minutes, start: DriverRules.workdayDefaultStart,
                                   pause: DriverRules.workdayDefaultBreak)
            }
        }
        initial = v
        values = v
        legacy = workday != nil && workday?.minutes != nil && (workday?.startTime ?? "").isEmpty
    }

    var startClock: DriverClock { DriverRules.parseClock(values.start) }
    var endClock: DriverClock { DriverRules.parseClock(values.end) }

    public var startBad: Bool { !values.start.trimmingCharacters(in: .whitespaces).isEmpty && startClock.time == nil }
    public var endBad: Bool { !values.end.trimmingCharacters(in: .whitespaces).isEmpty && endClock.time == nil }

    /// „0" valandų — kaip tuščia (dienos nėra).
    public var blank: Bool {
        let h = values.hours.trimmingCharacters(in: .whitespaces)
        return (h.isEmpty || DriverRules.parseHours(values.hours) == .value(0))
            && values.start.trimmingCharacters(in: .whitespaces).isEmpty
            && values.end.trimmingCharacters(in: .whitespaces).isEmpty
    }

    public var minutes: Minutes {
        if blank { return .none }
        guard let s = startClock.time, let e = endClock.time else { return .invalid }
        return .value(DriverRules.workdayWorked(start: Rules.toMinute(s), end: Rules.toMinute(e),
                                                breakMinutes: values.pause))
    }

    public var bad: Bool {
        if DriverRules.parseHours(values.hours).isInvalid { return true }
        switch minutes {
        case .none: return false
        case .invalid: return true
        case let .value(m): return m < 1 || m > DriverRules.maxDayMinutes
        }
    }

    public var changed: Bool { legacy || values != initial }

    /// Pasikeitė pradžia, pabaiga ar pertrauka — valandos perskaičiuojamos.
    mutating func recalculate() {
        guard let s = startClock.time, let e = endClock.time else { return }
        let worked = DriverRules.workdayWorked(start: Rules.toMinute(s), end: Rules.toMinute(e),
                                               breakMinutes: values.pause)
        values.hours = worked > 0 ? DriverRules.hoursText(worked) : ""
    }

    public mutating func setStart(_ text: String) {
        values.start = text
        recalculate()
    }

    public mutating func setEnd(_ text: String) {
        values.end = text
        recalculate()
    }

    public mutating func setPause(_ minutes: Int) {
        values.pause = minutes
        recalculate()
    }

    /// Įrašytos valandos: laikas skaičiuojamas nuo pradžios (numatyta 08:00).
    public mutating func setHours(_ text: String) {
        let parsed = DriverRules.parseHours(text)
        if text.trimmingCharacters(in: .whitespaces).isEmpty || parsed == .value(0) {
            values.hours = text
            values.start = ""
            values.end = ""
        } else if let m = parsed.value {
            let start = startClock.time.map(Rules.toMinute) ?? DriverRules.workdayDefaultStart
            values = Self.fromHours(Int(m), start: start, pause: values.pause)
            values.hours = text
        } else {
            values.hours = text
        }
    }

    /// „Kaip …" kopijos valandos, jei diena dar tuščia.
    public mutating func fillHours(_ minutes: Int) {
        if blank && minutes > 0 {
            values = Self.fromHours(Swift.min(minutes, DriverRules.maxDayMinutes),
                                    start: DriverRules.workdayDefaultStart, pause: values.pause)
        }
    }

    /// Pertraukos pasirinkimai: 0 / 30 / 60 ir dabartinė, jei kita.
    public var pauses: [Int] {
        var list = [0, 30, 60]
        if !list.contains(values.pause) { list.append(values.pause) }
        return list
    }

    public static func pauseLabel(_ minutes: Int) -> String {
        switch minutes {
        case 0: "Nebuvo"
        case 30: "30 min"
        case 60: "1 val."
        default: DriverRules.durationLabel(minutes)
        }
    }

    public var summary: String {
        if blank { return "Įrašykite valandas arba darbo pradžią ir pabaigą." }
        guard let s = startClock.time, let e = endClock.time else {
            return "Nurodykite darbo pradžią ir pabaigą (pvz. 08:00 ir 17:00)."
        }
        let span = Rules.spanMinutes(Rules.toMinute(s), Rules.toMinute(e))
        let night = Rules.toMinute(e) <= Rules.toMinute(s) ? " (kitą parą)" : ""
        guard case let .value(m) = minutes else { return "" }
        if m < 1 {
            return "Nuo \(s) iki \(e) tik \(DriverRules.durationLabel(span)) — pertrauka ne ilgesnė už darbo laiką."
        }
        if m > DriverRules.maxDayMinutes {
            return "\(s)–\(e)\(night): daugiau nei 14 val. per dieną negalima."
        }
        let pause = values.pause != 0 ? ", be \(DriverRules.durationLabel(values.pause)) pietų" : ""
        return "\(s)–\(e)\(night)\(pause) = \(DriverRules.durationLabel(m))"
    }

    /// Ką siųsti išsaugant (`nil` — nieko): `expected` — ką forma matė; `fill` — kopijos valandos tuščiai dienai.
    public func request(expected: Int?, fill: Int = 0) -> DriverWorkdayInput? {
        if blank && fill > 0 {
            let m = Swift.min(fill, DriverRules.maxDayMinutes)
            let t = Self.fromHours(m, start: DriverRules.workdayDefaultStart, pause: values.pause)
            return DriverWorkdayInput(minutes: m, expected: expected, startTime: t.start, endTime: t.end,
                                      breakMinutes: t.pause)
        }
        guard changed else { return nil }
        var m: Int?
        if case let .value(v) = minutes { m = v }
        let has = (m ?? 0) != 0
        return DriverWorkdayInput(minutes: m, expected: expected, startTime: has ? startClock.time : nil,
                                  endTime: has ? endClock.time : nil, breakMinutes: has ? values.pause : nil)
    }
}
