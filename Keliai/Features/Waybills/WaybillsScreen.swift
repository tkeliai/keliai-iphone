import KeliaiKit
import SwiftUI

/// „Kelionės lapai" personalui (veb `/m/keliones-lapai`): dienos rodmenys ir kuras kiekvienai mašinai.
struct WaybillsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var list: WaybillDayList?
    @State private var loading = false
    @State private var error: String?
    @State private var search = ""
    @State private var showOther = false
    @State private var editing: WaybillDayRow?
    @State private var view = "fill"
    @State private var pending = 0
    @State private var notice: String?

    /// Su vairuotojų moduliu rodmenis pildo „Kelionės lapas" — senos formos čia nebėra (kaip vebe).
    private var staffLapas: Bool { app.has("drivers") }
    private var shownView: String { staffLapas ? "day" : view }

    private var loadKey: String { "\(app.date.description)|\(app.revision)" }

    private func matches(_ row: WaybillDayRow) -> Bool {
        let s = search.trimmingCharacters(in: .whitespaces).lowercased()
        if s.isEmpty { return true }
        let m = row.machine
        return [m.code, m.name, m.plate, m.typeName, row.driver].compactMap { $0 }
            .contains { $0.lowercased().contains(s) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ModuleDayBar(untilToday: true)
                if app.has("drivers") {
                    Button {
                        dismiss()
                        app.space = .lapas
                    } label: {
                        HStack {
                            Image(systemName: "steeringwheel").foregroundStyle(Theme.primary)
                            Text(pending > 0 ? "Laukia patvirtinimo: \(pending)" : "Kelionės lapas (vairuotojams)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.text)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted)
                        }
                        .moduleCard()
                    }
                    .buttonStyle(.plain)
                }
                if !staffLapas {
                    Segmented(options: [("fill", "Pildymas"), ("day", "Diena · visos mašinos")], selection: $view)
                }
                if let notice { NoticeText(text: notice) }
                if let error { ErrorBanner(message: error) { Task { await load() } } }
                if let list {
                    if shownView == "fill" { fill(list) } else { overview(list) }
                } else if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(24)
                }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Kelionės lapai")
        .task(id: loadKey) { await load() }
        .task { await loadPending() }
        .sheet(item: $editing) { row in
            WaybillDaySheet(row: row, date: app.date.description, onConflict: { text in
                // 409: duomenys pasikeitė — forma uždaroma, sąrašas perkraunamas (kaip vebe).
                notice = text
                Task { await load() }
            }, onDone: { ok in
                if ok { notice = nil }
                Task { await load() }
                if ok { app.changed() }
            })
        }
    }

    // MARK: - Pildymas

    @ViewBuilder
    private func fill(_ list: WaybillDayList) -> some View {
        TextField("Ieškoti: kodas, pavadinimas, valst. Nr.…", text: $search)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .moduleField()
        let rows = list.machines.filter(matches)
        let mine = rows.filter(\.mine)
        let other = rows.filter { !$0.mine }
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        if rows.isEmpty {
            ModuleEmpty(title: "Technikos nerasta.")
        }
        if !mine.isEmpty {
            Text("Mano objektų technika").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
            ForEach(mine) { row in machineRow(row) }
        }
        if !other.isEmpty {
            if searching || mine.isEmpty || showOther {
                Text("Kita technika").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                ForEach(other) { row in machineRow(row) }
            } else {
                Button("Kita technika (\(other.count))") { showOther = true }
                    .buttonStyle(PillButtonStyle())
            }
        }
    }

    private func machineRow(_ row: WaybillDayRow) -> some View {
        let m = row.machine
        let summary = WaybillRules.summary(row.day)
        var info = [m.typeName]
        if let driver = row.day?.driver?.name ?? row.driver { info.append(driver) }
        if row.waybillId == nil { info.append("lapo dar nėra") }
        return Button {
            editing = row
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        if let code = m.code {
                            Text(code).font(.subheadline.bold()).foregroundStyle(Theme.primary)
                        }
                        Text(m.name).font(.subheadline).foregroundStyle(Theme.text).lineLimit(1)
                        if let plate = m.plate {
                            Text(plate).font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                    Text(info.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
                if row.closed {
                    Image(systemName: "lock.fill").font(.caption).foregroundStyle(Theme.muted)
                }
                Text(summary.isEmpty ? "įvesti" : summary)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(summary.isEmpty ? Theme.primary : Theme.text)
                    .multilineTextAlignment(.trailing)
            }
            .moduleCard()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Diena · visos mašinos

    @ViewBuilder
    private func overview(_ list: WaybillDayList) -> some View {
        let rows = list.rows ?? []
        if let t = list.totals {
            Text(totalsLine(t))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
                .moduleCard()
        }
        if rows.isEmpty {
            ModuleEmpty(title: "Technikos nerasta.")
        }
        ForEach(rows) { r in
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(r.machine.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer(minLength: 0)
                    if let active = r.active {
                        ModuleBadge(text: active ? "Vyksta" : "Baigta", color: active ? Theme.done : Theme.muted)
                    }
                }
                if let drivers = r.drivers, !drivers.isEmpty {
                    Text(drivers.joined(separator: ", ")).font(.caption).foregroundStyle(Theme.muted)
                }
                ForEach((r.work ?? []).indices, id: \.self) { i in
                    let w = (r.work ?? [])[i]
                    Text((w.site.map { "\($0.code) · " } ?? "") + w.text).font(.caption).foregroundStyle(Theme.text)
                }
                Text(activityLine(r))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            .moduleCard()
        }
    }

    private func totalsLine(_ t: WaybillDayList.Totals) -> String {
        var parts: [String] = []
        if let v = t.machines { parts.append("Mašinų \(v)") }
        if let v = t.minutes { parts.append("Dirbta \(Format.hours(v)) val.") }
        if let v = t.distance { parts.append("Rida \(WaybillRules.show(v, digits: 1)) km") }
        if let v = t.motoHours { parts.append("Motovalandos \(WaybillRules.show(v, digits: 1))") }
        if let v = t.fuelIn { parts.append("Kuro gauta \(WaybillRules.show(v)) l") }
        return parts.joined(separator: " · ")
    }

    private func activityLine(_ r: WaybillDayActivity) -> String {
        var parts: [String] = []
        if let start = r.startedAt {
            let end: String = r.endedAt.map { IsoStamp.time($0) } ?? "…"
            parts.append("\(IsoStamp.time(start))–\(end)")
        }
        if let v = r.minutes { parts.append("Dirbta \(Format.hours(v)) val.") }
        if let v = r.distance { parts.append("\(WaybillRules.show(v, digits: 1)) km") }
        if let v = r.motoHours { parts.append("\(WaybillRules.show(v, digits: 1)) mv") }
        if let v = r.fuelIn { parts.append("Kuro gauta \(WaybillRules.show(v)) l") }
        return parts.joined(separator: " · ")
    }

    // MARK: - Duomenys

    private func load() async {
        let date = app.date.description
        loading = true
        do {
            let l: WaybillDayList = try await app.api.get("/api/waybills/day", query: ["date": date])
            if date == app.date.description {
                list = l
                error = nil
            }
        } catch {
            app.handle(error)
            if date == app.date.description {
                list = nil
                self.error = moduleMessage(error)
            }
        }
        loading = false
    }

    private func loadPending() async {
        guard app.has("drivers") else { return }
        // „Kelionės lapo" API reikalauja `X-Keliai-Lapas` (kitaip 401); čia — personalo sesija.
        let lapas = app.api.adding(headers: ["X-Keliai-Lapas": DriverRules.lapasVersion, "X-Keliai-Staff": "1",
                                             "X-Keliai-Lapas-Screen": "system"])
        if let me = try? await lapas.get("/api/driver/me", as: StaffWaybillMe.self) { pending = me.pending ?? 0 }
    }
}

/// Dienos lapas vienai mašinai: rodmenys, kuras, tepalai, pastaba.
private struct WaybillDaySheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let row: WaybillDayRow
    let date: String
    /// 409 — kažkas jau pakeitė: forma uždaroma, tėvas parodo pranešimą ir perkrauna.
    let onConflict: (String) -> Void
    /// Kviečiama po bandymo įrašyti (pavyko ar ne — sąrašas perkraunamas).
    let onDone: (Bool) -> Void

    @State private var texts: [WaybillField: String] = [:]
    @State private var note = ""
    @State private var fluids = false
    @State private var saving = false
    @State private var error: String?
    @State private var ready = false

    private var closed: Bool { row.closed }
    private var meter: String? { row.machine.meter }
    private var showKm: Bool { WaybillRules.hasKm(meter) }
    private var showMoto: Bool { meter == nil || WaybillRules.hasMoto(meter) }

    private func parsed(_ field: WaybillField) -> WaybillRules.Parsed {
        WaybillRules.parse(texts[field] ?? "", field: field)
    }

    private func below(_ field: WaybillField, _ last: Double?) -> Bool {
        if case let .value(v) = parsed(field), let last, v < last { return true }
        return false
    }

    private var invalid: Bool {
        WaybillField.allCases.contains { parsed($0) == .invalid }
            || below(.odo, row.lastOdo) || below(.hours, row.lastHours)
    }

    var body: some View {
        NavigationStack {
            Form {
                if closed {
                    Section { NoticeText(text: "Šio mėnesio lapas uždarytas — keisti negalima.") }
                }
                if let error {
                    Section { ErrorBanner(message: error) }
                }
                Section {
                    if showKm { meterField(.odo, "Spidometro parodymas grįžus, km", row.lastOdo) }
                    if showMoto { meterField(.hours, "Motovalandų parodymas grįžus", row.lastHours) }
                }
                Section {
                    numberField(.fuel, "Kuras, l")
                    numberField(.fuelOther, "Iš kitur, l")
                } footer: {
                    Text("Iš kitur: degalinė, kita mašina")
                }
                Section {
                    DisclosureGroup("Tepalai, AdBlue", isExpanded: $fluids) {
                        ForEach(WaybillField.fluids, id: \.self) { f in
                            numberField(f, "\(f.fluidLabel), l")
                        }
                    }
                }
                Section("Pastaba") {
                    TextField("Pastaba", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                        .onChange(of: note) { _, value in
                            if value.count > 300 { note = String(value.prefix(300)) }
                        }
                }
            }
            .disabled(closed || saving)
            .navigationTitle(row.machine.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() }.disabled(saving) }
                if !closed {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(saving ? "Saugoma…" : "Išsaugoti") { Task { await save() } }
                            .disabled(saving || invalid)
                    }
                }
            }
            .onAppear(perform: prepare)
        }
        .interactiveDismissDisabled(saving)
    }

    private func binding(_ field: WaybillField) -> Binding<String> {
        Binding(get: { texts[field] ?? "" }, set: { texts[field] = $0 })
    }

    private func numberField(_ field: WaybillField, _ title: String) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer(minLength: 8)
            TextField("0", text: binding(field))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
                // Netinkamas skaičius — raudonai; įrašyti neleidžiama.
                .foregroundStyle(parsed(field) == .invalid ? Theme.error : Theme.text)
        }
    }

    private func meterField(_ field: WaybillField, _ title: String, _ last: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            numberField(field, title)
            if let last {
                if below(field, last) {
                    Text("Mažiau nei paskutinis rodmuo (\(WaybillRules.show(last, digits: 1))).")
                        .font(.caption)
                        .foregroundStyle(Theme.error)
                } else if case let .value(v) = parsed(field) {
                    Text("Paskutinis: \(WaybillRules.show(last, digits: 1)) +\(WaybillRules.show(v - last, digits: 1))")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                } else {
                    Text("Paskutinis: \(WaybillRules.show(last, digits: 1))").font(.caption).foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        guard let day = row.day else { return }
        for f in WaybillField.allCases { texts[f] = WaybillRules.text(day.value(f)) }
        note = day.note ?? ""
        fluids = WaybillField.fluids.contains { day.value($0) != nil }
    }

    private func save() async {
        guard !saving, !invalid, !closed else { return }
        var values: [WaybillField: Double] = [:]
        for f in WaybillField.allCases {
            if case let .value(v) = parsed(f) { values[f] = v }
        }
        saving = true
        error = nil
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            var id = row.waybillId
            if id == nil {
                let created: WaybillRef = try await app.api.send(
                    "POST", "/api/waybills", body: WaybillCreateInput(machineId: row.machine.id, month: String(date.prefix(7))))
                id = created.id
            }
            let input = WaybillDayInput(date: date, values: values, driverId: row.day?.driver?.id,
                                        note: trimmed.isEmpty ? nil : trimmed, expected: row.day?.updatedAt)
            try await app.api.run("PUT", "/api/waybills/\(id ?? "")/day", body: input)
            onDone(true)
            dismiss()
        } catch {
            app.handle(error)
            if (error as? APIError)?.status == 409 {
                saving = false
                onConflict(moduleMessage(error))
                dismiss()
                return
            }
            self.error = moduleMessage(error)
            onDone(false)
        }
        saving = false
    }
}
