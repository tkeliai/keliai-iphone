import KeliaiKit
import SwiftUI

enum LapasDaySheet: String, Identifiable {
    case place, fuel, finish

    var id: String { rawValue }
}

struct LapasTripRef: Identifiable {
    let id: String
}

/// Ar veiksmo langas dar atidarytas (uždarius, kol laukiama vietos, nebesiunčiama).
@MainActor
final class LapasGate {
    var open = true
}

// MARK: - Laikas, rodmenys, pietūs

enum LapasClockMode {
    /// Pradžiai ir kurui: šiandien, o jei toks laikas dar neatėjo — vakar.
    case today(String)
    /// Pabaigai: darbo pradžios diena, o jei laikas ne vėlesnis už pradžią — kita diena.
    case finish(started: Date, date: String)
}

/// Veiksmo laikas (`useClock`): tuščia — „dabar" (laiką įrašo serveris).
struct LapasClock {
    let at: Date?
    let parsed: String?
    let bad: Bool

    var manual: Bool { parsed != nil }
    var iso: String? { at.map { DriverRules.iso($0) } }

    init(_ text: String, mode: LapasClockMode, now: Date = Date()) {
        let clock = DriverRules.parseClock(text)
        bad = clock.isInvalid
        parsed = clock.time
        guard let time = clock.time else {
            at = nil
            return
        }
        switch mode {
        case let .today(today):
            var value = DriverRules.zonedInstant(day: today, clock: time)
            if let v = value, v > now.addingTimeInterval(300) {
                value = DriverRules.zonedInstant(day: DriverRules.addDays(today, -1), clock: time)
            }
            at = value
        case let .finish(started, date):
            var value = DriverRules.zonedInstant(day: date, clock: time)
            if let v = value, v <= started {
                value = DriverRules.zonedInstant(day: DriverRules.addDays(date, 1), clock: time)
            }
            at = value
        }
    }
}

struct LapasClockField: View {
    @Binding var text: String
    let clock: LapasClock

    var body: some View {
        let now = DriverRules.clock(Date())
        LapasField(
            label: "Laikas", text: $text,
            hint: clock.bad ? "Laikas 24 val. formatu, pvz. 07:30 arba 17:00."
                : (clock.at.map { "\(DriverRules.dayShort(DriverRules.day($0))), \(clock.parsed ?? "")" }
                    ?? "Dabar (\(now)) — įrašykite laiką, jei žymite vėliau"),
            bad: clock.bad, placeholder: now, keyboard: .numbersAndPunctuation)
    }
}

/// Skaitiklių laukai pagal mašinos tipą (`useReadings`).
struct LapasReadings {
    var odo = ""
    var hours = ""

    var odoValue: Double? { DriverRules.reading(odo).value }
    var hoursValue: Double? { DriverRules.reading(hours).value }

    static func lastOdo(_ day: DriverDay, ignore: Bool) -> Double? { ignore ? nil : (day.day?.odo ?? day.lastOdo) }
    static func lastHours(_ day: DriverDay, ignore: Bool) -> Double? { ignore ? nil : (day.day?.hours ?? day.lastHours) }

    static func low(_ value: DriverNumber, _ last: Double?) -> Bool {
        guard let v = value.value, let last else { return false }
        return v < last
    }

    /// Įvesta netinkamai arba mažiau už paskutinį rodmenį. `ignore` — ankstesniam pylimui ribų netikrinama.
    func bad(_ day: DriverDay, ignore: Bool = false) -> Bool {
        let o = DriverRules.reading(odo)
        let h = DriverRules.reading(hours)
        return o.isInvalid || h.isInvalid || Self.low(o, Self.lastOdo(day, ignore: ignore))
            || Self.low(h, Self.lastHours(day, ignore: ignore))
    }
}

struct LapasReadingFields: View {
    let day: DriverDay
    @Binding var readings: LapasReadings
    var ignoreLast = false
    var returning = false

    private func hint(_ value: DriverNumber, _ last: Double?, _ unit: String) -> String {
        guard let last else { return "Neprivaloma" }
        if LapasReadings.low(value, last) { return "Mažiau nei paskutinis parodymas (\(DriverRules.lt(last, 1)))." }
        var text = "Paskutinis: \(DriverRules.lt(last, 1))"
        if let v = value.value { text += " · +\(DriverRules.lt(DriverRules.round1(v - last), 1)) \(unit)" }
        return text
    }

    var body: some View {
        let meter = day.machine.meter
        if day.machine.hasKm || day.open?.distanceUnit == "KM" {
            let value = DriverRules.reading(readings.odo)
            let last = LapasReadings.lastOdo(day, ignore: ignoreLast)
            LapasField(label: returning ? "Spidometro parodymas grįžus, km" : "Spidometro parodymas, km",
                       text: $readings.odo, hint: hint(value, last, "km"),
                       bad: value.isInvalid || LapasReadings.low(value, last), keyboard: .decimalPad)
        }
        if meter == nil || day.machine.hasMoto || day.open?.distanceUnit == "MOTO" {
            let value = DriverRules.reading(readings.hours)
            let last = LapasReadings.lastHours(day, ignore: ignoreLast)
            LapasField(label: returning ? "Motovalandų parodymas grįžus" : "Motovalandų parodymas",
                       text: $readings.hours, hint: hint(value, last, "val."),
                       bad: value.isInvalid || LapasReadings.low(value, last), keyboard: .decimalPad)
        }
    }
}

/// Baigiamo segmento pietūs (`useLunchBreak`): pažymėtą pertrauką skaičiuoja serveris.
struct LapasLunchField: View {
    @Binding var chosen: Int?
    let auto: Int
    let marked: Double?

    var body: some View {
        if let marked {
            LapasHint("Pažymėta pertrauka: \(DriverRules.durationLabel(Int(marked.rounded())))")
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Pietų pertrauka").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                LapasSeg(options: [(0, "Nebuvo"), (30, "30 min"), (60, "1 val.")], selection: chosen ?? auto) {
                    chosen = $0
                }
            }
        }
    }
}

/// Pradžios patikra (`StartCheck`).
struct LapasStartCheck: View {
    let activity: DriverActivity?
    @Binding var choice: String

    private let roadworthy = "Prieš važiuodamas mašiną patikrinau — tvarkinga"

    var body: some View {
        if !DriverRules.stationaryAllowed(activity) {
            LapasCheck(title: roadworthy, on: choice == "roadworthy") {
                choice = choice == "roadworthy" ? "unchecked" : "roadworthy"
            }
        } else {
            LapasLabel("Ar šiam darbui važiuosite?")
            LapasCheck(title: "Dirbsiu vietoje, mašina nevažiuosiu", on: choice == "stationary", radio: true) {
                choice = "stationary"
            }
            LapasCheck(title: roadworthy, on: choice == "roadworthy", radio: true) {
                choice = "roadworthy"
            }
        }
    }
}

/// Dienos laikas pagal darbo rūšį (`TripKindTotals`).
struct LapasKindTotals: View {
    let trips: [DriverTrip]
    var factMinutes = 0

    var body: some View {
        let minutes = DriverRules.minutesByKind(trips)
        let labour = DriverRules.minutesByKind(trips, labour: true)
        let titles = [("site", "Objektai"), ("route", "Reisai ir maršrutai"), ("activity", "Kiti darbai")]
        VStack(alignment: .leading, spacing: 2) {
            ForEach(titles.indices, id: \.self) { i in
                Text(line(titles[i].0, titles[i].1, minutes, labour))
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private func line(_ kind: String, _ title: String, _ minutes: [String: Int], _ labour: [String: Int]) -> String {
        let total = (minutes[kind] ?? 0) + (kind == "site" ? factMinutes : 0)
        let hand = labour[kind] ?? 0
        var text = "\(title) \(DriverRules.durationLabel(total))"
        if hand > 0 { text += " su mechanizmu · \(DriverRules.durationLabel(hand)) rankomis" }
        return text
    }
}

// MARK: - „Mygtukais"

/// Diena įvykiais: paspaudus užfiksuojamas laikas ir vieta.
struct LapasDayTab: View {
    let model: LapasDayModel
    let day: DriverDay
    let toForm: (String?) -> Void
    @State private var sheet: LapasDaySheet?
    @State private var log = false
    @State private var finishHaul: DriverHaul?
    @State private var staleHaul: DriverHaul?
    @State private var staleHaulError: String?
    @State private var correctTrip: LapasTripRef?

    private var cmd: LapasCommand { model.cmd }
    private var isToday: Bool { day.date == day.today }

    private func activeHaul(_ open: DriverTrip?) -> Bool {
        guard let open, open.hasPlant, let started = open.startedAt,
              let from = DriverRules.instant(open.shiftStartedAt ?? started) else { return false }
        return DriverRules.withinHaulDay(start: from)
    }

    private func show(_ next: LapasDaySheet, haul: DriverHaul? = nil) {
        finishHaul = haul
        cmd.clearError()
        // Ankstesnis siuntimas vis dėlto įrašytas (matomas įvykių sąraše) — kitam veiksmui naujas raktas.
        if day.events.contains(where: { $0.op == model.op.id }) { model.op.renew() }
        sheet = next
    }

    private func startedText(_ open: DriverTrip, prefix: String) -> String {
        var text = prefix + DriverRules.clock(iso: open.startedAt)
        if let driver = open.driver, !driver.isEmpty { text += " · \(driver)" }
        return text
    }

    private func returnedNote(_ r: DriverReturnedRow) -> String {
        var text = "„\(r.note)“"
        if let by = r.by, !by.isEmpty { text += " — \(by)" }
        return text
    }

    private func readingText(_ label: String, _ value: Double, _ perDay: Double?, _ unit: String) -> String {
        var text = "\(label): \(DriverRules.lt(value, 1))"
        if let perDay { text += " · per dieną \(DriverRules.lt(perDay, 1)) \(unit)" }
        return text
    }

    private func loadStaleHaul(_ id: String) async {
        guard let api = model.session.api else { return }
        do {
            staleHaul = try await api.get("/api/driver/trips/\(id)/haul", as: DriverHaul.self)
            staleHaulError = nil
        } catch {
            staleHaulError = model.session.message(error)
        }
    }

    var body: some View {
        let open = day.open
        let active = activeHaul(open)
        let stale = open != nil && open?.date != day.today && !active
        let staleHaulId = stale && open?.hasPlant == true ? (open?.id ?? "") : ""
        let worked = DriverRules.workMinutes(day.trips, factMinutes: day.factMinutes)
        let blocked = !(day.machine.startBlockedReason ?? "").isEmpty
        VStack(alignment: .leading, spacing: 12) {
            Group {
            LapasHint("Tai alternatyvus įvedimas: spaudžiate mygtukus darbo metu, o laikas įsirašo pats. Įprastas būdas — skirtukas „Dienos pildymo forma“.")
            if let error = cmd.error, sheet == nil { ErrorBanner(message: error) }
            if !day.editable, let reason = day.reason { NoticeText(text: reason) }
            if stale, let open {
                LapasCard(warn: true) {
                    Text("Nebaigtas \(DriverRules.dayShort(open.date)) darbas").font(.headline)
                    LapasHint(startedText(open, prefix: "\(open.place) · pradėta "))
                    if let staleHaulError {
                        ErrorBanner(message: staleHaulError) {
                            Task { await loadStaleHaul(staleHaulId) }
                        }
                    }
                    Button {
                        show(.finish, haul: staleHaul)
                    } label: {
                        Label("Užbaigti — nurodyti laiką", systemImage: "flag")
                    }
                    .buttonStyle(LapasButtonStyle())
                    .disabled(open.hasPlant && staleHaul == nil)
                }
            }
            if let returned = day.returned, !returned.isEmpty {
                LapasCard(warn: true) {
                    Label("Darbų vadovas grąžino taisyti", systemImage: "arrow.uturn.backward")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.error)
                    ForEach(returned) { r in
                        Button {
                            toForm(r.date)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(DriverRules.md(r.date)) · \(r.place)").font(.subheadline.weight(.bold))
                                    Text(returnedNote(r))
                                        .font(.caption)
                                        .foregroundStyle(Theme.muted)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Text("Taisyti").font(.caption.weight(.bold)).foregroundStyle(Theme.primary)
                            }
                            .foregroundStyle(Theme.text)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            }
            Group {
            if active, let open, isToday || day.date == open.date {
                LapasHaulPanel(model: model, id: open.id, day: day, editable: day.editable,
                               onFuel: { show(.fuel) }, onFinish: { show(.finish, haul: $0) })
                    .id(open.id)
            }
            if !stale, isToday, let open, !active {
                live(open, blocked: blocked)
            }
            if !stale, isToday, open == nil, day.editable {
                idle(worked: worked, blocked: blocked)
            }
            if !isToday, !stale, !(active && day.date == open?.date) {
                LapasCard {
                    LapasHint("Mygtukai „Pradėti“ ir „Baigti“ — tik šiandienai. Ankstesnę dieną pildykite forma.")
                    if day.editable {
                        Button("Dienos pildymo forma") { toForm(nil) }
                            .buttonStyle(LapasButtonStyle())
                    }
                }
            }
            }
            facts
            LapasTripList(model: model, day: day) { correctTrip = LapasTripRef(id: $0) }
            if !day.events.isEmpty {
                Button {
                    log.toggle()
                } label: {
                    Label("Įvykiai · \(day.events.count)", systemImage: log ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.semibold))
                }
                if log { events }
            }
        }
        .task(id: staleHaulId) {
            if staleHaulId.isEmpty {
                staleHaul = nil
            } else {
                await loadStaleHaul(staleHaulId)
            }
        }
        .sheet(item: $sheet) { which in
            switch which {
            case .place:
                LapasPlaceSheet(model: model, day: day) { sheet = nil }
            case .fuel:
                LapasFuelSheet(model: model, day: day) { sheet = nil }
            case .finish:
                if let open = day.open {
                    LapasFinishSheet(model: model, day: day, haul: finishHaul, open: open) { sheet = nil }
                } else {
                    LapasSheet(title: "Baigti darbą", onClose: { sheet = nil }) {
                        LapasHint("Darbas jau užbaigtas.")
                    }
                }
            }
        }
        .sheet(item: $correctTrip) { trip in
            LapasHaulTripCorrection(model: model, day: day, id: trip.id) { correctTrip = nil }
        }
    }

    @ViewBuilder private func live(_ open: DriverTrip, blocked: Bool) -> some View {
        VStack(spacing: 4) {
            Label("Dirbama dabar", systemImage: "circle.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.done)
            LapasTimer(since: open.startedAt ?? "")
            Text(open.place).font(.headline).multilineTextAlignment(.center)
            Text(startedText(open, prefix: "nuo "))
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border))
        HStack(spacing: 8) {
            Button {
                show(.place)
            } label: {
                Label("Atvykau kitur", systemImage: "mappin.and.ellipse")
            }
            .buttonStyle(LapasButtonStyle())
            .disabled(blocked)
            Button {
                show(.fuel)
            } label: {
                Label("Pyliau kurą", systemImage: "fuelpump")
            }
            .buttonStyle(LapasButtonStyle())
        }
        Button {
            show(.finish)
        } label: {
            Label("Baigti darbą", systemImage: "flag")
        }
        .buttonStyle(LapasButtonStyle(kind: .stop))
    }

    private func idle(worked: Int, blocked: Bool) -> some View {
        LapasCard {
            if worked > 0 {
                Text("Šiandien dirbta").font(.caption.weight(.bold)).foregroundStyle(Theme.muted)
                Text(DriverRules.durationLabel(worked)).font(.title.bold())
            } else {
                Text("Labas, \(String(model.me.name.split(separator: " ").first ?? ""))!").font(.headline)
                if !blocked {
                    LapasHint("Paspauskite, kai pradedate dirbti — laikas ir vieta įsirašys patys.")
                }
            }
            Button {
                show(.place)
            } label: {
                Label(worked > 0 ? "Pradėti dar kartą" : "Pradėti darbą", systemImage: "play.fill")
            }
            .buttonStyle(LapasButtonStyle(kind: .go))
            .disabled(blocked)
            if day.machine.meter == "KM" || day.machine.meter == "BOTH" {
                LapasHaulStartButton(model: model, day: day).id(day.machine.id)
            }
            Button {
                show(.fuel)
            } label: {
                Label("Pyliau kurą", systemImage: "fuelpump")
            }
            .buttonStyle(LapasButtonStyle())
        }
    }

    /// Dienos skaičiai — kaip popieriniame lape: parodymas grįžus ir kiek per dieną.
    @ViewBuilder private var facts: some View {
        if let values = day.day {
            let fuel = (values.fuel ?? 0) + (values.fuelOther ?? 0)
            if values.odo != nil || values.hours != nil || fuel > 0 {
                LapasCard {
                    if let odo = values.odo {
                        Text(readingText("Spidometro parodymas grįžus, km", odo, day.distance, "km")).font(.footnote)
                    }
                    if let hours = values.hours {
                        Text(readingText("Motovalandų parodymas grįžus", hours, day.motoHours, "mv")).font(.footnote)
                    }
                    if fuel > 0 {
                        Text("\(DriverRules.lt(fuel)) l kuro").font(.footnote)
                    }
                }
            }
        }
    }

    private func eventText(_ e: DriverEvent) -> String {
        var text = DriverRules.eventLabels[e.kind] ?? e.kind
        if e.kind == "FUEL" {
            text += " · \(DriverRules.lt((e.fuel ?? 0) + (e.fuelOther ?? 0))) l (\(e.text ?? ""))"
        } else if let place = e.text, !place.isEmpty {
            text += " · \(place)"
        }
        if let odo = e.odo { text += " · \(DriverRules.lt(odo, 1)) km" }
        if let hours = e.hours { text += " · \(DriverRules.lt(hours, 1)) mv" }
        if e.kind == "FINISH", let minutes = e.minutes { text += " · \(DriverRules.durationLabel(minutes))" }
        return text
    }

    private var events: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(day.events) { e in
                HStack(alignment: .top, spacing: 8) {
                    Text(DriverRules.clock(iso: e.at)).font(.footnote.weight(.semibold)).monospacedDigit()
                    Text(eventText(e)).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                    if e.located == true {
                        Label(e.accuracy.map { "±\(Int($0)) m" } ?? "", systemImage: "location.fill")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                            .accessibilityLabel("Vieta užfiksuota")
                    }
                }
            }
        }
    }
}

/// Dienos žiniaraštis su tvirtinimu (`TripList`).
struct LapasTripList: View {
    let model: LapasDayModel
    let day: DriverDay
    let onCorrect: (String) -> Void

    private func confirm(_ t: DriverTrip) {
        guard let api = model.session.api else { return }
        // Tvirtinama tai, kas matoma: jei lapas tuo metu pakeistas — serveris paprašys peržiūrėti.
        let body = DriverConfirmInput(confirmed: !t.confirmed, version: day.version)
        Task {
            await model.cmd.run {
                try await api.run("POST", "/api/driver/trips/\(t.id)/confirm", body: body)
            }
        }
    }

    private func title(_ index: Int) -> String {
        let t = day.trips[index]
        if day.machine.routes == true, (t.activityId ?? "").isEmpty {
            return "\(DriverRules.routeFrom(day, index) ?? "…") → \(t.place)"
        }
        return t.place
    }

    private func heading(_ total: Int) -> String {
        var text = "Dienos žiniaraštis"
        if total > 0 { text += " · \(DriverRules.durationLabel(total))" }
        if let distance = day.distance { text += " · \(DriverRules.lt(distance, 1)) km" }
        if let moto = day.motoHours { text += " · \(DriverRules.lt(moto, 1)) mv" }
        return text
    }

    private func haulText(_ t: DriverTrip) -> String {
        "\(t.text.isEmpty ? (t.haulPlantKey ?? "") : t.text) · Pristatymai: \(t.haulCount ?? 0)"
    }

    private func sub(_ t: DriverTrip) -> String {
        if t.open { return "vyksta" }
        var parts: [String] = []
        if let m = t.minutes { parts.append(DriverRules.durationLabel(m)) }
        if let d = t.distance { parts.append(DriverRules.distanceText(d, t.distanceUnit)) }
        if let l = t.labourMinutes, l != 0 { parts.append("rankomis \(DriverRules.durationLabel(l))") }
        if let driver = t.driver, !driver.isEmpty { parts.append(driver) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let fact = day.factMinutes ?? 0
        if !day.trips.isEmpty || fact != 0 {
            let total = DriverRules.workMinutes(day.trips, factMinutes: day.factMinutes)
            LapasLabel(heading(total))
            LapasKindTotals(trips: day.trips, factMinutes: fact)
            if !day.trips.isEmpty {
                LapasList {
                    ForEach(day.trips.indices, id: \.self) { index in
                        row(index)
                    }
                }
            }
            if fact != 0 {
                LapasHint("Darbų vadovo įvestos valandos · \(DriverRules.durationLabel(fact))")
            }
        }
    }

    private func row(_ index: Int) -> some View {
        let t = day.trips[index]
        return HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 0) {
                Text(DriverRules.clock(iso: t.startedAt))
                Text(t.endedAt != nil ? DriverRules.clock(iso: t.endedAt) : (t.open ? "…" : "—"))
            }
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Theme.muted)
            .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    LapasTripKindIcon(trip: t)
                    Text(title(index)).font(.subheadline.weight(.medium)).lineLimit(2)
                }
                let facts = sub(t)
                if !facts.isEmpty { Text(facts).font(.caption).foregroundStyle(Theme.muted) }
                if !t.open { LapasTripStatus(trip: t) }
                if t.hasPlant {
                    Text(haulText(t)).font(.caption)
                    if !t.open, !t.confirmed, day.editable {
                        Button(t.returned != nil ? "Taisyti grąžintą reisą" : "Taisyti reiso laiką") { onCorrect(t.id) }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.borderless)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if model.me.canConfirm, t.canConfirm == true, !t.open, day.editable {
                Button {
                    confirm(t)
                } label: {
                    Label(t.confirmed ? "Atšaukti" : "Tvirtinti", systemImage: "checkmark.circle")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(PillButtonStyle(filled: !t.confirmed))
                .disabled(model.cmd.busy)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
    }
}

// MARK: - Veiksmų langai

/// „Kur pradedate?" / „Kur atvykote?" (`PlaceSheet`).
struct LapasPlaceSheet: View {
    let model: LapasDayModel
    let day: DriverDay
    let onClose: () -> Void
    /// Atidarant užfiksuojama, kurį darbą žmogus matė: jei tuo metu jį užbaigė kitas, serveris atmes (409).
    @State private var tripId: String?
    @State private var position = LapasPositionModel()
    @State private var gate = LapasGate()
    @State private var place: DriverPlace?
    @State private var check = "unchecked"
    @State private var readings = LapasReadings()
    @State private var clockText = ""
    @State private var pending = false
    @State private var otherDay: DriverDay?
    @State private var otherError: String?

    init(model: LapasDayModel, day: DriverDay, onClose: @escaping () -> Void) {
        self.model = model
        self.day = day
        self.onClose = onClose
        _tripId = State(initialValue: day.open?.id)
    }

    private var first: Bool { tripId == nil }

    private func loadOther(_ date: String) async {
        otherDay = nil
        otherError = nil
        guard date != day.date, let api = model.session.api else { return }
        do {
            otherDay = try await api.get("/api/driver/day", query: ["machineId": day.machine.id, "date": date],
                                         as: DriverDay.self)
        } catch {
            otherError = model.session.message(error)
        }
    }

    var body: some View {
        let clock = LapasClock(clockText, mode: .today(day.today))
        let at = clock.at ?? Date()
        let eventDate = DriverRules.day(at)
        let eventDay: DriverDay? = eventDate == day.date ? day : otherDay
        let checked = DriverRules.alreadyChecked(day: otherDay ?? day, at: at)
        let startBlocked = eventDay == nil || !(eventDay?.machine.startBlockedReason ?? "").isEmpty
        let activity = day.activities?.first(where: { $0.id == place?.activityId })
        let continuingDrive = !first && day.machine.myWork == true && (day.open?.activityId ?? "").isEmpty
        let needsCheck = !checked && (!continuingDrive || place?.isActivity == true)
        let tech: DriverRules.TechCheck = needsCheck ? DriverRules.startTechOk(activity: activity, choice: check) : .none
        let disabled = startBlocked || model.cmd.busy || pending || clock.bad || readings.bad(day) || tech == .blocked
        LapasSheet(title: first ? "Kur pradedate?" : "Kur atvykote?", doneLabel: "Atšaukti", onClose: onClose) {
            if let place {
                LapasChosen(title: place.label) { self.place = nil }
                LapasHint(position.note(manual: clock.manual))
                if let error = model.cmd.error { ErrorBanner(message: error) }
                LapasReadingFields(day: day, readings: $readings)
                LapasClockField(text: $clockText, clock: clock)
                if eventDate != day.date, let otherError {
                    ErrorBanner(message: otherError) {
                        Task { await loadOther(eventDate) }
                    }
                }
                if eventDate != day.date, let reason = eventDay?.machine.startBlockedReason, !reason.isEmpty {
                    NoticeText(text: reason)
                }
                if needsCheck { LapasStartCheck(activity: activity, choice: $check) }
            } else {
                LapasPlaceList(day: day, near: position.near, locating: position.locating) { picked in
                    check = "unchecked"
                    place = picked
                }
            }
        } footer: {
            if let place {
                Button {
                    submit(place, clock: clock, techOk: tech == .ok)
                } label: {
                    Label(first ? "Pradėti darbą" : "Atvykau", systemImage: first ? "play.fill" : "mappin.and.ellipse")
                }
                .buttonStyle(LapasButtonStyle(kind: first ? .go : .primary))
                .disabled(disabled)
            }
        }
        .task { position.start(api: model.session.api, machineId: day.machine.id) }
        .task(id: eventDate) { await loadOther(eventDate) }
        .onDisappear { gate.open = false }
    }

    private func submit(_ place: DriverPlace, clock: LapasClock, techOk: Bool) {
        guard !pending else { return }
        var body = DriverEventInput(kind: first ? "START" : "ARRIVE")
        body.tripId = tripId
        body.at = clock.iso
        body.siteId = place.siteId
        body.activityId = place.activityId
        body.activityDetail = place.activityDetail
        body.text = place.text.isEmpty ? nil : place.text
        body.odo = readings.odoValue
        body.hours = readings.hoursValue
        body.techOk = techOk ? true : nil
        let manual = clock.manual
        let event = body
        pending = true
        Task {
            var spot: LapasPosition?
            if !manual { spot = await self.position.settle() }
            if gate.open {
                let sent = await model.send(event, position: spot)
                if sent { onClose() }
            }
            pending = false
        }
    }
}

/// „Pyliau kurą" (`FuelSheet`).
struct LapasFuelSheet: View {
    let model: LapasDayModel
    let day: DriverDay
    let onClose: () -> Void
    @State private var haulTripId: String?
    @State private var litres = ""
    @State private var other = false
    @State private var position = LapasPositionModel()
    @State private var gate = LapasGate()
    @State private var readings = LapasReadings()
    @State private var clockText = ""
    @State private var pending = false

    init(model: LapasDayModel, day: DriverDay, onClose: @escaping () -> Void) {
        self.model = model
        self.day = day
        self.onClose = onClose
        _haulTripId = State(initialValue: day.open?.hasPlant == true ? day.open?.id : nil)
    }

    var body: some View {
        let clock = LapasClock(clockText, mode: .today(day.today))
        let n = DriverRules.litres(litres)
        let amount = n.value ?? 0
        let ok = amount > 0 && !readings.bad(day, ignore: clock.at != nil) && !clock.bad
        LapasSheet(title: "Pyliau kurą", doneLabel: "Atšaukti", onClose: onClose) {
            if let error = model.cmd.error { ErrorBanner(message: error) }
            LapasField(label: "Litrai", text: $litres, bad: n.isInvalid, placeholder: "0", keyboard: .decimalPad)
            HStack(spacing: 6) {
                ForEach([40, 60, 80, 100, 150, 200], id: \.self) { q in
                    Button(String(q)) { litres = String(q) }
                        .buttonStyle(PillButtonStyle(filled: amount == Double(q)))
                        .frame(maxWidth: .infinity)
                }
            }
            LapasSeg(options: [(false, "Sava kolonėlė"), (true, "Degalinė / iš kitur")], selection: other) {
                other = $0
            }
            LapasReadingFields(day: day, readings: $readings, ignoreLast: clock.at != nil)
            LapasClockField(text: $clockText, clock: clock)
            LapasHint(position.note(manual: clock.manual))
        } footer: {
            Button {
                submit(amount, clock: clock)
            } label: {
                Label("Įrašyti" + (amount > 0 ? " \(DriverRules.lt(amount)) l" : ""), systemImage: "fuelpump")
            }
            .buttonStyle(LapasButtonStyle(kind: .primary))
            .disabled(!ok || model.cmd.busy || pending)
        }
        .task { position.start(api: nil, machineId: day.machine.id) }
        .onDisappear { gate.open = false }
    }

    private func submit(_ amount: Double, clock: LapasClock) {
        guard !pending else { return }
        var body = DriverEventInput(kind: "FUEL")
        body.tripId = haulTripId
        body.at = clock.iso
        body.fuel = other ? nil : amount
        body.fuelOther = other ? amount : nil
        body.odo = readings.odoValue
        body.hours = readings.hoursValue
        let manual = clock.manual
        let event = body
        pending = true
        Task {
            var spot: LapasPosition?
            if !manual { spot = await self.position.settle() }
            if gate.open {
                let sent = await model.send(event, position: spot)
                if sent { onClose() }
            }
            pending = false
        }
    }
}

/// „Baigti darbą" (`FinishSheet`).
struct LapasFinishSheet: View {
    let model: LapasDayModel
    let day: DriverDay
    let haul: DriverHaul?
    let onClose: () -> Void
    /// Baigiamas tas darbas, kurį žmogus matė atidarydamas langą.
    @State private var open: DriverTrip
    @State private var position = LapasPositionModel()
    @State private var gate = LapasGate()
    @State private var readings = LapasReadings()
    @State private var clockText: String
    @State private var lunch: Int?
    @State private var note = ""
    @State private var pending = false

    init(model: LapasDayModel, day: DriverDay, haul: DriverHaul?, open: DriverTrip, onClose: @escaping () -> Void) {
        self.model = model
        self.day = day
        self.haul = haul
        self.onClose = onClose
        _open = State(initialValue: open)
        // Pamirštam darbui laiką reikia nurodyti (siūloma 17:00); šiandienos — „dabar".
        let stale = open.date != day.today
        let shift = DriverRules.instant(open.shiftStartedAt ?? open.startedAt ?? "")
        let running = open.hasPlant && shift.map { DriverRules.withinHaulDay(start: $0) } == true
        _clockText = State(initialValue: stale && !running ? "17:00" : "")
    }

    var body: some View {
        let now = Date()
        let started = DriverRules.instant(open.startedAt ?? "") ?? now
        let stale = open.date != day.today
        let clock = LapasClock(clockText, mode: .finish(started: started, date: open.date))
        let end = clock.at ?? now
        let shift = DriverRules.instant(open.shiftStartedAt ?? "") ?? started
        let long = open.hasPlant ? !DriverRules.withinHaulDay(start: shift, at: end)
            : end.timeIntervalSince(started) > 86_400
        let future = end > now.addingTimeInterval(300)
        let marked = haul.flatMap { DriverRules.haulMarkedBreakMinutes($0.marks, until: end) }
        let auto = DriverRules.autoLunch(since: started, end: end)
        let pause = marked ?? Double(lunch ?? auto)
        let worked = DriverRules.workedMinutes(from: started, to: end, breakMinutes: pause)
        let blocked = long || future || clock.bad
        LapasSheet(title: "Baigti darbą", doneLabel: "Atšaukti", onClose: onClose) {
            LapasHint(startedLine(stale))
            if let error = model.cmd.error { ErrorBanner(message: error) }
            LapasClockField(text: $clockText, clock: clock)
            LapasReadingFields(day: day, readings: $readings, returning: true)
            LapasLunchField(chosen: $lunch, auto: auto, marked: marked)
            LapasField(label: "Pastaba (remontas, prastova…)", text: $note)
                .onChange(of: note) { _, value in
                    if value.count > 300 { note = String(value.prefix(300)) }
                }
            LapasHint(position.note(manual: clock.manual))
        } footer: {
            Text(totalLine(future: future, long: long, worked: worked))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(blocked ? Theme.error : Theme.text)
            Button {
                submit(clock: clock, breakMinutes: marked == nil ? (lunch ?? auto) : nil)
            } label: {
                Label("Baigti darbą", systemImage: "flag")
            }
            .buttonStyle(LapasButtonStyle(kind: .stop))
            .disabled(blocked || readings.bad(day) || model.cmd.busy || pending)
        }
        .task { position.start(api: nil, machineId: day.machine.id) }
        .onDisappear { gate.open = false }
    }

    private func startedLine(_ stale: Bool) -> String {
        let day = stale ? DriverRules.dayShort(open.date) + " " : ""
        return "\(open.place) · pradėta \(day)\(DriverRules.clock(iso: open.startedAt))"
    }

    private func totalLine(future: Bool, long: Bool, worked: Int) -> String {
        if future { return "Pabaigos laikas dar neatėjo." }
        if long { return "Daugiau nei para nuo pradžios — nurodykite, kada iš tikrųjų baigta." }
        return "Bus įrašyta: \(DriverRules.durationLabel(worked))"
    }

    private func submit(clock: LapasClock, breakMinutes: Int?) {
        guard !pending else { return }
        var body = DriverEventInput(kind: "FINISH")
        body.tripId = open.id
        body.at = clock.iso
        body.odo = readings.odoValue
        body.hours = readings.hoursValue
        body.breakMinutes = breakMinutes
        body.haulRevision = haul?.revision
        let text = String(note.trimmingCharacters(in: .whitespaces).prefix(300))
        body.note = text.isEmpty ? nil : text
        let manual = clock.manual
        let event = body
        pending = true
        Task {
            var spot: LapasPosition?
            if !manual { spot = await self.position.settle() }
            if gate.open {
                let sent = await model.send(event, position: spot)
                if sent { onClose() }
            }
            pending = false
        }
    }
}
