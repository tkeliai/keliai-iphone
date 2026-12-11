import KeliaiKit
import SwiftUI

private enum TaskFormTarget: Identifiable {
    case new
    case edit(WorkTask)

    var id: String {
        switch self {
        case .new: "new"
        case let .edit(t): t.id
        }
    }
}

/// „Užduotys" (veb `/m/uzduotys`): man paskirtos, mano paskirtos, pareigų užduotys.
struct TasksScreen: View {
    @Environment(AppModel.self) private var app

    @State private var tab = "tasks"
    @State private var scope = "mine"
    @State private var status = "open"
    @State private var list: WorkTaskList?
    @State private var duties: [DutyRule] = []
    @State private var loading = false
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?
    @State private var quick = ""
    @State private var form: TaskFormTarget?
    @State private var doneId: String?
    @State private var doneNote = ""
    @State private var cancelling: WorkTask?

    private var loadKey: String { "\(tab)|\(scope)|\(status)|\(app.revision)" }

    private var scopes: [(String, String)] {
        var out = [("mine", WorkTaskRules.scopeLabel("mine")), ("created", WorkTaskRules.scopeLabel("created"))]
        if list?.canSeeAll ?? false { out.append(("all", WorkTaskRules.scopeLabel("all"))) }
        return out
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Segmented(options: [("tasks", "Užduotys"), ("duties", "Pareigų užduotys")], selection: $tab)
                if let notice { NoticeText(text: notice) }
                if let error { ErrorBanner(message: error) { Task { await load() } } }
                if tab == "tasks" { tasks } else { dutyList }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Užduotys")
        .task(id: loadKey) { await load() }
        .sheet(item: $form) { target in
            TaskFormSheet(target: target, selfId: list?.selfId) { text in
                notice = text
                app.changed()
            }
        }
        .confirmationDialog("Tikrai atšaukti?", isPresented: Binding(
            get: { cancelling != nil }, set: { if !$0 { cancelling = nil } }), titleVisibility: .visible) {
            Button("Atšaukti užduotį", role: .destructive) {
                if let t = cancelling {
                    Task {
                        await act("Užduotis atšaukta.") { try await app.api.run("POST", "/api/tasks/\(t.id)/cancel") }
                    }
                }
            }
            Button("Uždaryti", role: .cancel) {}
        }
    }

    // MARK: - Užduotys

    @ViewBuilder
    private var tasks: some View {
        Segmented(options: scopes, selection: $scope)
        Segmented(options: [("open", "Neatliktos"), ("closed", "Atliktos / atšauktos")], selection: $status)
        if list?.canCreate ?? false {
            // Greita užduotis sau — tik kai žinoma, kas „aš" (kaip vebe).
            if list?.selfId != nil {
                HStack(spacing: 6) {
                    TextField("Nauja užduotis sau…", text: $quick)
                        .moduleField()
                        .onSubmit { Task { await addQuick() } }
                        .onChange(of: quick) { _, value in
                            if value.count > WorkTaskRules.titleMax { quick = String(value.prefix(WorkTaskRules.titleMax)) }
                        }
                    Button {
                        Task { await addQuick() }
                    } label: {
                        Image(systemName: "plus").frame(width: 28)
                    }
                    .buttonStyle(PillButtonStyle(filled: true))
                    .disabled(busy || quick.trimmingCharacters(in: .whitespaces).count < 3)
                    .accessibilityLabel("Pridėti sau")
                }
            }
            Button("Paskirti kitam, terminas…") { form = .new }
                .buttonStyle(.borderless)
                .font(.footnote)
        }
        if let list {
            if list.more ?? false {
                NoticeText(text: "Rodomos ne visos — pirmos pagal terminą. Atliktas pažymėkite, kad sąrašas trumpėtų.")
            }
            if list.items.isEmpty {
                ModuleEmpty(title: status == "open" ? "Neatliktų užduočių nėra" : "Atliktų užduočių nėra",
                            text: WorkTaskRules.emptyText(scope))
            }
            ForEach(list.items) { t in
                taskRow(t)
            }
        } else if loading {
            ProgressView().frame(maxWidth: .infinity).padding(24)
        }
    }

    private func closedLine(_ t: WorkTask) -> String {
        var text = WorkTaskRules.statusLabel(t.status)
        if let at = t.closedAt { text += " \(IsoStamp.dateTime(at))" }
        if let by = t.closedBy, !by.isEmpty { text += " (\(by))" }
        if let note = t.doneNote, !note.isEmpty { text += ": \(note)" }
        return text
    }

    private func taskRow(_ t: WorkTask) -> some View {
        let overdue = t.overdue ?? false
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                Text(t.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Spacer(minLength: 0)
                ModuleBadge(text: overdue ? "Vėluoja" : WorkTaskRules.statusLabel(t.status),
                            color: overdue ? Theme.error : (t.status == "DONE" ? Theme.done : Theme.muted))
            }
            Text(WorkTaskRules.meta(t, scope: scope)).font(.caption).foregroundStyle(Theme.muted)
            if let note = t.note, !note.isEmpty {
                Text(note).font(.footnote).foregroundStyle(Theme.text)
            }
            if t.status != "OPEN" {
                Text(closedLine(t)).font(.caption).foregroundStyle(Theme.muted)
            }
            if doneId == t.id {
                TextField("Komentaras (neprivaloma)", text: $doneNote, axis: .vertical)
                    .lineLimit(1...3)
                    .moduleField()
                HStack(spacing: 8) {
                    Button("Pažymėti atlikta") {
                        let note = doneNote.trimmingCharacters(in: .whitespacesAndNewlines)
                        Task {
                            await act("Pažymėta: atlikta.") {
                                try await app.api.run("POST", "/api/tasks/\(t.id)/done",
                                                      body: WorkTaskDoneInput(note: note.isEmpty ? nil : note))
                            }
                            doneId = nil
                            doneNote = ""
                        }
                    }
                    .buttonStyle(PillButtonStyle(filled: true))
                    Button("Atšaukti") { doneId = nil }
                        .buttonStyle(PillButtonStyle())
                }
                .disabled(busy)
            } else if let can = t.can {
                HStack(spacing: 8) {
                    if can.done {
                        Button("Atlikta") {
                            doneNote = ""
                            doneId = t.id
                        }
                        .buttonStyle(PillButtonStyle(filled: true))
                    }
                    if can.reopen {
                        Button("Grąžinti") {
                            Task {
                                await act("Užduotis vėl neatlikta.") {
                                    try await app.api.run("POST", "/api/tasks/\(t.id)/reopen")
                                }
                            }
                        }
                        .buttonStyle(PillButtonStyle())
                    }
                    if can.edit {
                        Button("Keisti") { form = .edit(t) }
                            .buttonStyle(PillButtonStyle())
                    }
                    if can.cancel {
                        Button("Atšaukti užduotį") { cancelling = t }
                            .buttonStyle(PillButtonStyle())
                    }
                }
                .disabled(busy)
            }
        }
        .moduleCard()
    }

    // MARK: - Pareigų užduotys

    private func dutyNow(_ r: DutyRule) -> String {
        guard r.current.visible ?? true else {
            return "Dabar: bus rodoma nuo \(IsoStamp.md(r.current.from ?? r.current.due))"
        }
        let late = String(r.current.due.prefix(10)) < LocalDate.today().description
        return "Dabar: terminas \(IsoStamp.md(r.current.due))" + (late ? " — vėluoja" : "")
    }

    @ViewBuilder
    private var dutyList: some View {
        if duties.isEmpty && !loading {
            ModuleEmpty(title: "Pareigų užduočių nėra", text: "Jas kuria administratorius.")
        }
        ForEach(duties) { r in
            let active = r.active ?? true
            let input = DutyDoneInput(ruleId: r.id, period: r.current.period)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Text(r.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    Spacer(minLength: 0)
                    if !active { ModuleBadge(text: "Išjungta") }
                }
                if let schedule = r.schedule, !schedule.isEmpty {
                    Text(schedule).font(.caption).foregroundStyle(Theme.muted)
                }
                if let note = r.note, !note.isEmpty {
                    Text(note).font(.footnote).foregroundStyle(Theme.text)
                }
                if active {
                    Text(dutyNow(r)).font(.footnote).foregroundStyle(Theme.text)
                }
                if let mine = r.mine, r.current.visible ?? true {
                    if let done = mine.done {
                        HStack(spacing: 8) {
                            Label("Pažymėjote \(IsoStamp.dateTime(done.at))", systemImage: "checkmark")
                                .font(.footnote)
                                .foregroundStyle(Theme.done)
                            Button("Atšaukti žymą") {
                                Task {
                                    await act("Žyma atšaukta.") {
                                        try await app.api.run("POST", "/api/tasks/duties/undo", body: input)
                                    }
                                }
                            }
                            .buttonStyle(PillButtonStyle())
                            .disabled(busy)
                        }
                    } else {
                        Button("Atlikta") {
                            Task {
                                await act("Pažymėta: atlikta.") {
                                    try await app.api.run("POST", "/api/tasks/duties/done", body: input)
                                }
                            }
                        }
                        .buttonStyle(PillButtonStyle(filled: true))
                        .disabled(busy)
                    }
                }
            }
            .opacity(active ? 1 : 0.6)
            .moduleCard()
        }
    }

    // MARK: - Veiksmai

    private func addQuick() async {
        let text = quick.trimmingCharacters(in: .whitespaces)
        guard text.count >= 3 else { return }
        await act("Pridėta: „\(text)\".") {
            try await app.api.run("POST", "/api/tasks", body: WorkTaskInput(title: text))
        }
        if error == nil { quick = "" }
    }

    private func act(_ text: String, _ work: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        error = nil
        notice = nil
        do {
            try await work()
            notice = text
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        await load()
        busy = false
    }

    private func load() async {
        let key = loadKey
        loading = true
        do {
            if tab == "tasks" {
                let l: WorkTaskList = try await app.api.get("/api/tasks", query: ["scope": scope, "status": status])
                if key == loadKey { list = l }
            } else {
                let d: Duties = try await app.api.get("/api/tasks/duties")
                duties = d.items
            }
            if !busy { error = nil }
        } catch {
            app.handle(error)
            if key == loadKey { self.error = moduleMessage(error) }
        }
        loading = false
    }
}

/// „Nauja užduotis" / „Keisti užduotį": ką padaryti, objektas, terminas, kam.
private struct TaskFormSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let target: TaskFormTarget
    let selfId: String?
    let onDone: (String) -> Void

    @State private var title = ""
    @State private var note = ""
    @State private var siteId = ""
    @State private var due = ""
    @State private var people: Set<String> = []
    @State private var options: WorkTaskOptions?
    @State private var saving = false
    @State private var error: String?
    @State private var ready = false

    private var editing: WorkTask? {
        if case let .edit(t) = target { return t }
        return nil
    }

    private var onlySelf: Bool {
        guard let selfId else { return false }
        return people == [selfId]
    }

    private var groups: [(title: String, people: [WorkTaskOptions.Person])] {
        var order: [String] = []
        var map: [String: [WorkTaskOptions.Person]] = [:]
        for p in options?.people ?? [] {
            let key = p.position?.label ?? "Be pareigų"
            if map[key] == nil { order.append(key) }
            map[key, default: []].append(p)
        }
        return order.map { (title: $0, people: map[$0] ?? []) }
    }

    private func groupTitle(_ index: Int) -> String {
        let name = groups[index].title
        if index > 0 { return name }
        let head = editing == nil ? "Kam (galima keliems)" : "Kam"
        return "\(head) · \(name)"
    }

    private var saveLabel: String {
        if saving { return "Saugoma…" }
        if editing != nil || onlySelf { return "Išsaugoti" }
        return people.count > 1 ? "Paskirti (\(people.count))" : "Paskirti"
    }

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    Section { ErrorBanner(message: error) }
                }
                Section {
                    TextField("Ką padaryti", text: $title, axis: .vertical).lineLimit(1...3)
                    TextField("Paaiškinimas (neprivaloma)", text: $note, axis: .vertical).lineLimit(1...4)
                    Picker("Objektas (neprivaloma)", selection: $siteId) {
                        Text("— be objekto —").tag("")
                        ForEach(options?.sites ?? []) { s in
                            Text("\(s.code) \(s.name)").tag(s.id)
                        }
                    }
                }
                Section("Terminas (neprivaloma)") {
                    let shortcuts = WorkTaskRules.dueShortcuts(LocalDate.today())
                    HStack(spacing: 6) {
                        ForEach(shortcuts.indices, id: \.self) { i in
                            Button(shortcuts[i].label) { due = shortcuts[i].value }
                                .buttonStyle(PillButtonStyle(filled: due == shortcuts[i].value))
                        }
                    }
                    .font(.caption)
                    if !due.isEmpty {
                        ModuleDateField(title: "Terminas", value: $due)
                    }
                }
                ForEach(groups.indices, id: \.self) { g in
                    Section(groupTitle(g)) {
                        ForEach(groups[g].people) { p in
                            personRow(p)
                        }
                    }
                }
            }
            .disabled(saving)
            .navigationTitle(editing.map { "Keisti užduotį #\($0.no ?? 0)" } ?? "Nauja užduotis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saveLabel) { Task { await save() } }
                        .disabled(saving || title.trimmingCharacters(in: .whitespaces).count < 3 || people.isEmpty)
                }
            }
            .task { await prepare() }
        }
        .interactiveDismissDisabled(saving)
    }

    private func personRow(_ p: WorkTaskOptions.Person) -> some View {
        let on = people.contains(p.id)
        var name = p.name
        if p.id == selfId { name += " (aš)" }
        if !(p.hasLogin ?? true) { name += " (neprisijungęs)" }
        return Button {
            if editing != nil {
                people = [p.id]
            } else if on {
                people.remove(p.id)
            } else {
                people.insert(p.id)
            }
        } label: {
            HStack {
                Image(systemName: on ? "checkmark.square.fill" : "square").foregroundStyle(Theme.primary)
                Text(name).foregroundStyle(Theme.text)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func prepare() async {
        if !ready {
            ready = true
            if let t = editing {
                title = t.title
                note = t.note ?? ""
                siteId = t.site?.id ?? ""
                due = t.due.map { String($0.prefix(10)) } ?? ""
                people = [t.assignee.id]
            } else if let selfId {
                people = [selfId]
            }
        }
        do {
            options = try await app.api.get("/api/tasks/options", as: WorkTaskOptions.self)
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
    }

    private func save() async {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.count >= 3, !people.isEmpty else { return }
        saving = true
        error = nil
        do {
            if let t = editing {
                let input = WorkTaskUpdateInput(
                    title: name, note: text.isEmpty ? nil : text, siteId: siteId.isEmpty ? nil : siteId,
                    assigneeId: people.first ?? t.assignee.id, due: due.isEmpty ? nil : due)
                try await app.api.run("PUT", "/api/tasks/\(t.id)", body: input)
                onDone("Užduotis pakeista.")
            } else {
                // Tik sau — tuščias sąrašas (serveris priskiria prisijungusiam).
                let ids = onlySelf ? [] : (options?.people ?? []).map(\.id).filter { people.contains($0) }
                let input = WorkTaskInput(title: name, note: text.isEmpty ? nil : text,
                                          siteId: siteId.isEmpty ? nil : siteId, assigneeIds: ids,
                                          due: due.isEmpty ? nil : due)
                try await app.api.run("POST", "/api/tasks", body: input)
                onDone(onlySelf ? "Užduotis pridėta."
                    : (people.count > 1 ? "Paskirta \(people.count) žmonėms." : "Užduotis paskirta."))
            }
            dismiss()
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        saving = false
    }
}
