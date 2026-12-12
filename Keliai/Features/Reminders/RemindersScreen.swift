import KeliaiKit
import SwiftUI

private struct ReminderUndo {
    let text: String
    let run: () async throws -> Void
}

/// „Priminimai" (veb `/m/priminimai`): kas nesuvesta ir kas laukia; nustatymai — ką ir kada priminti.
struct RemindersScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var data: Reminders?
    @State private var loading = false
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?
    @State private var undo: ReminderUndo?
    @State private var dismissing: ReminderItem?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if let error { ErrorBanner(message: error) { Task { await load() } } }
                if let undo {
                    HStack {
                        Text(undo.text).font(.footnote).foregroundStyle(Theme.submitted)
                        Spacer(minLength: 8)
                        Button("Atšaukti") { Task { await runUndo(undo) } }
                            .buttonStyle(PillButtonStyle())
                            .disabled(busy)
                    }
                    .padding(10)
                    .background(Theme.submittedBackground, in: RoundedRectangle(cornerRadius: 10))
                }
                if let notice { NoticeText(text: notice) }
                if let data {
                    items(data)
                    ReminderPrefsCard(data: data) { text in
                        notice = text
                        Task { await load() }
                    }
                    ReminderPushCard(data: data) { text in
                        notice = text
                        Task { await load() }
                    }
                    // „Kas ką gauna" — aprašymas programėlėje (vebe nuoroda rodoma visada).
                    NavigationLink {
                        RemindersGuideScreen()
                    } label: {
                        Label("Kas kokius priminimus ir užduotis gauna", systemImage: "info.circle")
                            .font(.footnote)
                    }
                    .buttonStyle(.borderless)
                } else if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(24)
                }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Priminimai")
        // Priminimai peržiūrėti — skaičius nuo programėlės piktogramos nuimamas.
        .onAppear { PushCenter.clearBadge() }
        .task(id: app.revision) { await load() }
        .sheet(item: $dismissing) { item in
            ReminderDismissSheet(item: item) { dates in
                Task { await markIdle(item, dates) }
            }
        }
    }

    @ViewBuilder
    private func items(_ data: Reminders) -> some View {
        if data.items.isEmpty {
            ModuleEmpty(title: data.prefs.kinds.isEmpty && !data.available.isEmpty
                ? "Priminimai išjungti — įjunkite žemiau, ką norite matyti."
                : "Viskas suvesta — priminimų nėra.")
        }
        ForEach(ReminderRules.itemKinds, id: \.self) { kind in
            let group = data.items.filter { $0.kind == kind }
            if !group.isEmpty {
                Text(ReminderRules.title(kind)).font(.subheadline.bold()).foregroundStyle(Theme.text)
                ForEach(group) { item in
                    if item.task != nil || item.duty != nil {
                        taskRow(item)
                    } else {
                        factRow(item)
                    }
                }
            }
        }
    }

    private func factRow(_ item: ReminderItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            if !item.detail.isEmpty {
                Text(item.detail).font(.caption).foregroundStyle(Theme.muted)
            }
            if !item.dates.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(item.dates, id: \.self) { date in
                        Button(IsoStamp.md(date)) { open(item, date) }
                            .buttonStyle(PillButtonStyle())
                    }
                }
            } else if item.kind == "approvals" {
                Button("Atidaryti") { open(item, nil) }
                    .buttonStyle(PillButtonStyle())
            }
            if !item.dismissKeys.isEmpty && !item.dates.isEmpty {
                Button("Nedirbta…") { dismissing = item }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .disabled(busy)
            }
        }
        .moduleCard()
    }

    private func taskRow(_ item: ReminderItem) -> some View {
        let overdue = item.task?.overdue ?? item.duty?.overdue ?? false
        let note = item.task?.note ?? item.duty?.note
        let canDone = item.duty != nil || (item.task?.mine ?? false)
        let detail = [item.site?.code, item.detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text(detail).font(.caption).foregroundStyle(overdue ? Theme.error : Theme.muted)
                if let note, !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(Theme.text)
                }
            }
            Spacer(minLength: 0)
            if canDone {
                Button("Atlikta") { Task { await done(item) } }
                    .buttonStyle(PillButtonStyle(filled: true))
                    .disabled(busy)
            }
        }
        .moduleCard()
    }

    // MARK: - Veiksmai

    /// Dienos mygtukas: atidaro tą objektą ir dieną („Žmonės" — valandoms, kitaip „Darbai").
    private func open(_ item: ReminderItem, _ date: String?) {
        if item.kind == "approvals" || item.site == nil {
            let path = (item.href ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if let url = URL(string: path, relativeTo: app.server.url) { openURL(url) }
            return
        }
        if let site = item.site { app.siteId = site.id }
        if let date, let day = LocalDate(String(date.prefix(10))) { app.date = day }
        if item.kind == "hours" {
            Prefs.set("field.view", "day")
            app.tab = .people
        } else {
            Prefs.set("field.works", "site")
            Prefs.set("field.works.view", "day")
            app.tab = .works
        }
        app.showHome = false
        dismiss()
    }

    private func act(_ work: () async throws -> Void) async -> Bool {
        guard !busy else { return false }
        busy = true
        error = nil
        notice = nil
        var ok = true
        do {
            try await work()
        } catch {
            ok = false
            app.handle(error)
            self.error = moduleMessage(error)
        }
        await load()
        busy = false
        if ok { app.changed() }
        return ok
    }

    private func done(_ item: ReminderItem) async {
        let api = app.api
        if let duty = item.duty {
            let body = DutyDoneInput(ruleId: duty.ruleId, period: duty.period)
            let ok = await act { try await api.run("POST", "/api/tasks/duties/done", body: body) }
            if ok {
                undo = ReminderUndo(text: "Atlikta: \(item.title)") {
                    try await api.run("POST", "/api/tasks/duties/undo", body: body)
                }
            }
        } else if let task = item.task {
            let ok = await act { try await api.run("POST", "/api/tasks/\(task.id)/done", body: EmptyBody()) }
            if ok {
                undo = ReminderUndo(text: "Atlikta: \(item.title)") {
                    try await api.run("POST", "/api/tasks/\(task.id)/reopen")
                }
            }
        }
    }

    private func markIdle(_ item: ReminderItem, _ dates: [String]) async {
        // Raktas — pagal datos vietą sąraše (kaip vebe); neatitikus nieko nesiunčiame.
        var keys: [String] = []
        for date in dates {
            guard let i = item.dates.firstIndex(of: date), i < item.dismissKeys.count else {
                error = "Nepavyko pažymėti „Nedirbta\" — atnaujinkite sąrašą ir bandykite dar kartą."
                return
            }
            keys.append(item.dismissKeys[i])
        }
        guard !keys.isEmpty else { return }
        let api = app.api
        let body = ReminderKeysInput(keys: keys)
        let ok = await act { try await api.run("POST", "/api/reminders/dismiss", body: body) }
        if ok {
            undo = ReminderUndo(text: "Pažymėta „Nedirbta\": \(keys.count) d.") {
                try await api.run("POST", "/api/reminders/restore", body: body)
            }
        }
    }

    private func runUndo(_ item: ReminderUndo) async {
        let ok = await act { try await item.run() }
        if ok { undo = nil }
    }

    private func load() async {
        loading = true
        do {
            let r: Reminders = try await app.api.get("/api/reminders")
            data = r
            if !busy { error = nil }
        } catch {
            app.handle(error)
            if data == nil { self.error = moduleMessage(error) }
        }
        loading = false
    }
}

/// „Nedirbta…": kurias dienas objekte nedirbta — jų priminimas dings visiems.
private struct ReminderDismissSheet: View {
    let item: ReminderItem
    let onDone: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Kurias dienas objekte nedirbta (lietus, nebuvo fronto)? Jų priminimas dings visiems.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                Section {
                    ForEach(item.dates, id: \.self) { date in
                        Button {
                            if picked.contains(date) { picked.remove(date) } else { picked.insert(date) }
                        } label: {
                            HStack {
                                Image(systemName: picked.contains(date) ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(Theme.primary)
                                Text(String(date.prefix(10))).foregroundStyle(Theme.text)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle(item.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Pažymėti nedirbta") {
                        onDone(item.dates.filter { picked.contains($0) })
                        dismiss()
                    }
                    .disabled(picked.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// „Pranešimai šiame įrenginyje" (veb `Device`): pranešimai į telefoną per APNs.
private struct ReminderPushCard: View {
    @Environment(AppModel.self) private var app
    let data: Reminders
    let onDone: (String) -> Void

    @State private var on = false
    @State private var busy = false
    @State private var error: String?

    private var readOnly: Bool { data.readOnly ?? false }
    private var devices: Int { data.push?.devices ?? 0 }
    private var owner: String? { PushCenter.owner(server: app.server, me: app.me) }

    private var hint: String {
        let state = on
            ? "Šis įrenginys gauna priminimus — net kai programa uždaryta."
            : "Įjunkite, kad priminimai ateitų kaip pranešimas į telefoną ar kompiuterį."
        return devices > 0 ? state + " Jūsų įrenginių, gaunančių pranešimus: \(devices)." : state
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Pranešimai šiame įrenginyje", systemImage: "bell")
                .font(.subheadline.bold())
                .foregroundStyle(Theme.text)
            if let error { ErrorBanner(message: error) }
            if data.push?.apns != true {
                Text("Pranešimai į telefoną serveryje dar neįjungti — priminimai matomi tik čia.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            } else {
                Text(hint).font(.footnote).foregroundStyle(Theme.muted)
                HStack(spacing: 8) {
                    if on {
                        Button("Išjungti") { disable() }
                            .buttonStyle(PillButtonStyle())
                    } else {
                        Button("Įjungti pranešimus") { enable() }
                            .buttonStyle(PillButtonStyle(filled: true))
                    }
                    if devices > 0 {
                        Button("Siųsti bandomąjį") { sendTest() }
                            .buttonStyle(PillButtonStyle())
                    }
                }
                .disabled(busy || readOnly)
            }
        }
        .moduleCard()
        .task { await refresh() }
    }

    /// „Įjungta" — tik jei leidimas telefone tebegalioja; tada registracija serveryje pakartojama.
    private func refresh() async {
        on = await PushCenter.shared.status(for: owner)
        guard on, !readOnly, data.push?.apns == true, let owner else { return }
        await PushCenter.shared.refresh(api: app.api, owner: owner)
        on = await PushCenter.shared.status(for: owner)
    }

    private func enable() {
        guard let owner else { return }
        let api = app.api
        run {
            try await PushCenter.shared.enable(api: api, owner: owner)
            return "Pranešimai šiame įrenginyje įjungti."
        }
    }

    private func disable() {
        let api = app.api
        run {
            try await PushCenter.shared.disable(api: api)
            return "Pranešimai šiame įrenginyje išjungti."
        }
    }

    private func sendTest() {
        let api = app.api
        run {
            let r = try await api.send("POST", "/api/reminders/push/test", body: EmptyBody(), as: PushTestResult.self)
            return r.sent > 0
                ? "Bandomasis pranešimas išsiųstas (įrenginių: \(r.sent))."
                : "Nepavyko išsiųsti — įjunkite pranešimus iš naujo."
        }
    }

    private func run(_ work: @escaping () async throws -> String) {
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                let text = try await work()
                on = PushCenter.shared.isOn(for: owner)
                onDone(text)
            } catch {
                on = PushCenter.shared.isOn(for: owner)
                app.handle(error)
                self.error = (error as? PushError)?.text ?? moduleMessage(error)
            }
            busy = false
        }
    }
}

/// „Ką ir kada priminti": rūšys, dažnumas ir laikas (`PUT /api/reminders/prefs`).
private struct ReminderPrefsCard: View {
    @Environment(AppModel.self) private var app
    let data: Reminders
    let onSaved: (String) -> Void

    @State private var saving = false
    @State private var error: String?

    private var readOnly: Bool { data.readOnly ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ką ir kada priminti").font(.subheadline.bold()).foregroundStyle(Theme.text)
            if readOnly {
                NoticeText(text: "Žiūrite kaip kitas asmuo — nustatymai tik peržiūrai.")
            }
            if let error { ErrorBanner(message: error) }
            if data.available.isEmpty {
                Text("Jūsų rolei priminimų dar nėra.").font(.footnote).foregroundStyle(Theme.muted)
            } else {
                ForEach(data.available, id: \.self) { kind in
                    Toggle(isOn: Binding(
                        get: { data.prefs.kinds.contains(kind) },
                        set: { on in
                            var kinds = data.prefs.kinds.filter { $0 != kind }
                            if on { kinds.append(kind) }
                            save(kinds: kinds, time: data.prefs.time, frequency: data.prefs.frequency)
                        })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ReminderRules.title(kind)).font(.subheadline).foregroundStyle(Theme.text)
                            Text(ReminderRules.hint(kind)).font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                }
                HStack(spacing: 8) {
                    Text("Pranešimas").font(.subheadline)
                    Picker("Pranešimas", selection: Binding(
                        get: { data.prefs.frequency },
                        set: { save(kinds: data.prefs.kinds, time: data.prefs.time, frequency: $0) })) {
                        Text(ReminderRules.frequencyLabel("daily")).tag("daily")
                        Text(ReminderRules.frequencyLabel("weekly")).tag("weekly")
                    }
                    .labelsHidden()
                    Text("apie").font(.subheadline)
                    Picker("Laikas", selection: Binding(
                        get: { data.prefs.time },
                        set: { save(kinds: data.prefs.kinds, time: $0, frequency: data.prefs.frequency) })) {
                        if !ReminderRules.times.contains(data.prefs.time) {
                            Text(data.prefs.time).tag(data.prefs.time)
                        }
                        ForEach(ReminderRules.times, id: \.self) { t in
                            Text(t).tag(t)
                        }
                    }
                    .labelsHidden()
                }
                Text("Pranešimas siunčiamas, tik jei yra ką priminti, ir tik į įrenginius, kuriuose pranešimai įjungti "
                    + "(pirmadienį šventė — kitą darbo dieną). Šiame sąraše priminimai matomi visada."
                    + ((data.prefs.custom ?? true) ? "" : " Dabar — numatytieji pagal pareigas."))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
        .disabled(readOnly || saving)
        .moduleCard()
    }

    private func save(kinds: [String], time: String, frequency: String) {
        guard !saving, !readOnly else { return }
        saving = true
        error = nil
        // Rūšys siunčiamos kaip yra (kaip vebe) — nežinomų čia neišmetame.
        let ordered = kinds
        Task {
            do {
                try await app.api.run("PUT", "/api/reminders/prefs",
                                      body: ReminderPrefsInput(kinds: ordered, time: time, frequency: frequency))
                onSaved("Išsaugota.")
            } catch {
                app.handle(error)
                self.error = moduleMessage(error)
            }
            saving = false
        }
    }
}
