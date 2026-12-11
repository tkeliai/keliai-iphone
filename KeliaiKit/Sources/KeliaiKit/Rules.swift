import Foundation

/// Taisyklės, kurias klientas privalo laikytis taip pat kaip veb versija (`@keliai/shared`, docs/05).
public enum Rules {
    /// Žmogaus valandų riba per dieną visuose objektuose (`maxDayMinutes`).
    public static let maxDayMinutes = 840
    /// Mašinos riba per dieną (`maxMachineDayMinutes`).
    public static let maxMachineDayMinutes = 1440

    /// Įrašas pateiktas ar patvirtintas — keisti negalima.
    public static func isLocked(_ status: String?) -> Bool {
        guard let status else { return false }
        return status != "DRAFT" && status != "RETURNED"
    }

    /// `"07:30"` → 450.
    public static func toMinute(_ time: String) -> Int {
        let p = time.split(separator: ":")
        guard p.count >= 2, let h = Int(p[0]), let m = Int(p[1].prefix(2)) else { return 0 }
        return h * 60 + m
    }

    /// 450 → `"07:30"`.
    public static func fromMinute(_ minute: Int) -> String {
        let m = ((minute % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    /// Trukmė nuo pradžios iki pabaigos; pabaiga ne vėlesnė už pradžią — kita para.
    public static func spanMinutes(_ start: Int, _ end: Int) -> Int {
        end > start ? end - start : end + 1440 - start
    }

    /// Suapvalinta iki 5 min. paros ribose.
    public static func round5(_ minute: Int) -> Int {
        Int((Double(minute) / 5).rounded()) * 5 % 1440
    }

    /// Numatytasis objektas: mano su sąmata → mano → su sąmata → daugiausia įrašų (`DayProvider`).
    public static func defaultSite(_ sites: [Site]) -> Site? {
        sites.max { a, b in
            func key(_ s: Site) -> (Int, Int, Int, Int) {
                ((s.mine && s.hasEstimate) ? 1 : 0, s.mine ? 1 : 0, s.hasEstimate ? 1 : 0, s.entries)
            }
            return key(a) < key(b)
        }
    }

    /// Objektų sąrašo filtras „Mano / Vykdomi / Visi" ir rikiavimas (daugiau įrašų → kodas).
    public static func filterSites(_ sites: [Site], filter: String) -> [Site] {
        sites.filter { s in
            switch filter {
            case "mano": s.mine
            case "vykdomi": s.status == "ACTIVE" && s.hasEstimate
            default: true
            }
        }
        .sorted { a, b in a.entries != b.entries ? a.entries > b.entries : a.code < b.code }
    }

    /// Pasisveikinimas pagal telefono valandą.
    public static func greeting(hour: Int) -> String {
        hour < 11 ? "Labas rytas" : hour < 18 ? "Laba diena" : "Labas vakaras"
    }

    /// Dažniausias brigados darbo laikas (numatytasis „Laikas visiems").
    public static func commonTime(_ people: [FieldPerson]) -> FieldPerson? {
        let timed = people.filter { $0.startTime != nil && $0.endTime != nil && $0.minutes > 0 }
        var counts: [String: Int] = [:]
        for p in timed { counts["\(p.startTime!)–\(p.endTime!)", default: 0] += 1 }
        return timed.max { a, b in
            counts["\(a.startTime!)–\(a.endTime!)"]! < counts["\(b.startTime!)–\(b.endTime!)"]!
        }
    }

    /// „Kaip vakar": kam įrašyti vakarykštes valandas (nėra šiandien, buvo vakar, galima keisti).
    public static func copyCandidates(_ people: [FieldPerson], oneSitePerDay: Bool) -> [FieldPerson] {
        people.filter { p in
            !p.isSelf && p.minutes == 0 && p.previousMinutes > 0 && !p.isLocked
                && !(oneSitePerDay && !p.elsewhere.isEmpty)
                && p.previousMinutes + p.elsewhereMinutes <= maxDayMinutes
        }
    }

    /// „Visiems": kam įrašyti tas pačias valandas.
    public static func setAllCandidates(_ people: [FieldPerson], minutes: Int, oneSitePerDay: Bool) -> [FieldPerson] {
        people.filter { p in
            !p.isSelf && !p.isLocked && !(oneSitePerDay && !p.elsewhere.isEmpty)
                && minutes + p.elsewhereMinutes <= maxDayMinutes
        }
    }

    /// Kiek dar trūksta atsiliekančiam darbui (planuota iki šiol − atlikta iki šiol).
    public static func missing(_ w: FieldWork) -> Double {
        round4(max(0, w.plannedToDateQty - w.doneToDateQty))
    }

    /// „Likutis": kiek liko pagal sąmatą, neskaičiuojant šios dienos.
    public static func rest(_ w: FieldWork) -> Double {
        round4(max(0, w.contractQty - (w.doneTotalQty - w.doneQty)))
    }

    /// ✓ tikslas dienos eilutei: trūkstamas kiekis (iš „Nebaigti"), planas, paskutinis kiekis, arba nėra.
    public static func doneTarget(_ w: FieldWork, behindTarget: Double?) -> Double? {
        if let behindTarget { return behindTarget }
        if w.plannedQty > 0 { return w.plannedQty }
        if w.lastQty > 0 { return w.lastQty }
        return nil
    }

    public static func round4(_ x: Double) -> Double { (x * 10000).rounded() / 10000 }

    /// Lietuviškas skaičius „12,5" / „1 234,5" → 1234.5; neteisingas — `nil`.
    public static func parseNumber(_ text: String) -> Double? {
        let t = text.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00a0}", with: "")
            .replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty, let v = Double(t), v.isFinite else { return nil }
        return v
    }
}

/// Skaičių ir valandų rodymas kaip veb versijoje (lt-LT: kablelis, tarpas tūkstančiams).
public enum Format {
    /// 450 → „7,5", 480 → „8".
    public static func hours(_ minutes: Int) -> String {
        number(Double(minutes) / 60, maxFraction: 1)
    }

    /// Kiekis iki 4 skaitmenų po kablelio (`qty`).
    public static func qty(_ value: Double) -> String { number(value, maxFraction: 4) }

    public static func number(_ value: Double, maxFraction: Int) -> String {
        let scale = pow(10, Double(maxFraction))
        let rounded = (value * scale).rounded() / scale
        let negative = rounded < 0
        let absValue = abs(rounded)
        var whole = Int(absValue)
        var fraction = Int(((absValue - Double(whole)) * scale).rounded())
        if fraction >= Int(scale) {
            whole += 1
            fraction = 0
        }
        var digits = String(whole)
        if whole >= 1000 {
            var grouped = ""
            for (i, ch) in digits.reversed().enumerated() {
                if i > 0, i % 3 == 0 { grouped.append("\u{00a0}") }
                grouped.append(ch)
            }
            digits = String(grouped.reversed())
        }
        var out = (negative ? "−" : "") + digits
        if fraction > 0 {
            var f = String(format: "%0\(maxFraction)d", fraction)
            while f.hasSuffix("0") { f.removeLast() }
            out += "," + f
        }
        return out
    }

    /// Įvedimo laukui: 12.5 → „12,5" (be grupavimo).
    public static func editable(_ value: Double) -> String {
        number(value, maxFraction: 4).replacingOccurrences(of: "\u{00a0}", with: "")
    }

    /// Inicialai avatarui: „Jonas Jonaitis" → „JJ".
    public static func initials(_ name: String) -> String {
        name.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}
