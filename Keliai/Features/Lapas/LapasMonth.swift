import KeliaiKit
import SwiftUI
import UIKit

/// Mėnesio dienos spalva (v71).
enum LapasTone {
    static let legend: [(String, String)] = [
        ("ok", "patvirtinta"),
        ("wait", "laukia DV"),
        ("back", "grąžinta taisyti"),
        ("live", "vyksta"),
        ("gap", "darbo diena neužpildyta"),
        ("off", "poilsio diena"),
    ]

    static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r / 255, green: g / 255, blue: b / 255)
    }

    static func bar(_ tone: String) -> Color {
        switch tone {
        case "ok": return rgb(22, 163, 74)
        case "wait": return rgb(245, 158, 11)
        case "back": return rgb(220, 38, 38)
        case "live": return rgb(37, 99, 235)
        case "gap": return rgb(148, 163, 184)
        case "off": return rgb(226, 232, 240)
        default: return Color.clear
        }
    }

    static func background(_ tone: String) -> Color {
        switch tone {
        case "ok": return rgb(240, 253, 244)
        case "wait": return rgb(255, 251, 235)
        case "back": return rgb(254, 242, 242)
        case "live": return rgb(239, 246, 255)
        case "gap": return rgb(241, 245, 249)
        case "off": return rgb(248, 250, 252)
        default: return Color.white
        }
    }
}

/// „Mėnuo": lapo suvestinė, dienos arba įrašai, spausdinimas.
struct LapasMonthTab: View {
    let session: LapasSession
    let machine: DriverMachine
    /// Tuščias, kol negauta serverio „šiandien" — tada mėnesio dar nežinome.
    let initial: String
    let open: (String) -> Void
    @State private var picked = ""
    @State private var entriesView = false
    @State private var sheet: DriverSheet?
    @State private var error: String?

    private var month: String { picked.isEmpty ? initial : picked }
    private var key: String { "\(machine.id)|\(month)|\(session.revision)" }

    private func load() async {
        let wanted = month
        guard wanted.count == 7, let api = session.api else { return }
        if sheet?.month != wanted { sheet = nil }
        do {
            let next = try await api.get("/api/driver/sheet", query: ["machineId": machine.id, "month": wanted],
                                         as: DriverSheet.self)
            guard wanted == month else { return }
            sheet = next
            error = nil
        } catch {
            guard wanted == month else { return }
            let message = session.message(error)
            if sheet == nil { self.error = message }
        }
    }

    private func shift(_ n: Int) {
        guard month.count == 7 else { return }
        picked = DriverRules.shiftMonth(month, n)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                nav
                if let s = sheet, s.month == month {
                    content(s)
                } else if let error {
                    ErrorBanner(message: error) {
                        Task { await load() }
                    }
                } else {
                    LapasLoading()
                }
            }
            .padding(16)
        }
        .task(id: key) { await load() }
    }

    private var nav: some View {
        let last = sheet.map { String($0.today.prefix(7)) }
        return HStack {
            Button {
                shift(-1)
            } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Ankstesnis mėnuo")
            Text(month).font(.headline).frame(maxWidth: .infinity)
            Button {
                shift(1)
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Kitas mėnuo")
            .disabled(last == nil || month >= (last ?? ""))
        }
    }

    private func facts(_ s: DriverSheet) -> String {
        var parts: [String] = []
        if s.waybillId != nil {
            parts.append("Lapas \(s.no ?? "be Nr.")" + (s.status == "CLOSED" ? " · uždarytas" : ""))
        } else {
            parts.append("Lapas dar nepradėtas")
        }
        if let driver = s.driver, !driver.isEmpty { parts.append(driver) }
        if let odo = s.odoStart { parts.append("pradžia \(DriverRules.lt(odo, 1)) km") }
        if let hours = s.hoursStart { parts.append("pradžia \(DriverRules.lt(hours, 1)) mv") }
        if let fuel = s.fuelStart { parts.append("kuro likutis \(DriverRules.lt(fuel)) l") }
        return parts.joined(separator: " · ")
    }

    private func issueText(_ issue: DriverIssue) -> String {
        guard let date = issue.date, !date.isEmpty else { return issue.text }
        return "\(DriverRules.md(date)): \(issue.text)"
    }

    @ViewBuilder private func content(_ s: DriverSheet) -> some View {
        Text(facts(s)).font(.footnote)
        ForEach(s.issues.indices, id: \.self) { i in
            Text(issueText(s.issues[i]))
                .font(.footnote)
                .foregroundStyle(s.issues[i].level == "error" ? Theme.error : Theme.warning)
        }
        // v80: lapas MS-2 forma — popieriui ar PDF (kaip kompiuteryje).
        if s.printable == true, let id = s.waybillId {
            LapasMonthPrint(session: session, waybillId: id).id(id)
        }
        LapasSeg(options: [(false, "Dienos"), (true, "Įrašai")], selection: entriesView) { entriesView = $0 }
        if entriesView {
            LapasMonthEntries(sheet: s, open: open)
        } else {
            days(s)
        }
    }

    private func placesText(_ d: DriverSheetDay?) -> String {
        guard let d else { return "" }
        var text = d.places.isEmpty ? "—" : d.places.joined(separator: ", ")
        if d.open { text += " · vyksta" }
        return text
    }

    private func dayRow(_ date: String, _ d: DriverSheetDay?) -> some View {
        let tone = DriverRules.dayTone(date, d)
        let minutes = d?.minutes ?? 0
        let fuel = d?.fuel ?? 0
        let meter = d.map { DriverRules.meterText(distance: $0.distance, motoHours: $0.motoHours) } ?? ""
        let allConfirmed = (d?.trips ?? 0) > 0 && d?.confirmed == d?.trips
        return Button {
            open(date)
        } label: {
            HStack(spacing: 6) {
                Rectangle().fill(LapasTone.bar(tone)).frame(width: 4)
                Text(DriverRules.md(date)).font(.footnote.weight(.semibold)).frame(width: 44, alignment: .leading)
                HStack(spacing: 4) {
                    Text(placesText(d)).font(.footnote).lineLimit(1)
                    if allConfirmed {
                        Image(systemName: "checkmark.circle").font(.caption2).foregroundStyle(Theme.done)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(minutes != 0 ? DriverRules.hours2(minutes) : "").font(.footnote).frame(width: 40, alignment: .trailing)
                Text(meter).font(.caption).frame(width: 84, alignment: .trailing).lineLimit(2)
                Text(fuel != 0 ? DriverRules.lt(fuel) : "").font(.footnote).frame(width: 44, alignment: .trailing)
            }
            .padding(.trailing, 8)
            .frame(minHeight: d == nil ? 32 : 40)
            .foregroundStyle(d == nil ? Theme.muted : Theme.text)
            .background(LapasTone.background(tone))
        }
        .buttonStyle(.plain)
    }

    private func gridRow(_ a: String, _ b: String, _ c: String, _ d: String, _ e: String, bold: Bool) -> some View {
        HStack(spacing: 6) {
            Color.clear.frame(width: 4, height: 1)
            Text(a).frame(width: 44, alignment: .leading)
            Text(b).frame(maxWidth: .infinity, alignment: .leading)
            Text(c).frame(width: 40, alignment: .trailing)
            Text(d).frame(width: 84, alignment: .trailing)
            Text(e).frame(width: 44, alignment: .trailing)
        }
        .font(bold ? .footnote.weight(.bold) : .caption2.weight(.semibold))
        .foregroundStyle(bold ? Theme.text : Theme.muted)
        .padding(.trailing, 8)
        .frame(minHeight: 32)
        .background(LapasTone.rgb(248, 250, 252))
    }

    @ViewBuilder private func days(_ s: DriverSheet) -> some View {
        // Visos mėnesio dienos iki šiandien — ir tuščios: praleistą dieną galima atidaryti iš karto.
        let dates = DriverRules.daysOf(month: s.month).filter { $0 <= s.today }
        VStack(spacing: 1) {
            gridRow("Diena", "Kur", "Val.", "Km / mv", "Kuras", bold: false)
            ForEach(dates, id: \.self) { date in
                dayRow(date, s.days.first(where: { $0.date == date }))
            }
            gridRow("Viso", "", DriverRules.hours2(s.totals.minutes),
                    DriverRules.meterText(distance: s.totals.distance, motoHours: s.totals.motoHours),
                    DriverRules.lt(s.totals.fuelIn), bold: true)
        }
        .background(Theme.border)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
        LapasFlow {
            ForEach(LapasTone.legend.indices, id: \.self) { i in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(LapasTone.bar(LapasTone.legend[i].0)).frame(width: 10, height: 10)
                    Text(LapasTone.legend[i].1).font(.caption2).foregroundStyle(Theme.muted)
                }
            }
        }
        .accessibilityLabel("Spalvos")
        if let norm = s.totals.fuelEndByNorm {
            LapasHint("Kuro likutis pagal normą: \(DriverRules.lt(norm)) l.")
        }
        LapasHint("Palieskite dieną — atsidarys jos forma.")
    }
}

/// Mėnesio žiniaraščio įrašai (`MonthEntries`).
struct LapasMonthEntries: View {
    let sheet: DriverSheet
    let open: (String) -> Void

    private var days: [DriverSheetDay] {
        sheet.days.filter { !($0.entries ?? []).isEmpty || ($0.factMinutes ?? 0) != 0 }
    }

    private func place(_ t: DriverTrip) -> String {
        DriverRules.tripPlace(site: t.site, text: t.text, haulPlantKey: t.haulPlantKey, haulCount: t.haulCount)
    }

    private func line(_ title: String, _ value: String, bold: Bool = false) -> some View {
        HStack(alignment: .top) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(bold ? .footnote.weight(.bold) : .footnote)
    }

    private func worked(_ t: DriverTrip) -> String {
        var text = t.minutes.map { DriverRules.durationLabel($0) } ?? "—"
        if let labour = t.labourMinutes { text += " · Rankomis \(DriverRules.durationLabel(labour))" }
        return text
    }

    private func entry(_ t: DriverTrip) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(place(t)).font(.subheadline.weight(.medium))
            if t.open {
                Text("Vyksta").font(.caption).foregroundStyle(Theme.muted)
            } else {
                LapasTripStatus(trip: t)
            }
            HStack {
                Text("Dirbta: \(worked(t))")
                Spacer()
                Text(t.distance.map { DriverRules.distanceText($0, t.distanceUnit) } ?? "—")
            }
            .font(.caption)
            .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
    }

    private func totalWorked(_ hasLabour: Bool) -> String {
        var text = DriverRules.durationLabel(sheet.totals.minutes)
        if hasLabour { text += " · Rankomis \(DriverRules.durationLabel(sheet.totals.labourMinutes))" }
        return text
    }

    var body: some View {
        let list = days
        let entries = list.flatMap { $0.entries ?? [] }
        let groups = DriverRules.distanceSums(entries.map { (distance: $0.distance, unit: $0.distanceUnit) })
        let hasUnknown = groups.contains { $0.unit == "unknown" }
        let readings: [(String, Double?)] = [("KM", sheet.totals.distance), ("MOTO", sheet.totals.motoHours)]
        let known = readings.filter { $0.1 != nil }
        let differences: [String] = hasUnknown ? [] : known.compactMap { item in
            let total = groups.first(where: { $0.unit == item.0 })?.total ?? 0
            let difference = DriverRules.round2((item.1 ?? 0) - total)
            return difference == 0 ? nil : DriverRules.distanceText(difference, item.0)
        }
        let hasLabour = entries.contains { $0.labourMinutes != nil }
        let meter = DriverRules.meterText(distance: sheet.totals.distance, motoHours: sheet.totals.motoHours)
        let byEntries = groups.map { DriverRules.distanceText($0.total, $0.unit) }.joined(separator: " · ")
        VStack(alignment: .leading, spacing: 10) {
            if list.isEmpty { LapasHint("Šį mėnesį žiniaraščio įrašų nėra.") }
            ForEach(list) { d in
                Button {
                    open(d.date)
                } label: {
                    HStack(spacing: 4) {
                        Text(DriverRules.dayShort(d.date)).font(.footnote.weight(.bold))
                        Image(systemName: "chevron.right").font(.caption2)
                    }
                }
                .buttonStyle(.borderless)
                LapasList {
                    ForEach(d.entries ?? []) { t in
                        entry(t)
                    }
                    if let fact = d.factMinutes, fact != 0 {
                        line("Darbų vadovo įvestos valandos", DriverRules.durationLabel(fact))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.white)
                    }
                }
            }
            LapasCard {
                line("Iš viso", totalWorked(hasLabour), bold: true)
                line("Rida / motoval.", meter.isEmpty ? "—" : meter, bold: true)
                line("Pagal įrašus", byEntries.isEmpty ? "—" : byEntries)
                if !differences.isEmpty {
                    line("Skirtumas (rodmenys − įrašai)", differences.joined(separator: " · "))
                }
                if hasUnknown, !known.isEmpty {
                    LapasHint("Skirtumo apskaičiuoti negalima, dalies įrašų vienetas nežinomas.")
                }
            }
        }
    }
}

/// „Spausdinti / PDF" (v80): to paties mėnesio lapas MS-2 forma; forma užkraunama iš anksto.
struct LapasMonthPrint: View {
    let session: LapasSession
    let waybillId: String
    @State private var waybill: DriverWaybill?
    @State private var error: String?
    @State private var loading = false

    private func load() async {
        guard let api = session.api else { return }
        loading = true
        defer { loading = false }
        do {
            waybill = try await api.get("/api/driver/waybills/\(waybillId)/print", as: DriverWaybill.self)
            error = nil
        } catch {
            // Senos formos spausdinti nereikia.
            waybill = nil
            self.error = session.message(error)
        }
    }

    private func printSheet(_ w: DriverWaybill) {
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.orientation = .landscape
        info.jobName = "Kelionės lapas \(w.month)"
        let formatter = UIMarkupTextPrintFormatter(markupText: DriverPrint.html(w))
        formatter.perPageContentInsets = UIEdgeInsets(top: 17, left: 23, bottom: 17, right: 23)
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printFormatter = formatter
        controller.present(animated: true, completionHandler: nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let error {
                ErrorBanner(message: "Spausdinimui paruošti nepavyko: \(error)") {
                    Task { await load() }
                }
            } else {
                Button {
                    if let waybill { printSheet(waybill) }
                } label: {
                    HStack(spacing: 8) {
                        if waybill == nil || loading {
                            ProgressView()
                        } else {
                            Image(systemName: "printer")
                        }
                        Text("Spausdinti / PDF")
                    }
                }
                .buttonStyle(LapasButtonStyle(kind: .ghost))
                .disabled(waybill == nil || loading)
            }
        }
        .task(id: session.revision) { await load() }
    }
}
