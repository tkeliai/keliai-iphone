import KeliaiKit
import SwiftUI

private struct MoveTarget: Identifiable {
    let machine: BoardMachine
    let from: MachinerySite
    var id: String { machine.id + from.id }
}

private struct AddTarget: Identifiable {
    let site: MachinerySite
    var id: String { site.id }
}

/// „Užsakymai" (veb `/m/technika`): objekto technikos ir žmonių poreikis savaitei + technikos sąrašas.
struct OrdersScreen: View {
    @Environment(AppModel.self) private var app

    @State private var board: MachineryBoard?
    @State private var loading = false
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?
    @State private var view = "orders"
    @State private var scope = Prefs.string("m.technika.scope") ?? "mine"
    @State private var weekIndex = OrdersScreen.defaultWeek
    @State private var open: String?
    @State private var moving: MoveTarget?
    @State private var adding: AddTarget?
    @State private var search = ""

    /// Nuo ketvirtadienio pagal nutylėjimą — kita savaitė.
    private static var defaultWeek: Int { LocalDate.today().weekdayIndex >= 3 ? 1 : 0 }

    private var monday: LocalDate { LocalDate.today().weekStart }
    private var week: String { monday.adding(days: weekIndex * 7).description }
    private var current: Bool { weekIndex == 0 }
    private var isManager: Bool { app.me?.isManager ?? false }

    private var scopeOptions: [(String, String)] {
        var list: [(String, String)] = []
        if app.siteId != nil { list.append(("site", "Šis objektas")) }
        list.append(("mine", "Mano"))
        if isManager { list.append(("all", "Visi")) }
        return list
    }

    private var effectiveScope: String {
        scopeOptions.contains { $0.0 == scope } ? scope : "mine"
    }

    private func mine(_ board: MachineryBoard) -> [MachinerySite] {
        // Kaip vebe: „Mano" — visi mano objektai (be papildomo `active` filtro).
        board.sites.filter(\.mine)
    }

    private func sites(_ board: MachineryBoard) -> [MachinerySite] {
        switch effectiveScope {
        case "site":
            return board.sites.filter { $0.id == app.siteId }
        case "all":
            return board.sites.filter { s in
                guard s.active else { return false }
                if board.needs.contains(where: { $0.siteId == s.id && $0.week == week && $0.quantity > 0 }) { return true }
                return board.machines.contains { m in m.assignments.contains { $0.week == week && $0.siteId == s.id } }
                    || board.employees.contains { e in e.assignments.contains { $0.week == week && $0.siteId == s.id } }
            }
        default:
            return mine(board)
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Segmented(options: [("orders", "Užsakymai"), ("list", "Technikos sąrašas")], selection: $view)
                if let error { ErrorBanner(message: error) { Task { await load() } } }
                if let board {
                    if view == "orders" { orders(board) } else { machineList(board) }
                } else if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(24)
                }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle(view == "orders" ? "Užsakymai" : "Technikos sąrašas")
        .task(id: app.revision) { await load() }
        .onChange(of: scope) { _, value in Prefs.set("m.technika.scope", value) }
        .sheet(item: $moving) { target in
            if let board {
                OrdersMoveSheet(board: board, week: week, current: current, move: target,
                                targets: board.canAssign
                                    ? board.sites.filter { $0.active && $0.id != target.from.id }
                                    : mine(board).filter { $0.id != target.from.id }) { toSiteId, days in
                    await send(notice: "Technika perkelta.") {
                        try await app.api.run("PUT", "/api/machinery/move", body: MachineMoveInput(
                            machineId: target.machine.id, week: week, toSiteId: toSiteId, days: days))
                    }
                }
            }
        }
        .sheet(item: $adding) { target in
            if let board {
                OrdersAddSheet(board: board, site: target.site, week: week, current: current, busy: busy) { typeId, quantity in
                    Task { await setNeed(target.site, typeId, quantity, nil) }
                }
            }
        }
    }

    // MARK: - Užsakymai

    @ViewBuilder
    private func orders(_ board: MachineryBoard) -> some View {
        if scopeOptions.count > 1 {
            Segmented(options: scopeOptions, selection: Binding(get: { effectiveScope }, set: { scope = $0 }))
        }
        Segmented(options: [(0, "Ši savaitė"), (1, "Kita savaitė"), (2, "Po 2 sav.")], selection: $weekIndex)
        Text("Savaitė nuo \(IsoStamp.md(week)). " + (current
            ? "Šiai savaitei TD jau paskirstė — naujas užsakymas dabar yra skubus prašymas (TD mato lentoje; "
                + "skubiai — paskambinkite). Paskirtą mašiną galite perkelti į kitą savo objektą."
            : "Poreikį suveskite iki ketvirtadienio. Paspaudę eilutę galite pridėti prierašą "
                + "(pvz. „volas su plokštėmis“)."))
            .font(.caption)
            .foregroundStyle(Theme.muted)
        if busy || notice != nil {
            Text(busy ? "Saugoma…" : (notice ?? "")).font(.caption).foregroundStyle(Theme.muted)
        }
        let list = sites(board)
        if list.isEmpty {
            ModuleEmpty(title: effectiveScope == "mine" && app.siteId != nil
                ? "Jūs nepriskirtas objektams — pasirinkite „Šis objektas\"."
                : "Objektų nėra.")
        }
        ForEach(list) { site in
            siteCard(board, site)
        }
    }

    private func need(_ board: MachineryBoard, _ site: MachinerySite, _ typeId: String?) -> ResourceNeed? {
        board.needs.first { $0.siteId == site.id && $0.week == week && $0.typeId == typeId }
    }

    private func siteCard(_ board: MachineryBoard, _ site: MachinerySite) -> some View {
        let cover = MachineryRules.cover(board, siteId: site.id, week: week)
        let people = need(board, site, nil)
        let names: [String] = board.employees.flatMap { e in
            e.assignments.filter { $0.week == week && $0.siteId == site.id }
                .map { $0.days == WeekMask.workWeek ? e.name : "\(e.name) (\(WeekMask.label($0.days)))" }
        }
        let types = board.types.filter { t in
            cover.types.contains { $0.typeId == t.id } || need(board, site, t.id) != nil
        }
        let canMove = board.canAssign || (site.mine && mine(board).count > 1)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(site.code).font(.subheadline.bold()).foregroundStyle(Theme.primary)
                Text(site.name).font(.subheadline).foregroundStyle(Theme.muted).lineLimit(1)
            }
            OrdersNeedRow(
                name: "Žmonės", week: week, quantity: people?.quantity ?? 0, days: people?.days ?? WeekMask.workWeek,
                note: people?.note, placeholder: "pvz. reikia Jono Jonaičio", assigned: cover.peopleAssigned,
                machines: [], people: names, editable: true, open: open == site.id + "|people", busy: busy,
                onToggle: { toggle(site.id + "|people") },
                onSet: { q, d in Task { await setNeed(site, nil, q, d) } },
                onNote: { text in Task { await setNote(board, site, nil, text) } },
                onMachine: nil)
            ForEach(types) { type in
                let n = need(board, site, type.id)
                let machines = machinesOf(board, site, type.id)
                OrdersNeedRow(
                    name: type.name, week: week, quantity: n?.quantity ?? 0, days: n?.days ?? WeekMask.workWeek,
                    note: n?.note, placeholder: "pvz. volas su plokštėmis",
                    assigned: cover.types.first { $0.typeId == type.id }?.assigned ?? 0,
                    machines: machines, people: [],
                    // Kai jau paskirta — kiekio nebekeičiame (papildomai — „Užsakyti techniką"); prierašą — galima.
                    editable: machines.isEmpty, open: open == site.id + "|" + type.id, busy: busy,
                    onToggle: { toggle(site.id + "|" + type.id) },
                    onSet: { q, d in Task { await setNeed(site, type.id, q, d) } },
                    onNote: { text in Task { await setNote(board, site, type.id, text) } },
                    onMachine: canMove ? { m in moving = MoveTarget(machine: m, from: site) } : nil)
            }
            Button {
                adding = AddTarget(site: site)
            } label: {
                Label("Užsakyti techniką", systemImage: "plus")
            }
            .buttonStyle(PillButtonStyle())
            .disabled(busy)
        }
        .moduleCard()
    }

    private func machinesOf(_ board: MachineryBoard, _ site: MachinerySite, _ typeId: String) -> [OrdersAssigned] {
        board.machines.filter { $0.typeId == typeId }.flatMap { m in
            m.assignments.filter { $0.week == week && $0.siteId == site.id }
                .map { OrdersAssigned(machine: m, days: $0.days) }
        }
    }

    private func toggle(_ key: String) {
        open = open == key ? nil : key
    }

    // MARK: - Technikos sąrašas

    @ViewBuilder
    private func machineList(_ board: MachineryBoard) -> some View {
        TextField("Valst. nr., modelis, operatorius…", text: $search)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .moduleField()
            .accessibilityLabel("Ieškoti technikos")
        let list = board.machines.filter { $0.status != "RETIRED" && MachineryRules.matches($0, search: search) }
        if list.isEmpty {
            ModuleEmpty(title: "Technikos nerasta.")
        }
        ForEach(list) { m in
            NavigationLink {
                OrdersMachineDetail(board: board, machine: m)
            } label: {
                HStack(spacing: 8) {
                    if let code = m.code {
                        Text(code).font(.caption.bold()).foregroundStyle(Theme.primary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.name).font(.subheadline).foregroundStyle(Theme.text).lineLimit(1)
                        Text([m.typeName, m.plate, m.driver].compactMap { $0 }.filter { !$0.isEmpty }
                            .joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if m.status == "REPAIR" { ModuleBadge(text: "Remontas", color: Theme.error) }
                    if let faults = m.openFaultCount, faults > 0 {
                        ModuleBadge(text: "\(faults)", color: Theme.warning)
                    }
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted)
                }
                .moduleCard()
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Veiksmai

    private func setNeed(_ site: MachinerySite, _ typeId: String?, _ quantity: Int, _ days: Int?) async {
        await send(notice: "Išsaugota.") {
            try await app.api.run("PUT", "/api/machinery/need", body: NeedInput(
                siteId: site.id, week: week, typeId: typeId, quantity: max(0, quantity), days: days))
        }
    }

    /// Prierašas — tik esamam poreikiui; kiekis ir dienos nekeičiami.
    private func setNote(_ board: MachineryBoard, _ site: MachinerySite, _ typeId: String?, _ note: String) async {
        guard let n = need(board, site, typeId) else { return }
        await send(notice: "Išsaugota.") {
            try await app.api.run("PUT", "/api/machinery/need", body: NeedInput(
                siteId: site.id, week: week, typeId: typeId, quantity: n.quantity, note: note))
        }
    }

    @discardableResult
    private func send(notice text: String, _ work: () async throws -> Void) async -> String? {
        guard !busy else { return nil }
        busy = true
        error = nil
        notice = nil
        var failure: String?
        do {
            try await work()
            notice = text
        } catch {
            app.handle(error)
            failure = moduleMessage(error)
            self.error = failure
        }
        await load()
        busy = false
        return failure
    }

    private func load() async {
        loading = true
        do {
            let b: MachineryBoard = try await app.api.get(
                "/api/machinery", query: ["from": monday.description, "weeks": "3"])
            board = b
        } catch {
            app.handle(error)
            if board == nil { self.error = moduleMessage(error) }
        }
        loading = false
    }
}

private struct OrdersAssigned: Identifiable {
    let machine: BoardMachine
    let days: Int
    var id: String { "\(machine.id)|\(days)" }
}

/// Poreikio eilutė: kiek reikia / kiek paskirta, paskirtos mašinos, redagavimas.
private struct OrdersNeedRow: View {
    let name: String
    let week: String
    let quantity: Int
    let days: Int
    let note: String?
    let placeholder: String
    let assigned: Int
    let machines: [OrdersAssigned]
    let people: [String]
    /// Ar galima keisti kiekį ir dienas.
    let editable: Bool
    let open: Bool
    let busy: Bool
    let onToggle: () -> Void
    let onSet: (Int, Int?) -> Void
    let onNote: (String) -> Void
    let onMachine: ((BoardMachine) -> Void)?

    @State private var noteText = ""

    private var covered: Bool { quantity > 0 && assigned >= quantity }
    private var short: Bool { quantity > 0 && assigned < quantity }
    /// Prierašą galima rašyti tik užsakytai eilutei.
    private var canOpen: Bool { editable || quantity > 0 }
    private var today: String { LocalDate.today().description }

    private var subtitle: String {
        if quantity > 0 {
            return "reikia \(quantity)" + (days != WeekMask.workWeek ? " · \(WeekMask.label(days))" : "")
        }
        return assigned > 0 ? "paskirta be užsakymo" : "neužsakyta"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                if canOpen {
                    noteText = note ?? ""
                    onToggle()
                }
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text)
                        Text(subtitle).font(.caption).foregroundStyle(Theme.muted)
                        if quantity > 0, let note, !note.isEmpty {
                            Label(note, systemImage: "text.bubble").font(.caption).foregroundStyle(Theme.submitted)
                        }
                    }
                    Spacer(minLength: 0)
                    if quantity > 0 || assigned > 0 {
                        HStack(spacing: 3) {
                            if covered { Image(systemName: "checkmark") }
                            Text("\(assigned)/\(quantity)").monospacedDigit()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(covered ? Theme.done : (short ? Theme.error : Theme.muted))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ForEach(machines) { item in
                machineRow(item)
            }
            if !people.isEmpty {
                Text(people.joined(separator: ", ")).font(.caption).foregroundStyle(Theme.text)
            }
            if open && canOpen { editor }
        }
        .padding(8)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
    }

    private func machineRow(_ item: OrdersAssigned) -> some View {
        let m = item.machine
        let unavailable = MachineryRules.repairMask(m.repairs, week: week, today: today) & item.days
        return Button {
            onMachine?(m)
        } label: {
            HStack(spacing: 6) {
                if let code = m.code {
                    Text(code).font(.caption.bold()).foregroundStyle(Theme.primary)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(m.name + (m.driver.map { " · \($0)" } ?? ""))
                        .font(.caption)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if unavailable != 0 {
                        Text("Remontas · \(WeekMask.label(unavailable))").font(.caption2).foregroundStyle(Theme.error)
                    }
                }
                Spacer(minLength: 0)
                if item.days != WeekMask.workWeek {
                    Text(WeekMask.label(item.days)).font(.caption2).foregroundStyle(Theme.muted)
                }
                if onMachine != nil {
                    Image(systemName: "arrow.left.arrow.right").font(.caption2).foregroundStyle(Theme.muted)
                }
            }
            .padding(6)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(onMachine == nil || busy)
    }

    @ViewBuilder
    private var editor: some View {
        if editable {
            HStack(spacing: 8) {
                Button {
                    onSet(quantity - 1, nil)
                } label: {
                    Image(systemName: "minus").frame(width: 28)
                }
                .disabled(busy || quantity == 0)
                .accessibilityLabel("\(name): mažiau")
                Text("\(quantity)").font(.headline).monospacedDigit().frame(minWidth: 30)
                Button {
                    onSet(quantity + 1, nil)
                } label: {
                    Image(systemName: "plus").frame(width: 28)
                }
                .disabled(busy)
                .accessibilityLabel("\(name): daugiau")
            }
            .buttonStyle(PillButtonStyle())
        }
        if editable && quantity > 0 {
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { k in
                    let on = WeekMask.has(days, k)
                    let next = days ^ (1 << k)
                    Button(WeekMask.names[k]) { onSet(quantity, next) }
                        .buttonStyle(PillButtonStyle(filled: on))
                        .disabled(busy || (on && next == 0))
                }
            }
        }
        if quantity > 0 {
            HStack(spacing: 6) {
                TextField("Prierašas, \(placeholder)", text: $noteText)
                    .moduleField()
                    .onChange(of: noteText) { _, value in
                        if value.count > 300 { noteText = String(value.prefix(300)) }
                    }
                let trimmed = noteText.trimmingCharacters(in: .whitespaces)
                Button(trimmed.isEmpty && !(note ?? "").isEmpty ? "Nuimti" : "Įrašyti") { onNote(trimmed) }
                    .buttonStyle(PillButtonStyle(filled: true))
                    .disabled(busy || trimmed == (note ?? ""))
            }
        }
    }
}

/// „Užsakyti · objektas": technikos tipų sąrašas, paspaudus pridedamas 1 vnt.
private struct OrdersAddSheet: View {
    let board: MachineryBoard
    let site: MachinerySite
    let week: String
    let current: Bool
    /// Kol ankstesnis įrašymas nebaigtas — pridėti negalima.
    let busy: Bool
    let onPick: (String, Int) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let cover = MachineryRules.cover(board, siteId: site.id, week: week)
        NavigationStack {
            List {
                Section {
                    if current {
                        NoticeText(text: "Šiai savaitei TD jau paskirstė — tai skubus prašymas. TD jį matys lentoje; "
                            + "jei reikia šiandien ar rytoj — paskambinkite.")
                    }
                    Text("Savaitė nuo \(IsoStamp.md(week)). Paspaudus pridedamas 1 vnt. (Pr–Pn); dienas ir prierašą "
                        + "(pvz. „volas su plokštėmis“) pakeisite eilutėje. Jei to tipo technika jau paskirta, dienų "
                        + "nebekeisite — kada reikia papildomos, parašykite prieraše (pvz. „antras — tik penktadienį“).")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                Section {
                    ForEach(board.types) { type in
                        let c = cover.types.first { $0.typeId == type.id }
                        let n = c?.need ?? 0
                        Button {
                            onPick(type.id, max(n, c?.assigned ?? 0) + 1)
                            dismiss()
                        } label: {
                            HStack {
                                Text(type.name).foregroundStyle(Theme.text)
                                Spacer(minLength: 0)
                                if n > 0 {
                                    Text("jau \(n)").font(.caption).foregroundStyle(Theme.muted)
                                }
                                Image(systemName: "plus").foregroundStyle(Theme.primary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                    }
                }
            }
            .navigationTitle("Užsakyti · \(site.code)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() } }
            }
        }
    }
}

/// „Perkelti techniką": paskirtą mašiną — į kitą objektą pasirinktomis dienomis.
private struct OrdersMoveSheet: View {
    let board: MachineryBoard
    let week: String
    let current: Bool
    let move: MoveTarget
    let targets: [MachinerySite]
    /// Grąžina klaidos tekstą arba `nil`, kai pavyko.
    let onMove: (String, Int) async -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var target = ""
    @State private var days = 0
    @State private var busy = false
    @State private var error: String?
    @State private var ready = false

    private var available: Int {
        move.machine.assignments.first { $0.week == week && $0.siteId == move.from.id }?.days ?? 0
    }

    /// Šią savaitę — nuo šiandien; praėjusių dienų nekeičiame.
    private var movable: Int {
        let todayIndex = current ? LocalDate.today().weekdayIndex : 0
        var mask = 0
        for d in 0..<7 where WeekMask.has(available, d) && d >= todayIndex { mask |= 1 << d }
        return mask
    }

    var body: some View {
        let m = move.machine
        let repair = MachineryRules.repairMask(m.repairs, week: week, today: LocalDate.today().description) & days
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text([m.code, m.name, m.driver].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.text)
                        Text("Dabar: \(move.from.code) (\(WeekMask.label(available))), savaitė nuo \(IsoStamp.md(week))")
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                    }
                    if let error { ErrorBanner(message: error) }
                    if repair != 0 {
                        NoticeText(text: "Pasirinktomis dienomis numatytas remontas (\(WeekMask.label(repair))).")
                    }
                }
                if targets.isEmpty {
                    Section { Text("Kitų savo objektų neturite.").foregroundStyle(Theme.muted) }
                } else if movable == 0 {
                    Section { Text("Šią savaitę perkelti nebėra dienų.").foregroundStyle(Theme.muted) }
                } else {
                    Section {
                        Picker("Į objektą", selection: $target) {
                            ForEach(targets) { s in
                                Text("\(s.code) · \(String(s.name.prefix(50)))").tag(s.id)
                            }
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Kuriomis dienomis").font(.caption).foregroundStyle(Theme.muted)
                            HStack(spacing: 4) {
                                ForEach(0..<7, id: \.self) { k in
                                    Button(WeekMask.names[k]) { days ^= 1 << k }
                                        .buttonStyle(PillButtonStyle(filled: WeekMask.has(days, k)))
                                        .disabled(busy || !WeekMask.has(movable, k))
                                }
                            }
                        }
                        Button(busy ? "Saugoma…" : "Perkelti (\(WeekMask.label(days)))") {
                            Task { await submit() }
                        }
                        .buttonStyle(PillButtonStyle(filled: true))
                        .disabled(busy || days == 0 || target.isEmpty)
                    } footer: {
                        Text("Perkėlimas įrašomas į veiksmų istoriją; TD jį mato lentoje.")
                    }
                }
            }
            .navigationTitle("Perkelti techniką")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() }.disabled(busy) }
            }
            .onAppear {
                guard !ready else { return }
                ready = true
                target = targets.first?.id ?? ""
                days = movable
            }
        }
    }

    private func submit() async {
        busy = true
        error = await onMove(target, days)
        busy = false
        if error == nil { dismiss() }
    }
}

/// Mašinos kortelė (tik peržiūra): duomenys ir paskyrimai artimiausioms savaitėms.
private struct OrdersMachineDetail: View {
    let board: MachineryBoard
    let machine: BoardMachine

    private func site(_ id: String) -> String {
        board.sites.first { $0.id == id }.map { "\($0.code) · \($0.name)" } ?? "—"
    }

    var body: some View {
        List {
            Section {
                line("Tipas", machine.typeName)
                line("Valst. nr.", machine.plate)
                line("Operatorius", machine.driver)
                line("Nuomotojas", machine.lessor)
                line("Pastaba", machine.note)
                if machine.status == "REPAIR" {
                    Text("Remontas").foregroundStyle(Theme.error)
                }
            }
            Section("Paskyrimai") {
                let list = machine.assignments.filter { board.weeks.contains($0.week) }.sorted { $0.week < $1.week }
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
            }
        }
        .navigationTitle([machine.code, machine.name].compactMap { $0 }.joined(separator: " "))
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func line(_ title: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            HStack(alignment: .top) {
                Text(title).foregroundStyle(Theme.muted)
                Spacer(minLength: 12)
                Text(value).foregroundStyle(Theme.text).multilineTextAlignment(.trailing)
            }
            .font(.subheadline)
        }
    }
}
