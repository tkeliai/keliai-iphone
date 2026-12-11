import KeliaiKit
import SwiftUI

/// Dienos formos juodraštis: pradedamas nuo tos dienos kopijos, kurią žmogus matė atidaręs formą; su ja ir
/// siunčiama lapo versija — jei lapą per tą laiką pakeitė kitas, serveris atsako 409, o surinktas tekstas lieka.
struct LapasFormDraft {
    static let numberFields = ["fuel", "fuelOther"] + DriverRules.fluids

    let base: DriverDay
    /// Pagrindinis skaitiklis — eilutėje (kaip popieriuje); `false` — motovalandos.
    let primaryOdo: Bool
    /// Mašina su abiem skaitikliais: motovalandos rašomos vieną kartą dienai.
    let second: Bool
    let routes: Bool
    let rows: [DriverRow]
    /// Pirmos eilutės pradžia, kai ankstesnio parodymo nėra (naujas lapas): įrašoma ranka.
    let start0: String
    var values: [String: String]
    var note: String
    var fuelReading: String
    var secondEnd: String
    var wd: DriverWorkdayDraft
    var fluidsOpen: Bool
    var fuelOpen: Bool

    init(day: DriverDay, lockConfirmed: Bool) {
        base = day
        primaryOdo = day.machine.hasKm
        second = day.machine.meter == "BOTH"
        routes = day.machine.routes == true
        var initial: [String: String] = [:]
        for key in Self.numberFields { initial[key] = DriverRules.text(day.day?.value(key)) }
        values = initial
        note = day.day?.note ?? ""
        let fuelAt = primaryOdo ? day.day?.fuelOdo : day.day?.fuelHours
        fuelReading = DriverRules.text(fuelAt)
        secondEnd = second ? DriverRules.text(day.day?.hours) : ""
        let saved = DriverRules.initialRows(day: day, lockConfirmed: lockConfirmed, primaryOdo: primaryOdo)
        rows = saved
        let last = primaryOdo ? day.lastOdo : day.lastHours
        var start = ""
        if last == nil, let first = saved.first, let e = DriverRules.reading(first.end).value,
           let d = DriverRules.distance(first.distance).value {
            start = DriverRules.text(DriverRules.round1(e - d))
        }
        start0 = start
        wd = DriverWorkdayDraft(day.workday)
        fluidsOpen = DriverRules.fluids.contains { day.day?.value($0) != nil }
        fuelOpen = Self.numberFields.contains { day.day?.value($0) != nil } || fuelAt != nil
    }

    var last: Double? { primaryOdo ? base.lastOdo : base.lastHours }
    var unit: String { primaryOdo ? "km" : "mv" }
    var startLabel: String {
        primaryOdo ? "Spidometro parodymas darbo pradžioje" : "Motovalandų skaitiklio parodymas darbo pradžioje"
    }
    var endLabel: String {
        primaryOdo ? "Spidometro parodymas grįžus, km" : "Motovalandų skaitiklio parodymas grįžus"
    }
    var fuelLabel: String {
        primaryOdo ? "Spidometro parodymas kuro pylimo metu" : "Motovalandų skaitiklio parodymas kuro pylimo metu"
    }

    func parsed(_ key: String) -> DriverNumber { DriverRules.litres(values[key] ?? "") }
    func filled(_ key: String) -> String { (values[key] ?? "").trimmingCharacters(in: .whitespaces) }

    var fuelAt: DriverNumber { DriverRules.reading(fuelReading) }
    var hoursEnd: DriverNumber { DriverRules.reading(secondEnd) }
    var lowSecond: Bool {
        guard second, let end = hoursEnd.value, let last = base.lastHours else { return false }
        return end < last
    }

    /// Pirmos eilutės pradžia: ankstesnis parodymas arba ranka įrašytas.
    func first(_ start: String) -> Double? { last ?? DriverRules.reading(start).value }
    func firstBad(_ start: String) -> Bool { last == nil && DriverRules.reading(start).isInvalid }

    var fluidsBad: Bool { DriverRules.fluids.contains { parsed($0).isInvalid } }
    var fuelBad: Bool { parsed("fuel").isInvalid || parsed("fuelOther").isInvalid || fuelAt.isInvalid || fluidsBad }
    var fluidsFilled: Bool { DriverRules.fluids.contains { !filled($0).isEmpty } }

    /// Dienos laukų klaidos (ne įrašų): dėl jų neįrašomas ir naujas įrašas — išsaugoma visa diena.
    var dayBad: Bool {
        Self.numberFields.contains { parsed($0).isInvalid } || (base.workday != nil && wd.bad) || fuelAt.isInvalid
            || hoursEnd.isInvalid || lowSecond
    }

    var bad: Bool {
        if dayBad || firstBad(start0) { return true }
        let links = DriverRules.chain(rows, first: first(start0)).links
        for (i, row) in rows.enumerated() where DriverRules.rowBad(row, links[i]) { return true }
        return false
    }

    var fuelSummary: String {
        var parts: [String] = []
        if !filled("fuel").isEmpty { parts.append("\(filled("fuel")) l") }
        if !filled("fuelOther").isEmpty { parts.append("iš kitur \(filled("fuelOther")) l") }
        if fluidsFilled { parts.append("tepalai") }
        return parts.isEmpty ? "neįrašyta" : parts.joined(separator: " · ")
    }

    /// Visos dienos išsaugojimo kūnas. `fill` — „Kaip …" kopijos valandos, jei diena dar tuščia.
    func input(rows next: [DriverRow], start0 nextStart: String, fill: Int) -> DriverDayInput {
        let chain = DriverRules.chain(next, first: first(nextStart))
        // Dienos parodymas — paskutinės eilutės „grįžus" (kaip popieriniame lape).
        let reading = chain.dayEnd ?? (primaryOdo ? base.day?.odo : base.day?.hours)
        var fields = DriverDayFields(date: base.date)
        for key in Self.numberFields { fields.set(key, parsed(key).value) }
        fields.odo = primaryOdo ? reading : base.day?.odo
        fields.hours = primaryOdo ? (second ? hoursEnd.value : base.day?.hours) : reading
        fields.fuelOdo = primaryOdo ? fuelAt.value : base.day?.fuelOdo
        fields.fuelHours = primaryOdo ? base.day?.fuelHours : fuelAt.value
        let text = note.trimmingCharacters(in: .whitespaces)
        fields.note = text.isEmpty ? nil : text
        var trips: [DriverTripInput] = []
        for (i, row) in next.enumerated() {
            guard let place = row.place else { continue }
            let link = chain.links[i]
            let saved = DriverRules.distance(row.distance).value
            // Rida / motovalandos — skirtumas tarp parodymų; nekeičiamoms eilutėms — kaip buvo.
            var distance: Double?
            if row.fixed {
                distance = saved
            } else if let diff = link.diff {
                distance = diff
            } else if row.end.trimmingCharacters(in: .whitespaces).isEmpty {
                distance = saved
            }
            trips.append(DriverTripInput(
                id: row.tripId, siteId: place.siteId, activityId: place.activityId,
                activityDetail: place.activityDetail, text: place.text, minutes: DriverRules.minutes(row.hours),
                distance: distance, labourMinutes: DriverRules.minutes(row.labour)))
        }
        let kept = Set(next.compactMap(\.tripId))
        let deleted = base.trips.filter { !$0.open && !kept.contains($0.id) }.map(\.id)
        // v72: dienos valandos — tik jei žmogus jas keitė; `expected` — ką forma matė.
        let workday = base.workday.flatMap { wd.request(expected: $0.minutes, fill: fill) }
        return DriverDayInput(machineId: base.machine.id, version: base.version, day: fields, trips: trips,
                              deletedTripIds: deleted, workday: workday)
    }
}

/// Kur įrašas: naujas (į vietą `index`, gal su pasiūlyta vieta) arba esamas (`key`).
struct LapasEntryTarget: Identifiable {
    let id = UUID()
    var key: String?
    var index = 0
    var place: DriverPlace?
    var hint: String?
}

/// „Dienos pildymo forma" — pagrindinis įvedimas: dienos eilutės ranka.
struct LapasFormTab: View {
    let model: LapasDayModel
    let day: DriverDay
    @State private var draft: LapasFormDraft
    @State private var entry: LapasEntryTarget?
    @State private var correctTrip: LapasTripRef?

    init(model: LapasDayModel, day: DriverDay) {
        self.model = model
        self.day = day
        _draft = State(initialValue: LapasFormDraft(day: day, lockConfirmed: !model.me.canConfirm))
    }

    private var cmd: LapasCommand { model.cmd }
    private var base: DriverDay { draft.base }
    private var rows: [DriverRow] { draft.rows }
    private var outdated: Bool { day.version != base.version }
    private var off: Bool { !day.editable || cmd.busy }
    private var running: DriverTrip? { day.trips.first(where: { $0.open }) }

    private var showHours: Bool {
        guard let workday = base.workday else { return true }
        return rows.count > 1 || !workday.otherMachines.isEmpty
    }

    /// Reiso laiką taiso ir darbų vadovas grąžintam reisui atidarytame lape.
    private func canFixHaul(_ r: DriverRow) -> Bool {
        guard r.haul, !r.confirmed, r.tripId != nil else { return false }
        return day.editable || (r.returned != nil && model.me.isStaff && day.status == "OPEN")
    }

    private func canEdit(_ r: DriverRow) -> Bool { (day.editable && !r.locked) || canFixHaul(r) }
    private func canDelete(_ r: DriverRow) -> Bool { day.editable && !r.locked && !r.haul && !r.confirmed }

    private var blocked: String {
        if !day.editable { return day.reason ?? "Šios dienos keisti negalima." }
        if outdated { return "Lapą ką tik pakeitė kitas žmogus. Uždarykite langą ir paspauskite „Atnaujinti“." }
        if draft.dayBad {
            return "Formoje yra klaida (darbo valandos, kuras ar tepalai) — pataisykite ją, tada įrašykite."
        }
        return ""
    }

    private var copyable: [DriverPreviousTrip] {
        let active = Set((day.activities ?? []).map(\.id))
        return (base.previous?.trips ?? []).filter { t in
            guard let id = t.activityId, !id.isEmpty else { return true }
            return active.contains(id)
        }
    }

    /// Išsaugoma visa diena; pavykus forma persikuria iš naujų duomenų (nauji eilučių id ir lapo versija).
    private func save(_ next: [DriverRow], _ start0: String, fill: Int = 0) async -> Bool {
        guard let api = model.session.api else { return false }
        let body = draft.input(rows: next, start0: start0, fill: fill)
        let path = "/api/driver/day/\(base.date)"
        let done = await cmd.run("Išsaugota.") {
            try await api.run("PUT", path, body: body)
        }
        guard done != nil else { return false }
        await model.load(date: base.date)
        model.formKey += 1
        return true
    }

    private func open(_ target: LapasEntryTarget) {
        cmd.clearError()
        entry = target
    }

    private func copyPrevious() {
        // Nukopijuotos eilutės išsaugomos iš karto (kaip ir įrašas iš lango).
        let copied = copyable.map { t in
            DriverRow(key: "n" + UUID().uuidString,
                      place: DriverPlace.saved(site: t.site, activityId: t.activityId, activityDetail: t.activityDetail,
                                               text: t.text),
                      hours: DriverRules.hoursText(t.minutes), labour: DriverRules.hoursText(t.labourMinutes))
        }
        let minutes = copyable.reduce(0) { $0 + ($1.minutes ?? 0) }
        if base.workday != nil, minutes > 0 { draft.wd.fillHours(minutes) }
        let start0 = draft.start0
        Task { _ = await save(copied, start0, fill: minutes) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            top
            if let workday = base.workday { workdayBlock(workday) }
            LapasLabel("Kur dirbta")
            if let running {
                NoticeText(text: "Vyksta: \(running.place) nuo \(DriverRules.clock(iso: running.startedAt)) — užbaikite skirtuke „Mygtukais“.")
            }
            entries
            if day.editable { entryActions }
            if draft.second { secondMeter }
            fuel
            LapasField(label: "Pastaba", text: $draft.note, disabled: off)
                .onChange(of: draft.note) { _, value in
                    if value.count > 300 { draft.note = String(value.prefix(300)) }
                }
            if day.editable {
                Button {
                    let start0 = draft.start0
                    Task { _ = await save(rows, start0) }
                } label: {
                    Label("Išsaugoti", systemImage: "checkmark")
                }
                .buttonStyle(LapasButtonStyle(kind: .primary))
                .disabled(off || draft.bad || outdated)
            }
        }
        .sheet(item: $entry) { target in
            LapasEntrySheet(
                session: model.session, form: draft, target: target, day: day, showHours: showHours,
                busy: cmd.busy, blocked: blocked, error: cmd.error,
                canDelete: canDelete, canFixHaul: canFixHaul,
                save: { next, start in await save(next, start) },
                onFixHaul: { id in
                    entry = nil
                    correctTrip = LapasTripRef(id: id)
                },
                onClose: { entry = nil })
        }
        .sheet(item: $correctTrip) { trip in
            LapasHaulTripCorrection(model: model, day: day, id: trip.id) { correctTrip = nil }
        }
    }

    @ViewBuilder private var top: some View {
        if !day.editable, let reason = day.reason { NoticeText(text: reason) }
        if outdated {
            LapasCard(warn: true) {
                LapasHint("Lapą ką tik pakeitė kitas žmogus (arba jūs kitame lange). Kad išsaugotumėte, atnaujinkite — tai, ką čia surinkote ir neišsaugojote, teks įvesti iš naujo.")
                Button("Atnaujinti") { model.formKey += 1 }
                    .buttonStyle(LapasButtonStyle())
            }
        }
        if let error = cmd.error, entry == nil { ErrorBanner(message: error) }
        if let notice = cmd.notice { LapasSaved(text: notice) }
    }

    // MARK: Darbo diena

    private func otherMachinesText(_ workday: DriverWorkday) -> String {
        let list = workday.otherMachines.map { o in
            o.places.isEmpty ? o.machine : "\(o.machine) (\(o.places.joined(separator: ", ")))"
        }
        return "Tą dieną dar dirbta: \(list.joined(separator: "; ")). Valandos išdalijamos visoms dienos eilutėms."
    }

    private func timesheetText(_ workday: DriverWorkday) -> String {
        let list = workday.timesheet.map { e in
            let status = DriverRules.timesheetStatus[e.status] ?? e.status
            return "\(e.site) \(DriverRules.durationLabel(e.minutes)) (\(status)\(e.fromWaybill ? "" : ", įrašė DV"))"
        }
        return "Žiniaraštyje: " + list.joined(separator: ", ")
    }

    @ViewBuilder private func workdayBlock(_ workday: DriverWorkday) -> some View {
        let employee = workday.employee ?? ""
        let label = model.me.isStaff && !employee.isEmpty ? "\(employee) — darbo valandos per dieną"
            : "Mano darbo valandos per dieną"
        LapasCard {
            LapasHoursStepper(label: label, value: draft.wd.values.hours, disabled: off, quick: [6, 7, 8, 9, 10, 11]) {
                draft.wd.setHours($0)
            }
            HStack(spacing: 8) {
                LapasField(label: "Darbo pradžia",
                           text: Binding(get: { draft.wd.values.start }, set: { draft.wd.setStart($0) }),
                           bad: draft.wd.startBad, placeholder: "08:00", keyboard: .numbersAndPunctuation,
                           disabled: off)
                LapasField(label: "Pabaiga",
                           text: Binding(get: { draft.wd.values.end }, set: { draft.wd.setEnd($0) }),
                           bad: draft.wd.endBad, placeholder: "17:00", keyboard: .numbersAndPunctuation,
                           disabled: off)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Pietų pertrauka").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                LapasSeg(options: draft.wd.pauses.map { ($0, DriverWorkdayDraft.pauseLabel($0)) },
                         selection: draft.wd.values.pause, disabled: off) {
                    draft.wd.setPause($0)
                }
            }
            LapasHint(draft.wd.summary, bad: draft.wd.bad)
            if !workday.otherMachines.isEmpty { LapasHint(otherMachinesText(workday)) }
            if !workday.timesheet.isEmpty { LapasHint(timesheetText(workday)) }
        }
    }

    // MARK: Įrašai

    private func facts(_ r: DriverRow, _ c: DriverLink) -> String {
        var parts: [String] = []
        if let diff = c.diff {
            parts.append("+\(DriverRules.lt(diff, 1)) \(draft.unit)")
        } else if r.fixed, !r.distance.trimmingCharacters(in: .whitespaces).isEmpty {
            parts.append("\(r.distance) \(DriverRules.distanceLabel(r.distanceUnit))")
        }
        if let end = c.end.value { parts.append("grįžus \(DriverRules.lt(end, 1))") }
        if showHours, let minutes = DriverRules.minutes(r.hours), minutes != 0 {
            parts.append(DriverRules.durationLabel(minutes))
        }
        if !r.labour.isEmpty { parts.append("rankomis \(r.labour) val.") }
        if !r.fixed, c.end == .empty { parts.append("parodymas grįžus neįrašytas") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var entries: some View {
        if !rows.isEmpty {
            let links = DriverRules.chain(rows, first: draft.first(draft.start0)).links
            VStack(spacing: 6) {
                ForEach(rows.indices, id: \.self) { i in
                    let r = rows[i]
                    let editable = canEdit(r)
                    if i > 0, editable, !r.fixed, !off {
                        Button {
                            open(LapasEntryTarget(index: i))
                        } label: {
                            Label("Įterpti", systemImage: "plus").font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Įterpti įrašą prieš \(i + 1)-ą")
                    }
                    Button {
                        open(LapasEntryTarget(key: r.key, index: i))
                    } label: {
                        entryRow(i, r, links[i], editable: editable)
                    }
                    .buttonStyle(.plain)
                    .disabled(!editable || cmd.busy)
                }
            }
        }
    }

    private func entryRow(_ i: Int, _ r: DriverRow, _ c: DriverLink, editable: Bool) -> some View {
        let trip = r.tripId.flatMap { id in base.trips.first(where: { $0.id == id }) }
        let to = r.place?.title ?? "—"
        var from: String?
        if draft.routes, r.place?.isActivity != true {
            let text = DriverRules.rowFrom(rows, i, trips: base.trips, startPlace: base.startPlace) ?? "…"
            // Dirbta ten pat, kur buvo (iš 2641 į 2641), — tik vieta.
            if text != to { from = text }
        }
        let bad = DriverRules.rowBad(r, c)
        let line = facts(r, c)
        return HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 0) {
                if let started = trip?.startedAt {
                    Text(DriverRules.clock(iso: started))
                    Text(DriverRules.clock(iso: trip?.endedAt))
                } else {
                    Text(String(i + 1)).font(.subheadline.weight(.bold))
                }
            }
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Theme.muted)
            .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if let trip { LapasTripKindIcon(trip: trip) }
                    Text(to).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                }
                if let from { Text("iš \(from)").font(.caption).foregroundStyle(Theme.muted) }
                if !line.isEmpty { Text(line).font(.caption).foregroundStyle(Theme.muted) }
                if let returned = r.returned {
                    Label("Darbų vadovas: „\(returned)“ — paspauskite ir pataisykite.", systemImage: "arrow.uturn.backward")
                        .font(.caption)
                        .foregroundStyle(Theme.error)
                } else if let trip {
                    LapasTripStatus(trip: trip)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if r.locked {
                Label("DV", systemImage: "checkmark.circle").font(.caption.weight(.semibold)).foregroundStyle(Theme.done)
            } else if editable {
                Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
            }
        }
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(bad ? Theme.error : Theme.border))
    }

    @ViewBuilder private var entryActions: some View {
        let empty = rows.isEmpty && running == nil
        if empty, let lastSite = base.lastSite {
            // Objektas kaip paskutinę darbo dieną (v70) — dažniausiai dirbama ten pat: vienas paspaudimas.
            LapasChosen(title: lastSite.label, trailing: "kaip paskutinę dieną", disabled: off) {
                open(LapasEntryTarget(index: 0, place: DriverPlace.site(lastSite),
                                      hint: "Kaip paskutinę darbo dieną. Jei dirbote kitur — paspauskite „Keisti“."))
            }
        }
        Button {
            open(LapasEntryTarget(index: rows.count))
        } label: {
            Label(rows.isEmpty ? "Naujas įrašas" : "Pridėti įrašą", systemImage: "plus")
        }
        .buttonStyle(LapasButtonStyle())
        .disabled(off)
        if empty, let previous = base.previous {
            if !copyable.isEmpty {
                Button("Kaip \(DriverRules.md(previous.date))") { copyPrevious() }
                    .buttonStyle(LapasButtonStyle(kind: .ghost))
                    .disabled(off || draft.dayBad)
            }
            if copyable.count < previous.trips.count {
                LapasHint("Ankstesnės dienos eilutės su neaktyvia darbo rūšimi nekopijuojamos.")
            }
        }
    }

    // MARK: Antras skaitiklis, kuras

    private var secondHint: String {
        if draft.lowSecond { return "Mažiau nei parodymas darbo pradžioje (\(DriverRules.lt(base.lastHours, 1)))." }
        if let end = draft.hoursEnd.value, let last = base.lastHours {
            return "Skirtumas: +\(DriverRules.lt(DriverRules.round1(end - last), 1)) mv"
        }
        return "Ši mašina turi ir motovalandų skaitiklį — jo parodymas rašomas kartą per dieną."
    }

    private var secondMeter: some View {
        LapasCard {
            HStack {
                Text("Motovalandų skaitiklio parodymas darbo pradžioje").font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(DriverRules.lt(base.lastHours, 1)).font(.body.weight(.bold))
            }
            LapasField(label: "Motovalandų skaitiklio parodymas grįžus", text: $draft.secondEnd, hint: secondHint,
                       bad: draft.lowSecond || draft.hoursEnd.isInvalid, placeholder: "—", keyboard: .decimalPad,
                       disabled: off)
        }
    }

    private func number(_ key: String, _ label: String, hint: String? = nil) -> some View {
        LapasField(label: label,
                   text: Binding(get: { draft.values[key] ?? "" }, set: { draft.values[key] = $0 }),
                   hint: hint, bad: draft.parsed(key).isInvalid, keyboard: .decimalPad, disabled: off)
    }

    @ViewBuilder private var fuel: some View {
        // Klaidingas laukas sutrauktoje dalyje nepaslepiamas — kitaip „Išsaugoti" neveiktų be matomos priežasties.
        let fuelShown = draft.fuelOpen || draft.fuelBad
        let fluidsShown = draft.fluidsOpen || draft.fluidsBad
        LapasFold(title: "Kuras ir tepalai", summary: draft.fuelSummary, bad: draft.fuelBad, open: fuelShown) {
            draft.fuelOpen = !fuelShown
        }
        if fuelShown {
            HStack(alignment: .top, spacing: 8) {
                number("fuel", "Kuras, l", hint: "sava kolonėlė")
                number("fuelOther", "Iš kitur, l", hint: "degalinė")
            }
            LapasField(label: draft.fuelLabel, text: $draft.fuelReading, hint: "Pildoma, jei tą dieną pylėte kurą.",
                       bad: draft.fuelAt.isInvalid, placeholder: "—", keyboard: .decimalPad, disabled: off)
            Button {
                draft.fluidsOpen = !fluidsShown
            } label: {
                Label("Tepalai, AdBlue" + (!fluidsShown && draft.fluidsFilled ? " — įrašyta" : ""),
                      systemImage: fluidsShown ? "chevron.up" : "chevron.down")
                    .font(.footnote.weight(.semibold))
            }
            .buttonStyle(.borderless)
            if fluidsShown {
                ForEach(DriverRules.fluids, id: \.self) { key in
                    number(key, "\(DriverRules.fluidLabels[key] ?? key), l")
                }
            }
        }
    }
}

/// Įrašo langas (v78): pirma vieta, tada parodymas grįžus; „Įrašyti" išsaugo visą dieną iš karto.
struct LapasEntrySheet: View {
    let session: LapasSession
    let form: LapasFormDraft
    let target: LapasEntryTarget
    let day: DriverDay
    let showHours: Bool
    let busy: Bool
    /// Kodėl išsaugoti dabar negalima (pvz. klaida kitame formos lauke); tuščia — galima.
    let blocked: String
    let error: String?
    let canDelete: (DriverRow) -> Bool
    let canFixHaul: (DriverRow) -> Bool
    let save: ([DriverRow], String) async -> Bool
    let onFixHaul: (String) -> Void
    let onClose: () -> Void
    @State private var draft: DriverRow
    @State private var placeStep: Bool
    @State private var start: String
    @State private var removing = false
    @State private var info = false

    init(session: LapasSession, form: LapasFormDraft, target: LapasEntryTarget, day: DriverDay, showHours: Bool,
         busy: Bool, blocked: String, error: String?, canDelete: @escaping (DriverRow) -> Bool,
         canFixHaul: @escaping (DriverRow) -> Bool, save: @escaping ([DriverRow], String) async -> Bool,
         onFixHaul: @escaping (String) -> Void, onClose: @escaping () -> Void) {
        self.session = session
        self.form = form
        self.target = target
        self.day = day
        self.showHours = showHours
        self.busy = busy
        self.blocked = blocked
        self.error = error
        self.canDelete = canDelete
        self.canFixHaul = canFixHaul
        self.save = save
        self.onFixHaul = onFixHaul
        self.onClose = onClose
        let existing = target.key.flatMap { key in form.rows.first(where: { $0.key == key }) }
        let row = existing ?? DriverRow(key: "n" + UUID().uuidString, place: target.place)
        _draft = State(initialValue: row)
        _placeStep = State(initialValue: row.place == nil)
        _start = State(initialValue: form.start0)
    }

    private var rows: [DriverRow] { form.rows }
    private var editing: DriverRow? { target.key.flatMap { key in rows.first(where: { $0.key == key }) } }
    private var index: Int {
        if let key = target.key, let i = rows.firstIndex(where: { $0.key == key }) { return i }
        return min(max(0, target.index), rows.count)
    }

    private var next: [DriverRow] {
        if editing != nil { return rows.map { $0.key == draft.key ? draft : $0 } }
        var list = rows
        list.insert(draft, at: index)
        return list
    }

    private func submit(_ list: [DriverRow], _ start0: String) {
        Task {
            if await save(list, start0) { onClose() }
        }
    }

    var body: some View {
        if placeStep {
            LapasSheet(title: form.routes ? "Į kur važiavote?" : "Kur dirbta?",
                       doneLabel: draft.place == nil ? "Atšaukti" : "Atgal",
                       onClose: {
                           if draft.place == nil { onClose() } else { placeStep = false }
                       }) {
                // Pildant šiandienos lapą — ir artimiausi objektai pagal telefono vietą (v70).
                if day.date == day.today {
                    LapasNearPlaces(session: session, day: day, onPick: pick)
                } else {
                    LapasPlaceList(day: day, near: nil, locating: false, onPick: pick)
                }
            }
        } else {
            details
        }
    }

    private func pick(_ place: DriverPlace) {
        draft.place = place
        placeStep = false
    }

    private func meterHint(_ c: DriverLink, _ after: DriverLink?, aboveNext: Bool) -> String {
        if c.low { return "Mažiau nei parodymas darbo pradžioje (\(DriverRules.lt(c.start, 1)))." }
        if aboveNext { return "Daugiau nei kito įrašo parodymas grįžus (\(DriverRules.lt(after?.end.value, 1)))." }
        if let diff = c.diff { return "Skirtumas: +\(DriverRules.lt(diff, 1)) \(form.unit)" }
        if draft.fixed, !draft.distance.trimmingCharacters(in: .whitespaces).isEmpty {
            return "Įrašyta: \(draft.distance) \(DriverRules.distanceLabel(draft.distanceUnit))"
        }
        return "Įrašius parodymą grįžus, skirtumas suskaičiuojamas pats."
    }

    private var infoText: String {
        let kind = form.primaryOdo ? "Čia rašomi kilometrai, kuriuos rodo spidometro skaitiklis."
            : "Šios mašinos darbas skaičiuojamas motovalandomis, todėl čia rašomas motovalandų skaitiklio parodymas."
        return "Popieriniame kelionės lape šis laukas vadinamas „spidometro parodymas“. \(kind) Parodymas darbo pradžioje paimamas pats — iš ankstesnės eilutės ar dienos; jums lieka įrašyti parodymą grįžus, o skirtumą programėlė suskaičiuoja."
    }

    private var details: some View {
        let list = next
        let i = index
        let fixed = draft.fixed
        let ownStart = i == 0 && form.last == nil && !fixed
        let links = DriverRules.chain(list, first: form.first(start)).links
        let c = links[i]
        let after: DriverLink? = i + 1 < links.count ? links[i + 1] : nil
        // Šio įrašo parodymas didesnis už kito įrašo parodymą grįžus — kitas taptų klaidingas.
        let aboveNext = after?.low == true && c.end.value != nil
        var othersBad = false
        for (n, row) in list.enumerated() where n != i && !(aboveNext && n == i + 1) {
            if DriverRules.rowBad(row, links[n]) { othersBad = true }
        }
        let bad = DriverRules.rowBad(draft, c) || form.firstBad(start) || aboveNext || othersBad
        let minutes = DriverRules.minutes(draft.hours) ?? 0
        let from = DriverRules.rowFrom(list, i, trips: form.base.trips, startPlace: form.base.startPlace)
        let nextStart = ownStart ? start : form.start0
        let meterBad = c.low || c.end.isInvalid || aboveNext
        return LapasSheet(title: editing == nil ? "Naujas įrašas" : "Įrašas \(i + 1)", doneLabel: "Atšaukti",
                          onClose: onClose) {
            Group {
                if form.routes, draft.place?.isActivity != true {
                    LapasHint("Iš \(from ?? "pradžios vieta nežinoma")")
                }
                LapasChosen(title: draft.place?.activityName ?? draft.place?.label ?? "—",
                            trailing: draft.locked || draft.haul ? "" : "Keisti",
                            disabled: busy || draft.locked || draft.haul) {
                    placeStep = true
                }
                if let hint = target.hint, target.key == nil, draft.place == target.place { LapasHint(hint) }
                if let returned = draft.returned {
                    Label("Darbų vadovas: „\(returned)“ — pataisykite ir įrašykite.", systemImage: "arrow.uturn.backward")
                        .font(.footnote)
                        .foregroundStyle(Theme.error)
                }
                if let detail = draft.place?.activityDetail {
                    LapasField(label: "Darbo aprašymas",
                               text: Binding(get: { detail }, set: { value in
                                   draft.place?.activityDetail = value
                                   draft.place?.text = value
                               }),
                               bad: detail.trimmingCharacters(in: .whitespaces).isEmpty,
                               disabled: busy || draft.locked)
                }
                if draft.haul, let id = draft.tripId, canFixHaul(draft) {
                    Button(draft.returned != nil ? "Taisyti grąžintą reisą" : "Taisyti reiso laiką") { onFixHaul(id) }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.borderless)
                }
            }
            LapasCard {
                HStack(spacing: 6) {
                    Text(form.startLabel).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        info.toggle()
                    } label: {
                        Image(systemName: "info.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Kas tai?")
                    if !ownStart {
                        Text(DriverRules.lt(c.start, 1)).font(.body.weight(.bold))
                    }
                }
                if info { LapasHint(infoText) }
                if ownStart {
                    LapasField(label: form.startLabel, text: $start, bad: form.firstBad(start), placeholder: "—",
                               keyboard: .decimalPad, disabled: busy)
                }
                LapasField(label: form.endLabel, text: $draft.end, hint: meterHint(c, after, aboveNext: aboveNext),
                           bad: meterBad, placeholder: "—", keyboard: .decimalPad, disabled: busy || fixed)
            }
            if form.base.workday != nil {
                if showHours, minutes != 0 {
                    LapasHint("Valandos šiame įraše: \(DriverRules.durationLabel(minutes)) (iš dienos valandų)")
                }
            } else {
                LapasHoursStepper(label: "Žmogaus darbo valandos per pamainą", value: draft.hours,
                                  disabled: busy || draft.locked, quick: [4, 6, 7, 8, 9, 10]) {
                    draft.hours = $0
                }
            }
            if othersBad { NoticeText(text: "Kitame dienos įraše yra klaida — pataisykite jį.") }
            if !blocked.isEmpty { NoticeText(text: blocked) }
            if let error { ErrorBanner(message: error) }
            if let editing, canDelete(editing) { remove(editing) }
        } footer: {
            Button {
                submit(list, nextStart)
            } label: {
                Label("Įrašyti", systemImage: "checkmark")
            }
            .buttonStyle(LapasButtonStyle(kind: .primary))
            .disabled(bad || !blocked.isEmpty || busy)
        }
    }

    @ViewBuilder private func remove(_ editing: DriverRow) -> some View {
        if removing {
            Text("Pašalinti šį įrašą?").font(.subheadline)
            Button {
                submit(rows.filter { $0.key != editing.key }, form.start0)
            } label: {
                Label("Taip, pašalinti", systemImage: "trash")
            }
            .buttonStyle(LapasButtonStyle(kind: .danger))
            .disabled(busy || !blocked.isEmpty)
            Button("Ne") { removing = false }
                .buttonStyle(.borderless)
        } else {
            Button {
                removing = true
            } label: {
                Label("Pašalinti įrašą", systemImage: "trash").font(.footnote.weight(.semibold))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Theme.error)
            .disabled(busy)
        }
    }
}
