import Foundation

/// Spausdinama kelionės lapo forma MS-2 (v80) kaip HTML: pirmas puslapis — dienos, kuras, rodmenys,
/// tepalai ir suvestinė, antras — žiniaraštis. Tas pats turinys kaip veb `WaybillPrint`, tik be ilgų
/// tekstų trumpinimo (lentelė juos perkelia į kitą eilutę).
public enum DriverPrint {
    private static let monthNames = [
        "Sausis", "Vasaris", "Kovas", "Balandis", "Gegužė", "Birželis", "Liepa", "Rugpjūtis", "Rugsėjis",
        "Spalis", "Lapkritis", "Gruodis",
    ]

    static func esc(_ s: String?) -> String {
        (s ?? "")
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    /// Rodmuo ar likutis: nežinomas — tuščia, įvestas nulis — „0".
    static func h(_ n: Double?, _ digits: Int = 2) -> String {
        guard let n else { return "" }
        return DriverRules.lt(n, digits)
    }

    /// Kiekis: nėra ar nulis — tuščia.
    static func v(_ n: Double?, _ digits: Int = 2) -> String {
        guard let n, n != 0 else { return "" }
        return DriverRules.lt(n, digits)
    }

    static func sumHours(_ minutes: [Int?]) -> String {
        let total = minutes.reduce(0) { $0 + ($1 ?? 0) }
        return total != 0 ? DriverRules.hours2(total) : ""
    }

    static func shortSite(_ s: String) -> String {
        s.count > 48 ? s.prefix(47).trimmingCharacters(in: .whitespaces) + "…" : s
    }

    /// Eilutės žyma (`tripSignature`).
    static func signature(_ t: DriverWaybillTrip) -> String {
        if t.confirmed {
            return DriverRules.confirmedSignature(onPaper: t.confirmedOnPaper, by: t.confirmedBy, at: t.confirmedAt,
                                                  change: t.documentChange)
        }
        if t.returnedAt != nil { return "Grąžinta taisyti" }
        return t.startedAt != nil && t.endedAt == nil ? "Vyksta" : "Laukia patvirtinimo"
    }

    struct Row {
        let date: String
        let text: String
        let minutes: Int?
        let distance: Double?
        let unit: String?
        let labour: Int?
        let manager: String
        let mark: String
    }

    /// Žiniaraščio eilutės: lapo eilutės ir DV sistemoje įvestos valandos, kurių lapo eilutės nepadengia.
    static func rows(_ w: DriverWaybill, manyPlates: Bool) -> [Row] {
        var out: [Row] = w.trips.map { t in
            var text = DriverRules.tripPlace(site: t.site, siteName: t.site.map { shortSite($0.name) }, text: t.text,
                                             haulPlantKey: t.haulPlantKey, haulCount: t.haulCount)
            if manyPlates, let plate = t.shiftPlate, !plate.isEmpty { text += " · \(plate)" }
            return Row(date: t.date, text: text, minutes: t.minutes, distance: t.distance, unit: t.distanceUnit,
                       labour: t.labourMinutes, manager: t.manager?.name ?? "", mark: signature(t))
        }
        var covered = Set<String>()
        for t in w.trips {
            if let site = t.site, t.minutes != nil { covered.insert("\(t.date)|\(site.id)") }
        }
        for f in w.facts ?? [] where !covered.contains("\(f.date)|\(f.siteId)") {
            out.append(Row(date: f.date, text: "\(f.siteCode) · \(shortSite(f.siteName))", minutes: f.minutes,
                           distance: nil, unit: nil, labour: nil, manager: f.by ?? "", mark: "įvesta sistemoje"))
        }
        // Stabilus rikiavimas pagal datą.
        return out.enumerated().sorted { a, b in
            a.element.date != b.element.date ? a.element.date < b.element.date : a.offset < b.offset
        }.map(\.element)
    }

    private static let css = """
    body { font-family: Arial, Helvetica, sans-serif; font-size: 8pt; color: #000; margin: 0; }
    table { width: 100%; border-collapse: collapse; margin-bottom: 4pt; }
    th, td { border: 0.5pt solid #000; padding: 1.5pt 3pt; text-align: center; vertical-align: middle; }
    th { font-weight: bold; background: #f1f1f1; }
    td.left, th.left { text-align: left; }
    th.company { font-size: 9pt; }
    th.company small { display: block; font-weight: normal; font-size: 7pt; }
    th.off { background: #ddd; }
    p { margin: 3pt 0; }
    .page { page-break-after: always; }
    .sign { margin-top: 14pt; }
    """

    /// Visas HTML dokumentas spausdinimui (A4 gulsčias).
    public static func html(_ w: DriverWaybill) -> String {
        let t = w.totals
        var plates: [String] = []
        for trip in w.trips {
            if let p = trip.shiftPlate, !p.isEmpty, !plates.contains(p) { plates.append(p) }
        }
        let plate = plates.isEmpty ? (w.machine.plate ?? w.machine.code ?? "") : plates.joined(separator: " / ")
        let distances = DriverRules.distanceSums(w.trips.map { (distance: $0.distance, unit: $0.distanceUnit) })
        let unit = distances.count == 1 ? distances[0].unit : "unknown"
        let mixed = distances.count > 1
        var byDate: [String: DriverWaybillDay] = [:]
        for d in w.days { byDate[d.date] = d }
        let list = rows(w, manyPlates: plates.count > 1)
        let totalHours = sumHours(list.map(\.minutes))
        let driver = w.driver?.name ?? w.driverText ?? ""
        let monthIndex = (Int(w.month.dropFirst(5)) ?? 1) - 1
        let monthName = monthNames.indices.contains(monthIndex) ? monthNames[monthIndex] : ""
        let fluids = DriverRules.fluids

        func joined(_ parts: [String], _ separator: String) -> String {
            parts.filter { !$0.isEmpty }.joined(separator: separator)
        }
        func dateCell(_ date: String, dayOnly: Bool) -> String {
            let off = DriverRules.dayKind(date) != "work"
            let text = dayOnly ? String(Int(date.suffix(2)) ?? 0) : date
            let cls = off ? " class=\"off\"" : ""
            return "<th" + cls + ">" + text + "</th>"
        }

        var o = "<!DOCTYPE html><html lang=\"lt\"><head><meta charset=\"utf-8\"><style>\(css)</style></head><body>"

        // Pirmas puslapis: antraštė.
        o += "<div class=\"page\"><table><tr>"
        o += "<th rowspan=\"3\" class=\"company\">\(esc(w.company?.name))"
        if let c = w.company {
            let code = (c.legalCode ?? "").isEmpty ? "" : "Įm. k. " + esc(c.legalCode)
            o += "<small>\(joined([code, esc(c.address)], " · "))</small>"
        }
        o += "</th><th>Markė</th><td>\(esc(w.machine.name))</td><th>Vairuotojas</th><td>\(esc(driver))</td>"
        o += "<th>Forma MS-2</th></tr>"
        o += "<tr><th>Valst. Nr.</th><td>\(esc(plate))</td><th>Metai, mėnuo</th>"
        o += "<td>\(esc(String(w.month.prefix(4)))) \(monthName)</td><th>Kelionės lapo Nr. \(esc(w.no))</th></tr>"
        let startMoto = h(w.hoursStart, 1).isEmpty ? "" : "\(h(w.hoursStart, 1)) mv"
        let endMoto = h(t.hoursEnd, 1).isEmpty ? "" : "\(h(t.hoursEnd, 1)) mv"
        o += "<tr><th>Rodmuo mėn. pradžioje</th><td>\(joined([h(w.odoStart, 1), startMoto], " / "))</td>"
        o += "<th>Rodmuo mėn. pabaigoje</th><td>\(joined([h(t.odoEnd, 1), endMoto], " / "))</td>"
        let fuelStart = h(w.fuelStart).isEmpty ? "____" : h(w.fuelStart)
        let fuelEnd = h(w.fuelEnd).isEmpty ? "____" : h(w.fuelEnd)
        o += "<th>Kuro likutis: pradž. \(fuelStart) · pab. \(fuelEnd)</th></tr></table>"

        // Dienos.
        o += "<table><tr><th rowspan=\"2\">Diena</th><th colspan=\"\(fluids.count)\">Tepalai</th>"
        o += "<th colspan=\"2\">Kuras, l</th><th rowspan=\"2\">Spidometras grįžus, km</th>"
        o += "<th rowspan=\"2\">Motoval. skaitiklis</th><th rowspan=\"2\">Dirbta, val.</th>"
        o += "<th rowspan=\"2\">Vairuotojas</th><th rowspan=\"2\">Pastaba / mechaniko parašas</th></tr><tr>"
        for k in fluids { o += "<th>\(esc(DriverRules.fluidShort[k]))</th>" }
        o += "<th>Iš kolonėlės</th><th>Iš kitur</th></tr>"
        for date in w.dates {
            let d = byDate[date]
            o += "<tr>\(dateCell(date, dayOnly: true))"
            for k in fluids { o += "<td>\(v(d?.fluid(k)))</td>" }
            o += "<td>\(v(d?.fuel))</td><td>\(v(d?.fuelOther))</td><td>\(h(d?.odo, 1))</td><td>\(h(d?.hours, 1))</td>"
            o += "<td>\(sumHours(list.filter { $0.date == date }.map(\.minutes)))</td>"
            o += "<td class=\"left\">\(esc(d?.driver?.name))</td><td class=\"left\">\(esc(d?.note))</td></tr>"
        }
        o += "<tr><th>Viso</th>"
        for k in fluids { o += "<td>\(v(t.fluids?[k]))</td>" }
        o += "<td>\(v(t.fuelOwn))</td><td>\(v(t.fuelOther))</td>"
        let totalKm = t.distance.map { DriverRules.lt($0, 1) + " km" } ?? ""
        let totalMoto = t.motoHours.map { DriverRules.lt($0, 1) + " mv" } ?? ""
        o += "<td>" + totalKm + "</td><td>" + totalMoto + "</td>"
        o += "<td>\(totalHours)</td><td></td><td></td></tr></table>"

        // Suvestinė.
        let runMoto = t.motoHours.map { DriverRules.lt($0, 1) + " motoval." } ?? ""
        let run = joined([totalKm, runMoto], " · ")
        let normKm = w.normKm.map { DriverRules.lt($0) + " l/100 km" } ?? ""
        let normHours = w.normHours.map { DriverRules.lt($0) + " l/motoval." } ?? ""
        let norm = joined([normKm, normHours, esc(w.normNote)], " · ")
        o += "<table><tr><th>Rida per mėn.</th><td>\(run)</td><th>Norma</th><td>\(norm)</td>"
        o += "<th>Sunaudota pagal normą</th><td>\(h(t.normFuel))</td></tr>"
        o += "<tr><th>Mašina techniškai tvarkinga</th><td>Vairuotojas ____________ Mechanikas ____________</td>"
        o += "<th>Kuro gauta</th><td>\(v(t.fuelIn))</td><th>Sunaudota faktiškai</th><td>\(h(t.fuelUsed))</td></tr>"
        let diff = t.diff.map { $0 == 0 ? "0" : DriverRules.lt($0) } ?? ""
        o += "<tr><th>Pastaba</th><td colspan=\"3\" class=\"left\">\(esc(w.note))</td>"
        o += "<th>Ekonomija (+) / pereikvojimas (−)</th><td>\(diff)</td></tr></table>"
        var holidays: [String] = []
        for date in w.dates {
            if let name = DriverRules.holidayName(date) {
                holidays.append(String(Int(date.suffix(2)) ?? 0) + " d. – " + name)
            }
        }
        if !holidays.isEmpty { o += "<p>Šventinės dienos · \(esc(holidays.joined(separator: " · ")))</p>" }
        o += "</div>"

        // Antras puslapis: žiniaraštis.
        let unitTitle = unit == "KM" ? "Km" : unit == "MOTO" ? "Motoval." : DriverRules.distanceUnknown
        o += "<table><tr><th colspan=\"7\" class=\"left\">Žiniaraštis · \(esc(w.machine.name)) \(esc(plate)) · "
        o += "\(esc(w.month)) · Kelionės lapo Nr. \(esc(w.no))</th></tr>"
        o += "<tr><th>Data</th><th>Objektas / maršrutas</th><th>Dirbta, val.</th><th>\(unitTitle)</th>"
        o += "<th>Darbo jėga, val.</th><th>Darbų vadovas</th><th>Parašas / žyma</th></tr>"
        for r in list {
            var distance = h(r.distance, 1)
            if mixed, r.distance != nil { distance += " \(DriverRules.distanceLabel(r.unit))" }
            o += "<tr>\(dateCell(r.date, dayOnly: false))<td class=\"left\">\(esc(r.text))</td>"
            let worked = (r.minutes ?? 0) != 0 ? DriverRules.hours2(r.minutes ?? 0) : ""
            let labour = (r.labour ?? 0) != 0 ? DriverRules.hours2(r.labour ?? 0) : ""
            o += "<td>" + worked + "</td><td>" + distance + "</td><td>" + labour + "</td>"
            o += "<td class=\"left\">\(esc(r.manager))</td><td class=\"left\">\(esc(r.mark))</td></tr>"
        }
        for _ in 0..<max(0, 12 - list.count) {
            o += "<tr><th>&nbsp;</th><td></td><td></td><td></td><td></td><td></td><td></td></tr>"
        }
        let sums = distances.map { item in
            mixed ? h(item.total, 1) + " " + DriverRules.distanceLabel(item.unit) : h(item.total, 1)
        }
        o += "<tr><th colspan=\"2\">Iš viso pagal įrašus</th><td>\(totalHours)</td>"
        o += "<td>\(sums.joined(separator: " · "))</td><td>\(sumHours(list.map(\.labour)))</td>"
        o += "<td colspan=\"2\"></td></tr></table>"
        o += "<p class=\"sign\">Vairuotojas: \(esc(driver)) &nbsp;&nbsp; Parašas ____________________</p>"
        o += "</body></html>"
        return o
    }
}
