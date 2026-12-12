import KeliaiKit
import SwiftUI

private enum MachineEditor: Identifiable {
    case note
    case resolve(MachineConditionNote)
    case repair(MachineRepairRow?)

    var id: String {
        switch self {
        case .note: "note"
        case let .resolve(n): "resolve-\(n.id)"
        case let .repair(r): "repair-\(r?.id ?? "new")"
        }
    }
}

/// Mašinos kortelė (`MachineDialog`): pastabos ir remontai; skirstančiam techniką — ir mašinos duomenys.
struct MachineCardScreen: View {
    @Environment(AppModel.self) private var app

    let board: MachineryBoard
    let machine: BoardMachine
    /// Kažkas pakeista — technikos sąrašas perkraunamas.
    let onChanged: () -> Void

    @State private var tab = "condition"
    @State private var condition: MachineCondition?
    @State private var loadError: String?
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?
    @State private var editor: MachineEditor?

    private var subtitle: String {
        [machine.code, machine.typeName, MachineryRules.statusLabel(machine.status)]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func site(_ id: String) -> String {
        board.sites.first(where: { $0.id == id }).map { "\($0.code) · \($0.name)" } ?? "—"
    }

    var body: some View {
        List {
            Section {
                Text(subtitle).font(.footnote).foregroundStyle(Theme.muted)
                if board.canAssign {
                    Segmented(options: [("condition", "Pastabos ir remontai"), ("card", "Mašinos duomenys")],
                              selection: $tab)
                }
                if let notice { NoticeText(text: notice) }
                if let error { ErrorBanner(message: error) }
            }
            if tab == "card" && board.canAssign {
                MachineDataForm(board: board, machine: machine) { text in
                    if !text.isEmpty {
                        notice = text
                        error = nil
                    }
                    onChanged()
                }
            } else {
                conditionSections
                assignments
            }
        }
        .navigationTitle(machine.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: machine.id) { await load() }
        .sheet(item: $editor) { item in
            switch item {
            case .note:
                MachineNoteSheet(machineId: machine.id) { await reload() }
            case let .resolve(note):
                MachineResolveSheet(note: note) { await reload() }
            case let .repair(repair):
                MachineRepairSheet(machineId: machine.id, repair: repair) { await reload() }
            }
        }
    }

    // MARK: Pastabos ir remontai

    @ViewBuilder
    private var conditionSections: some View {
        if let loadError {
            Section { ErrorBanner(message: loadError) { Task { await load() } } }
        } else if let c = condition {
            Section {
                Button("Pranešti apie mašiną") { editor = .note }
                if c.canManage {
                    Button("Remontas / neprieinama") { editor = .repair(nil) }
                }
            } header: {
                Text("Pastabos ir remontai")
            }
            .disabled(busy)
            Section {
                if c.notes.isEmpty {
                    Text("Pranešimų nėra.").font(.footnote).foregroundStyle(Theme.muted)
                }
                ForEach(c.notes) { n in
                    noteRow(n, c)
                }
            } header: {
                Text("Pastabos ir gedimai")
            }
            Section {
                if c.repairs.isEmpty {
                    Text("Remontų nėra.").font(.footnote).foregroundStyle(Theme.muted)
                }
                ForEach(c.repairs) { r in
                    repairRow(r, c)
                }
            } header: {
                Text("Remontai ir neprieinamumas")
            }
        } else {
            Section { ProgressView().frame(maxWidth: .infinity) }
        }
    }

    private func isOpen(_ n: MachineConditionNote) -> Bool { n.resolvedAt == nil }

    private func resolvedText(_ n: MachineConditionNote) -> String {
        var parts: [String] = ["Sutvarkė \(n.resolvedBy ?? "—")"]
        if let at = n.resolvedAt { parts.append(IsoStamp.dateTime(at)) }
        if let r = n.resolution, !r.isEmpty { parts.append(r) }
        return parts.joined(separator: " · ")
    }

    private func noteBadges(_ n: MachineConditionNote) -> some View {
        let fault = n.kind == "FAULT"
        let open = isOpen(n)
        return HStack(spacing: 6) {
            ModuleBadge(text: fault ? "Gedimas" : "Pastaba", color: fault ? Theme.error : Theme.muted)
            ModuleBadge(text: open ? "Atvira" : "Sutvarkyta", color: open && fault ? Theme.error : Theme.done)
            Spacer(minLength: 0)
            Text(n.canWork ? "Gali dirbti" : "Negali dirbti")
                .font(.caption)
                .foregroundStyle(n.canWork ? Theme.muted : Theme.error)
        }
    }

    private func noteRow(_ n: MachineConditionNote, _ c: MachineCondition) -> some View {
        let linked = c.repairs.contains(where: { $0.noteId == n.id })
        return VStack(alignment: .leading, spacing: 4) {
            noteBadges(n)
            Text(n.text).font(.subheadline).foregroundStyle(Theme.text)
            Text("\(n.author) · \(IsoStamp.dateTime(n.createdAt))").font(.caption).foregroundStyle(Theme.muted)
            if !isOpen(n) {
                Text(resolvedText(n)).font(.caption).foregroundStyle(Theme.muted)
            }
            if c.canManage && isOpen(n) {
                Button("Pažymėti sutvarkytą") { editor = .resolve(n) }
                    .buttonStyle(PillButtonStyle())
                    .disabled(busy)
                if n.kind == "FAULT" && !linked {
                    Button("Suplanuoti remontą šiandien") { Task { await schedule(n) } }
                        .buttonStyle(PillButtonStyle())
                        .disabled(busy)
                }
            }
        }
    }

    private func actualText(_ r: MachineRepairRow) -> String {
        guard let from = r.actualFrom else { return "" }
        let to: String = r.actualTo.map { String($0.prefix(10)) } ?? "tebevyksta"
        return "Faktiškai \(String(from.prefix(10))) – \(to)"
    }

    private func repairRow(_ r: MachineRepairRow, _ c: MachineCondition) -> some View {
        let note = c.notes.first(where: { $0.id == r.noteId })
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(MachineryRules.repairKindLabel(r.kind)).font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                ModuleBadge(text: MachineryRules.repairStatusLabel(r.status),
                            color: r.status == "DONE" ? Theme.done : Theme.primary)
            }
            Text("Planas \(String(r.from.prefix(10))) – \(String(r.to.prefix(10)))")
                .font(.caption)
                .foregroundStyle(Theme.muted)
            if !actualText(r).isEmpty {
                Text(actualText(r)).font(.caption).foregroundStyle(Theme.muted)
            }
            if !r.comment.isEmpty {
                Text(r.comment).font(.footnote).foregroundStyle(Theme.text)
            }
            if let note {
                Text("Gedimas · \(note.text)").font(.caption).foregroundStyle(Theme.muted)
            }
            if c.canManage {
                Button("Keisti remontą") { editor = .repair(r) }
                    .buttonStyle(PillButtonStyle())
                    .disabled(busy)
            }
        }
    }

    // MARK: Paskyrimai

    private var assignments: some View {
        let list = machine.assignments.filter { board.weeks.contains($0.week) }.sorted { $0.week < $1.week }
        return Section {
            if list.isEmpty {
                Text("—").foregroundStyle(Theme.muted)
            }
            ForEach(list.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 2) {
                    Text(site(list[i].siteId)).font(.subheadline).foregroundStyle(Theme.text)
                    Text("Savaitė nuo \(IsoStamp.md(list[i].week)) · \(WeekMask.label(list[i].days))")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
        } header: {
            Text("Paskyrimai")
        }
    }

    // MARK: Duomenys

    private func load() async {
        loadError = nil
        do {
            let c: MachineCondition = try await app.api.get("/api/machinery/machines/\(machine.id)/condition")
            condition = c
        } catch {
            app.handle(error)
            if condition == nil { loadError = moduleMessage(error) }
        }
    }

    /// Po formos: nauja būklė ir technikos sąrašas (gedimų skaičius, „Remonte").
    private func reload() async {
        await load()
        onChanged()
    }

    private func schedule(_ n: MachineConditionNote) async {
        guard !busy else { return }
        busy = true
        error = nil
        notice = nil
        let today = LocalDate.today().description
        let input = MachineRepairInput(from: today, to: today, kind: "REPAIR", comment: n.text, status: "PLANNED",
                                       noteId: n.id)
        do {
            try await app.api.run("POST", "/api/machinery/machines/\(machine.id)/repairs", body: input)
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        await reload()
        busy = false
    }
}

// MARK: - Pranešimas apie mašiną

private struct MachineNoteSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let machineId: String
    let onDone: () async -> Void

    @State private var kind = "FAULT"
    @State private var text = ""
    @State private var canWork = ""
    @State private var saving = false
    @State private var error: String?
    /// Pakartotinis siuntimas to paties pranešimo nedubliuoja.
    @State private var operationId = UUID().uuidString.lowercased()

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { trimmed.count >= 2 && trimmed.count <= 500 && !canWork.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    Section { ErrorBanner(message: error) }
                }
                Section {
                    Picker("Rūšis", selection: $kind) {
                        Text("Gedimas").tag("FAULT")
                        Text("Pastaba").tag("NOTE")
                    }
                    MaterialTextField(title: "Aprašymas", text: $text)
                    Picker("Ar mašina gali dirbti?", selection: $canWork) {
                        Text("Pasirinkite").tag("")
                        Text("Taip").tag("yes")
                        Text("Ne").tag("no")
                    }
                }
            }
            .disabled(saving)
            .navigationTitle("Pranešti apie mašiną")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Išsaugoti") { Task { await save() } }.disabled(saving || !valid)
                }
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() async {
        guard !saving, valid else { return }
        saving = true
        error = nil
        let input = MachineNoteInput(kind: kind, text: trimmed, canWork: canWork == "yes",
                                     clientOperationId: operationId)
        do {
            try await app.api.run("POST", "/api/machinery/machines/\(machineId)/notes", body: input)
            await onDone()
            dismiss()
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
            await onDone()
        }
        saving = false
    }
}

private struct MachineResolveSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let note: MachineConditionNote
    let onDone: () async -> Void

    @State private var comment = ""
    @State private var saving = false
    @State private var error: String?

    private var trimmed: String { comment.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { !trimmed.isEmpty && trimmed.count <= 500 }

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    Section { ErrorBanner(message: error) }
                }
                Section {
                    Text(note.text).font(.footnote).foregroundStyle(Theme.muted)
                    MaterialTextField(title: "Kas padaryta?", text: $comment)
                }
            }
            .disabled(saving)
            .navigationTitle("Pažymėti kaip sutvarkytą")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Išsaugoti") { Task { await save() } }.disabled(saving || !valid)
                }
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() async {
        guard !saving, valid else { return }
        saving = true
        error = nil
        do {
            try await app.api.run("PUT", "/api/machinery/notes/\(note.id)/resolve",
                                  body: MachineResolutionInput(comment: trimmed))
            await onDone()
            dismiss()
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
            await onDone()
        }
        saving = false
    }
}

// MARK: - Remontas

private struct MachineRepairSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let machineId: String
    let repair: MachineRepairRow?
    let onDone: () async -> Void

    @State private var kind = "REPAIR"
    @State private var from = LocalDate.today().description
    @State private var to = LocalDate.today().description
    @State private var comment = ""
    @State private var status = "PLANNED"
    @State private var actualFrom = LocalDate.today().description
    @State private var actualTo = LocalDate.today().description
    @State private var saving = false
    @State private var error: String?
    @State private var ready = false

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    Section { ErrorBanner(message: error) }
                }
                Section {
                    Picker("Rūšis", selection: $kind) {
                        ForEach(MachineryRules.repairKinds, id: \.self) { k in
                            Text(MachineryRules.repairKindLabel(k)).tag(k)
                        }
                    }
                    ModuleDateField(title: "Nuo", value: $from)
                    ModuleDateField(title: "Iki", value: $to)
                    MaterialTextField(title: "Komentaras", text: $comment)
                    Picker("Būsena", selection: $status) {
                        ForEach(MachineryRules.repairStatuses, id: \.self) { s in
                            Text(MachineryRules.repairStatusLabel(s)).tag(s)
                        }
                    }
                    if status != "PLANNED" {
                        ModuleDateField(title: "Faktinė pradžia", value: $actualFrom)
                    }
                    if status == "DONE" {
                        ModuleDateField(title: "Faktinė pabaiga", value: $actualTo)
                    }
                }
            }
            .disabled(saving)
            .navigationTitle("Remontas / neprieinama")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Išsaugoti") { Task { await save() } }.disabled(saving)
                }
            }
            .onAppear(perform: prepare)
        }
        .interactiveDismissDisabled(saving)
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        guard let r = repair else { return }
        kind = r.kind
        from = String(r.from.prefix(10))
        to = String(r.to.prefix(10))
        comment = r.comment
        status = r.status
        if let a = r.actualFrom { actualFrom = String(a.prefix(10)) }
        if let a = r.actualTo { actualTo = String(a.prefix(10)) }
    }

    private func save() async {
        guard !saving else { return }
        // Datų ribos kaip vebe: „iki" ne anksčiau už „nuo"; faktinės — ne vėliau už šiandieną.
        let today = LocalDate.today().description
        let end = to < from ? from : to
        let started = actualFrom > today ? today : actualFrom
        var finished = actualTo > today ? today : actualTo
        if finished < started { finished = started }
        let text = String(comment.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        saving = true
        error = nil
        let input = MachineRepairInput(
            from: from, to: end, kind: kind, comment: text, status: status, actualFrom: started, actualTo: finished,
            noteId: repair?.noteId, expectedStamp: repair?.stamp)
        do {
            if let repair {
                try await app.api.run("PUT", "/api/machinery/repairs/\(repair.id)", body: input)
            } else {
                try await app.api.run("POST", "/api/machinery/machines/\(machineId)/repairs", body: input)
            }
            await onDone()
            dismiss()
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
            await onDone()
        }
        saving = false
    }
}

// MARK: - Mašinos duomenys

/// „Mašinos duomenys": kortelės laukai (keičia tas, kas skirsto techniką).
private struct MachineDataForm: View {
    @Environment(AppModel.self) private var app

    let board: MachineryBoard
    let machine: BoardMachine
    let onSaved: (String) -> Void

    @State private var typeId = ""
    @State private var name = ""
    @State private var plate = ""
    @State private var code = ""
    @State private var owned = true
    @State private var lessor = ""
    @State private var withOperator = false
    @State private var operatorId = ""
    @State private var operatorNote = ""
    @State private var rate = ""
    @State private var fuel = ""
    @State private var meter = ""
    @State private var normKm = ""
    @State private var normHours = ""
    @State private var normNote = ""
    @State private var status = "WORKING"
    @State private var note = ""
    @State private var saving = false
    @State private var error: String?
    /// Mašina, iš kurios užpildyti laukai (pasikeitus — pildoma iš naujo).
    @State private var source: BoardMachine?
    /// Laukų reikšmės paskutinio užpildymo (ar išsaugojimo) metu — pagal jas matoma, ar forma keista.
    @State private var filled: [String] = []

    /// Visi formos laukai viena eile (tvarka kaip `fill()`).
    private var fields: [String] {
        [typeId, name, plate, code, owned ? "1" : "0", lessor, withOperator ? "1" : "0", operatorId, operatorNote,
         rate, fuel, meter, normKm, normHours, normNote, status, note]
    }
    /// Yra neišsaugotų pakeitimų.
    private var dirty: Bool { fields != filled }

    private var waybills: Bool { app.has("waybills") }
    private var rented: Bool { !owned && withOperator }
    private var operators: [BoardEmployee] {
        board.employees.filter { MachineryRules.canOperate($0.jobTitle) || $0.id == machine.operatorId }
    }

    var body: some View {
        Group {
            if let error {
                Section { ErrorBanner(message: error) }
            }
            mainSection
            operatorSection
            if waybills { waybillSection }
            Section {
                Picker("Būsena", selection: $status) {
                    ForEach(MachineryRules.statuses, id: \.self) { s in
                        Text(MachineryRules.statusLabel(s)).tag(s)
                    }
                }
                MaterialTextField(title: "Pastaba", text: $note)
            }
            Section {
                Button("Išsaugoti") { Task { await save() } }
                    .disabled(saving || name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .disabled(saving)
        .onAppear(perform: fill)
        // Sąrašui atsinaujinus fone neišsaugoti pakeitimai neperrašomi.
        .onChange(of: machine) { _, _ in
            if !dirty { fill() }
        }
    }

    private var mainSection: some View {
        Section {
            Picker("Tipas", selection: $typeId) {
                ForEach(board.types) { t in
                    Text(t.name).tag(t.id)
                }
            }
            MaterialTextField(title: "Pavadinimas", text: $name)
            MaterialTextField(title: "Valst. / inventorinis Nr.", text: $plate)
            MaterialTextField(title: "Resurso ID (TD lentelėje)", placeholder: "EXC-019", text: $code)
            Toggle("Sava technika", isOn: $owned)
            if !owned {
                MaterialTextField(title: "Nuomotojas", text: $lessor)
                Toggle("Su nuomotojo operatoriumi (jo valandos žiniaraštyje nerašomos)", isOn: $withOperator)
            }
        }
    }

    private var operatorSection: some View {
        Section {
            if !rented {
                Picker("Nuolatinis operatorius", selection: $operatorId) {
                    Text("— nepriskirtas —").tag("")
                    ForEach(operators) { e in
                        Text(e.label).tag(e.id)
                    }
                }
                Text("Sąraše — mechanizatoriai (Administravimas → Darbuotojai).")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            MaterialTextField(title: "Operatoriaus pastaba", placeholder: "pvz. „be operatoriaus“, „keičiasi pamainomis“",
                              text: $operatorNote)
            HStack {
                Text("Įkainis, Eur/val.")
                Spacer(minLength: 8)
                TextField("", text: $rate)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 110)
            }
        }
    }

    private func normField(_ title: String, _ text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 8)
            TextField("", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
        }
    }

    private var waybillSection: some View {
        Section {
            Picker("Kuras", selection: $fuel) {
                Text("— nenurodyta —").tag("")
                ForEach(MachineryRules.fuels, id: \.self) { f in
                    Text(MachineryRules.fuelLabel(f)).tag(f)
                }
            }
            Picker("Skaitiklis", selection: $meter) {
                Text("— nenurodyta —").tag("")
                ForEach(MachineryRules.meters, id: \.self) { m in
                    Text(MachineryRules.meterLabel(m)).tag(m)
                }
            }
            if meter != "MOTO" { normField("Norma, l/100 km", $normKm) }
            if meter != "KM" { normField("Norma, l/motoval.", $normHours) }
            MaterialTextField(title: "Normos pastaba", placeholder: "pvz. F7/Š6/K5 — pagal padargą", text: $normNote)
            Text("Normos — numatytosios naujam mėnesio lapui; lape jas galima pataisyti.")
                .font(.caption)
                .foregroundStyle(Theme.muted)
        } header: {
            Text("Kelionės lapams")
        }
    }

    private func number(_ value: Double?) -> String { value.map { Format.editable($0) } ?? "" }

    /// Laukai iš mašinos; perkrovus sąrašą po išsaugojimo — iš naujų duomenų.
    private func fill() {
        guard source != machine else { return }
        source = machine
        typeId = machine.typeId
        name = machine.name
        plate = machine.plate ?? ""
        code = machine.code ?? ""
        owned = machine.owned ?? true
        lessor = machine.lessor ?? ""
        withOperator = machine.withOperator ?? false
        operatorId = machine.operatorId ?? ""
        operatorNote = machine.operator ?? ""
        rate = number(machine.rate)
        fuel = machine.fuel ?? ""
        meter = machine.meter ?? ""
        normKm = number(machine.normKm)
        normHours = number(machine.normHours)
        normNote = machine.normNote ?? ""
        status = machine.status
        note = machine.note ?? ""
        filled = [
            machine.typeId, machine.name, machine.plate ?? "", machine.code ?? "", (machine.owned ?? true) ? "1" : "0",
            machine.lessor ?? "", (machine.withOperator ?? false) ? "1" : "0", machine.operatorId ?? "",
            machine.operator ?? "", number(machine.rate), machine.fuel ?? "", machine.meter ?? "",
            number(machine.normKm), number(machine.normHours), machine.normNote ?? "", machine.status,
            machine.note ?? "",
        ]
    }

    private func value(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    private func parsed(_ text: String) -> Result<Double?, MachineNumberError> {
        MachineryRules.optionalNumber(text)
    }

    private func save() async {
        guard !saving else { return }
        guard case let .success(rateValue) = parsed(rate), case let .success(km) = parsed(normKm),
              case let .success(hours) = parsed(normHours)
        else {
            error = "Skaičius, pvz. 45 arba 45,50"
            return
        }
        saving = true
        error = nil
        let input = MachineInput(
            typeId: typeId, name: name.trimmingCharacters(in: .whitespaces), plate: value(plate), code: value(code),
            operator: value(operatorNote), operatorId: rented || operatorId.isEmpty ? nil : operatorId,
            withOperator: rented, owned: owned, lessor: owned ? nil : value(lessor), rate: rateValue, status: status,
            note: value(note), waybills: waybills, fuel: fuel.isEmpty ? nil : fuel, meter: meter.isEmpty ? nil : meter,
            normKm: km, normHours: hours, normNote: value(normNote))
        do {
            try await app.api.run("PUT", "/api/machinery/machines/\(machine.id)", body: input)
            // Išsaugota — forma vėl „švari": perkrautas sąrašas ją užpildys naujais duomenimis.
            filled = fields
            onSaved("Technika išsaugota.")
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        saving = false
    }
}
