import KeliaiKit
import SwiftUI

/// Darbai (docs/04): dienos vaizdas — kas šiandien planuota ir kiek atlikta.
/// „Šis objektas" — `GET /api/field/day`; „Mano objektai" / „Visi" — `GET /api/field/works`.
struct WorksScreen: View {
    @Environment(AppModel.self) private var app

    /// Pasirinkta šiame ekrane; `nil` — iš nustatymų (`field.works`) arba numatytoji pagal pareigas.
    @State private var scopeChoice: String?
    /// „Diena | Savaitė" (`field.works.view`); numatytasis — savaitė, kaip vebe.
    @State private var viewChoice: String?
    @State private var day: FieldDay?
    @State private var multi: FieldWorks?
    @State private var multiScope = ""
    @State private var loadError: String?
    @State private var saveError: String?
    /// Dar neperkrauti kiekiai (eilutės id → kiekis): rodomi iškart, klaidos atveju nuimami.
    @State private var overrides: [String: Double] = [:]
    @State private var saving = 0
    @State private var saveSeq = 0
    /// Eilutės, kurių kiekis dabar rašomas: kol neatsakyta, antro rašymo nepradedame.
    @State private var writing: Set<String> = []

    private struct LoadParams: Equatable {
        let scope: String
        let siteId: String
        let date: String
    }

    private var scope: String {
        let manager = app.me?.isManager ?? false
        if let v = scopeChoice ?? Prefs.string("field.works") {
            if v == "site" || v == "mine" || (v == "all" && manager) { return v }
        }
        // PV pirmą kartą mato visus savo objektus, DV — pasirinktą objektą.
        return app.me?.position == Position.pv ? "mine" : "site"
    }

    private var scopeBinding: Binding<String> {
        Binding(
            get: { scope },
            set: { value in
                scopeChoice = value
                Prefs.set("field.works", value)
            })
    }

    private var view: String {
        (viewChoice ?? Prefs.string("field.works.view")) == "day" ? "day" : "week"
    }

    private var viewBinding: Binding<String> {
        Binding(
            get: { view },
            set: { value in
                viewChoice = value
                Prefs.set("field.works.view", value)
            })
    }

    private var scopeOptions: [(String, String)] {
        var options: [(String, String)] = [("site", "Šis objektas"), ("mine", "Mano objektai")]
        if app.me?.isManager ?? false { options.append(("all", "Visi")) }
        return options
    }

    private var params: LoadParams {
        let s = scope
        return LoadParams(scope: s, siteId: s == "site" ? (app.siteId ?? "") : "", date: app.date.description)
    }

    private var loadKey: String {
        let p = params
        return "\(p.scope)|\(p.siteId)|\(p.date)|\(app.revision)"
    }

    /// Dienos duomenys, jei jie — pasirinkto objekto ir dienos.
    private var currentDay: FieldDay? {
        guard let day else { return nil }
        let p = params
        return day.siteId == p.siteId && String(day.date.prefix(10)) == p.date ? day : nil
    }

    private var currentMulti: FieldWorks? {
        guard let multi else { return nil }
        let p = params
        return multiScope == p.scope && String(multi.date.prefix(10)) == p.date ? multi : nil
    }

    var body: some View {
        DayScreen(weekly: view == "week") {
            Segmented(options: [("day", "Diena"), ("week", "Savaitė")], selection: viewBinding)
            Segmented(options: scopeOptions, selection: scopeBinding)
        } content: {
            if view == "week" {
                WorksWeekView(scope: scope)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            if let saveError {
                                ErrorBanner(message: saveError)
                            }
                            lists(proxy)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .refreshable { await Task { await load() }.value }
                }
            }
        }
        .task(id: loadKey) { await load() }
        .onAppear { Prefs.set("m.work", "darbai") }
    }

    // MARK: - Turinys

    @ViewBuilder
    private func lists(_ proxy: ScrollViewProxy) -> some View {
        if scope == "site" {
            if let d = currentDay {
                if let loadError { retryBanner(loadError) }
                siteContent(d, proxy)
            } else if let loadError {
                retryBanner(loadError)
            } else {
                loadingView
            }
        } else {
            if let m = currentMulti {
                if let loadError { retryBanner(loadError) }
                multiContent(m, proxy)
            } else if let loadError {
                retryBanner(loadError)
            } else {
                loadingView
            }
        }
    }

    private var loadingView: some View {
        ProgressView()
            .frame(maxWidth: .infinity)
            .padding(24)
    }

    private func retryBanner(_ message: String) -> some View {
        ErrorBanner(message: message) { Task { await load() } }
    }

    private func emptyText(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(16)
    }

    @ViewBuilder
    private func siteContent(_ d: FieldDay, _ proxy: ScrollViewProxy) -> some View {
        if d.locked {
            NoticeText(text: "Mėnuo užrakintas — keisti negalima.")
        }
        if d.estimateId != nil || !d.works.isEmpty || !d.behindWorks.isEmpty {
            WorksListView(
                works: d.works, behind: d.behindWorks, others: d.otherWorks, overrides: overrides,
                disabled: d.locked, date: d.date, writing: writing,
                onDone: { work, quantity in save(work, quantity, date: d.date) },
                onReveal: { id in reveal(id, proxy) },
                voiceSiteId: app.has("voice") && d.estimateId != nil ? d.siteId : nil,
                onVoice: { picks in await saveVoice(picks, date: d.date) })
                // Objektas ir diena: pasikeitus — nauja būsena (pasirinkti darbai, ✓ tikslai).
                .id("\(d.siteId).\(d.date)")
        }
        if d.estimateId == nil {
            emptyText("Objektas be sutartinės sąmatos — darbų sąrašo nėra.")
        }
    }

    @ViewBuilder
    private func multiContent(_ m: FieldWorks, _ proxy: ScrollViewProxy) -> some View {
        // Dienos vaizde nerodomi objektai, kurių darbai tik kitomis savaitės dienomis (tušti blokai).
        let sites = m.sites.filter { !$0.works.isEmpty || !$0.behindWorks.isEmpty }
        if sites.isEmpty {
            emptyText(scope == "mine"
                ? "Šiai dienai jūsų objektuose darbų nesuplanuota ir atsilikimų nėra."
                : "Šiai dienai darbų nesuplanuota.")
        } else {
            ForEach(sites) { s in
                VStack(alignment: .leading, spacing: 8) {
                    siteTitle(s)
                    WorksListView(
                        works: s.works, behind: s.behindWorks, others: [], overrides: overrides,
                        disabled: s.locked, date: m.date, writing: writing,
                        onDone: { work, quantity in save(work, quantity, date: m.date) },
                        onReveal: { id in reveal(id, proxy) })
                        .id("\(s.siteId).\(m.date)")
                }
                .padding(.bottom, 8)
            }
        }
    }

    private func siteTitle(_ s: FieldWorks.SiteWorks) -> some View {
        let rest = " · " + String(s.siteName.prefix(60)) + (s.locked ? " · užrakinta" : "")
        return (Text(s.siteCode).bold() + Text(rest))
            .font(.subheadline)
            .foregroundStyle(Theme.text)
            .lineLimit(2)
    }

    private func reveal(_ id: String, _ proxy: ScrollViewProxy) {
        withAnimation { proxy.scrollTo(id, anchor: .center) }
    }

    // MARK: - Duomenys

    private func load() async {
        let p = params
        let seq = saveSeq
        do {
            if p.scope == "site" {
                guard !p.siteId.isEmpty else { return }
                let d: FieldDay = try await app.api.get(
                    "/api/field/day", query: ["siteId": p.siteId, "date": p.date])
                guard p == params else { return }
                day = d
            } else {
                let w: FieldWorks = try await app.api.get(
                    "/api/field/works", query: ["date": p.date, "scope": p.scope])
                guard p == params else { return }
                multi = w
                multiScope = p.scope
            }
            loadError = nil
            // Švieži duomenys jau su įrašytais kiekiais — laikinų reikšmių nebereikia.
            if saving == 0 && seq == saveSeq { overrides = [:] }
        } catch {
            guard p == params else { return }
            app.handle(error)
            loadError = (error as? APIError)?.message ?? error.localizedDescription
        }
    }

    /// Balso pasiūlymai įrašomi po vieną (kaip web `applyVoice`); grąžina neįrašytų eilučių id ir
    /// pirmą serverio atsakymą. Eilutės žymimos `writing` / `saving` kaip rankinis ✓ — lygiagretus
    /// įkėlimas laikinų reikšmių nenuima, o ta pati eilutė tuo pat metu nerašoma du kartus.
    private func saveVoice(_ picks: [VoicePick], date: String) async -> VoiceApplyResult {
        var out = VoiceApplyResult()
        var written = 0
        for p in picks {
            let id = p.id
            // Dar nebaigtas rankinis tos pačios eilutės įrašas — palaukiama (iki ~5 s).
            var waited = 0
            while writing.contains(id) && waited < 50 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                waited += 1
            }
            if writing.contains(id) {
                out.failed.append(id)
                continue
            }
            writing.insert(id)
            let previous = overrides[id]
            overrides[id] = p.quantity
            saving += 1
            saveSeq += 1
            let input = ProgressInput(estimateLineId: id, date: String(date.prefix(10)), quantity: p.quantity)
            do {
                try await app.api.run("PUT", "/api/field/progress", body: input)
                written += 1
            } catch {
                if overrides[id] == p.quantity { overrides[id] = previous }
                app.handle(error)
                out.failed.append(id)
                if out.message == nil, let api = error as? APIError, api.status > 0 { out.message = api.message }
            }
            saving -= 1
            writing.remove(id)
        }
        if written > 0 { app.changed() }
        return out
    }

    /// `PUT /api/field/progress` nustato dienos kiekį (0 — pašalinti). Reikšmė rodoma iškart.
    private func save(_ work: FieldWork, _ quantity: Double, date: String) {
        let id = work.estimateLineId
        // Du lygiagretūs rašymai tai pačiai eilutei gali atsakyti ne ta tvarka — antras nepriimamas.
        guard !writing.contains(id) else { return }
        writing.insert(id)
        let previous = overrides[id]
        overrides[id] = quantity
        saveError = nil
        saving += 1
        saveSeq += 1
        let input = ProgressInput(estimateLineId: id, date: String(date.prefix(10)), quantity: quantity)
        Task {
            do {
                try await app.api.run("PUT", "/api/field/progress", body: input)
                saving -= 1
                writing.remove(id)
                app.changed()
            } catch {
                saving -= 1
                writing.remove(id)
                if overrides[id] == quantity { overrides[id] = previous }
                app.handle(error)
                saveError = (error as? APIError)?.message ?? error.localizedDescription
            }
        }
    }
}

// MARK: - Vieno objekto darbų sąrašas

private struct WorkRow: Identifiable {
    let work: FieldWork
    /// Prieš eilutę rodoma skyriaus antraštė.
    let head: Bool
    /// Sąmatos dalis — tik kai dalių daugiau nei viena ir ji pasikeitė.
    let part: String?

    var id: String { work.estimateLineId }
}

private struct WorkGroup: Identifiable {
    let id: Int
    let section: String
    var items: [FieldWork]
}

/// Dienos darbų sąrašas (`WorksList`, dienos vaizdas): planas, „Nebaigti darbai", „Baigti darbai",
/// „Pasirinkti darbus". Būsena (pasirinkti darbai, ✓ tikslai) — vienam objektui ir dienai.
struct WorksListView: View {
    let works: [FieldWork]
    let behind: [FieldWork]
    let others: [FieldWork]
    let overrides: [String: Double]
    let disabled: Bool
    /// Rodoma diena (`YYYY-MM-DD…`) — eilutės iki fakto sulyginimo dienos nekeičiamos.
    let date: String
    /// Eilutės, kurių kiekis dabar rašomas.
    let writing: Set<String>
    let onDone: (FieldWork, Double) -> Void
    let onReveal: (String) -> Void
    /// Balso įvedimas (modulis `voice`) — tik vieno objekto dienai su sąmata.
    let voiceSiteId: String?
    let onVoice: (([VoicePick]) async -> VoiceApplyResult)?

    @State private var extra: [FieldWork] = []
    @State private var behindTargets: [String: Double] = [:]
    /// Darbai, kurie šiame ekrane buvo matyti nebaigti: įvedus paskutinį kiekį eilutė lieka vietoje.
    @State private var seenOpen: Set<String>
    @State private var behindOpen = false
    @State private var finishedOpen = false
    @State private var picking = false
    @State private var speaking = false
    @State private var editingWork: FieldWork?
    @State private var editingOpen = false
    @State private var text = ""
    @State private var flash: String?
    @State private var inputError: String?

    init(works: [FieldWork], behind: [FieldWork], others: [FieldWork], overrides: [String: Double],
         disabled: Bool, date: String, writing: Set<String>,
         onDone: @escaping (FieldWork, Double) -> Void, onReveal: @escaping (String) -> Void,
         voiceSiteId: String? = nil, onVoice: (([VoicePick]) async -> VoiceApplyResult)? = nil) {
        self.works = works
        self.behind = behind
        self.others = others
        self.overrides = overrides
        self.disabled = disabled
        self.date = date
        self.writing = writing
        self.onDone = onDone
        self.onReveal = onReveal
        self.voiceSiteId = voiceSiteId
        self.onVoice = onVoice
        var open = Set<String>()
        for w in works where !WorksListView.isFinished(w) { open.insert(w.estimateLineId) }
        _seenOpen = State(initialValue: open)
    }

    /// Visiškai atliktas pagal sąmatą.
    static func isFinished(_ w: FieldWork) -> Bool {
        w.contractQty > 0 && Rules.round4(w.doneTotalQty) >= w.contractQty
    }

    /// Faktas sulygintas pagal matavimą iki šios dienos — keisti gali tik vadovas (`lineDayClosed`).
    private func measured(_ w: FieldWork) -> Bool {
        guard let until = w.lockedUntil else { return false }
        return String(date.prefix(10)) <= String(until.prefix(10))
    }

    private struct Derived {
        var open: [WorkRow] = []
        var finished: [WorkRow] = []
        var behind: [WorkRow] = []
        var listIds = Set<String>()
        var lockedIds = Set<String>()
        var doneCount = 0
        var hasPlan = false
    }

    private func applied(_ w: FieldWork) -> FieldWork {
        guard let q = overrides[w.estimateLineId] else { return w }
        var copy = w
        copy.doneQty = q
        return copy
    }

    private func rows(_ list: [FieldWork], multiPart: Bool) -> [WorkRow] {
        var out: [WorkRow] = []
        for (i, w) in list.enumerated() {
            let prev: FieldWork? = i > 0 ? list[i - 1] : nil
            let head = prev == nil || prev?.part != w.part || prev?.section != w.section
            let part: String? = (head && multiPart && prev?.part != w.part) ? w.part : nil
            out.append(WorkRow(work: w, head: head, part: part))
        }
        return out
    }

    private func derive() -> Derived {
        let baseIds = Set(works.map(\.estimateLineId))
        var fresh: [String: FieldWork] = [:]
        for w in others { fresh[w.estimateLineId] = w }
        for w in behind { fresh[w.estimateLineId] = w }
        var extraNow: [FieldWork] = []
        for e in extra where !baseIds.contains(e.estimateLineId) {
            extraNow.append(fresh[e.estimateLineId] ?? e)
        }
        let extraIds = Set(extraNow.map(\.estimateLineId))
        let list = (works + extraNow).map { applied($0) }.sorted { $0.order < $1.order }

        var parts = Set<String>()
        for w in works { parts.insert(w.part) }
        for w in behind { parts.insert(w.part) }
        for w in others { parts.insert(w.part) }
        let multiPart = parts.count > 1

        var open: [FieldWork] = []
        var finished: [FieldWork] = []
        var d = Derived()
        for w in list {
            let id = w.estimateLineId
            d.listIds.insert(id)
            if w.doneQty > 0 { d.lockedIds.insert(id) }
            if !WorksListView.isFinished(w) || seenOpen.contains(id) || extraIds.contains(id) {
                open.append(w)
            } else {
                finished.append(w)
            }
        }
        let behindVisible = behind.filter { !d.listIds.contains($0.estimateLineId) }
        d.open = rows(open, multiPart: multiPart)
        d.finished = rows(finished, multiPart: multiPart)
        d.behind = rows(behindVisible, multiPart: multiPart)
        d.doneCount = open.filter { $0.doneQty > 0 }.count
        d.hasPlan = works.contains { $0.plannedQty > 0 }
        return d
    }

    var body: some View {
        let m = derive()
        VStack(alignment: .leading, spacing: 10) {
            header(m)
            if let inputError { ErrorBanner(message: inputError) }
            if !m.hasPlan {
                Text("Šiai dienai plano nėra — pasirinkite darbus arba suplanuokite kompiuteryje (Objektai → objektas → Planas).")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            if m.open.isEmpty {
                Text(m.finished.isEmpty
                    ? "Šiai dienai darbų nesuplanuota. Pridėkite iš sąmatos arba suplanuokite kompiuteryje."
                    : "Šios dienos suplanuoti darbai jau baigti.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
            } else {
                workPanel(m.open)
            }
            if !m.behind.isEmpty {
                behindPanel(m.behind)
            }
            if !m.finished.isEmpty {
                finishedPanel(m.finished)
            }
        }
        .sheet(isPresented: $picking) {
            WorkPickerSheet(others: others, selected: m.listIds) { w in
                toggle(w, selected: m.listIds.contains(w.estimateLineId),
                       locked: m.lockedIds.contains(w.estimateLineId))
            }
        }
        .sheet(isPresented: $speaking) {
            if let siteId = voiceSiteId {
                VoiceSheet(siteId: siteId, date: date) { picks in await applyVoice(picks, listIds: m.listIds) }
            }
        }
        .alert(editingTitle, isPresented: $editingOpen) {
            TextField(editingWork?.unit ?? "", text: $text)
                .keyboardType(.decimalPad)
            Button("Įrašyti") { commitText() }
            Button("Atšaukti", role: .cancel) {}
        }
    }

    private var editingTitle: String {
        guard let w = editingWork else { return "" }
        let no = w.no.map { $0 + " " } ?? ""
        return String((no + w.description).prefix(80))
    }

    // MARK: Dalys

    private func header(_ m: Derived) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Šios dienos planas")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
            Text("atlikta \(m.doneCount) iš \(m.open.count)")
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
            if voiceSiteId != nil, onVoice != nil, !disabled {
                Button {
                    speaking = true
                } label: {
                    Label("Pasakyti", systemImage: "mic")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.borderless)
            }
            if !others.isEmpty {
                Button {
                    picking = true
                } label: {
                    Label("Pasirinkti darbus", systemImage: "list.clipboard")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.borderless)
            }
        }
    }

    @ViewBuilder
    private func groupHeader(_ row: WorkRow) -> some View {
        if row.head {
            HStack(spacing: 6) {
                if let part = row.part, !part.isEmpty {
                    Text(part).fontWeight(.bold)
                }
                Text(row.work.section)
            }
            .font(.caption)
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Theme.background.opacity(0.6))
        }
    }

    private func workPanel(_ rows: [WorkRow]) -> some View {
        VStack(spacing: 0) {
            workRows(rows)
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func workRows(_ rows: [WorkRow]) -> some View {
        ForEach(rows) { row in
            groupHeader(row)
            dayRow(row.work)
            Divider()
        }
    }

    private func dayRow(_ w: FieldWork) -> some View {
        let target = Rules.doneTarget(w, behindTarget: behindTargets[w.estimateLineId])
        let done = target != nil && w.doneQty == target
        let closed = measured(w)
        return WorkDayRow(
            work: w, done: done, disabled: disabled || closed, busy: writing.contains(w.estimateLineId),
            note: closed ? "sulyginta" : nil, highlighted: flash == w.estimateLineId,
            onCheck: {
                if let target {
                    commit(w, done ? 0 : target)
                } else {
                    edit(w)
                }
            },
            onEdit: { edit(w) },
            onRest: { commit(w, Rules.rest(w)) })
            .id(w.estimateLineId)
    }

    private func collapsibleHead(_ title: String, count: Int, open: Bool, tint: Color,
                                 action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: open ? "chevron.down" : "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 16)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(count)")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(tint, in: Capsule())
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func behindPanel(_ rows: [WorkRow]) -> some View {
        VStack(spacing: 0) {
            collapsibleHead("Nebaigti darbai", count: rows.count, open: behindOpen, tint: Theme.warning) {
                behindOpen.toggle()
            }
            if behindOpen {
                ForEach(rows) { row in
                    Divider()
                    groupHeader(row)
                    behindRow(row.work)
                }
            }
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func behindRow(_ w: FieldWork) -> some View {
        let no = w.no.map { $0 + " " } ?? ""
        let detail = "planuota iki šiol \(Format.qty(w.plannedToDateQty)) · atlikta \(Format.qty(w.doneToDateQty))"
            + " · trūksta \(Format.qty(Rules.missing(w))) \(w.unit)"
        return Button {
            addBehind(w)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                (Text(no).foregroundColor(Theme.muted) + Text(w.description))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func finishedPanel(_ rows: [WorkRow]) -> some View {
        VStack(spacing: 0) {
            collapsibleHead("Baigti darbai", count: rows.count, open: finishedOpen, tint: Theme.done) {
                finishedOpen.toggle()
            }
            if finishedOpen {
                Divider()
                workRows(rows)
            }
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Veiksmai

    private func commit(_ w: FieldWork, _ quantity: Double) {
        guard !disabled, !measured(w), !writing.contains(w.estimateLineId) else { return }
        if !WorksListView.isFinished(w) { seenOpen.insert(w.estimateLineId) }
        onDone(w, quantity)
    }

    private func edit(_ w: FieldWork) {
        guard !disabled, !measured(w), !writing.contains(w.estimateLineId) else { return }
        editingWork = w
        text = w.doneQty > 0 ? Format.editable(w.doneQty) : ""
        editingOpen = true
    }

    private func commitText() {
        guard let w = editingWork else { return }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let parsed: Double? = trimmed.isEmpty ? 0 : Rules.parseNumber(trimmed)
        guard let n = parsed, n >= 0 else {
            inputError = "Neteisingas kiekis „\(trimmed)“ — įveskite skaičių, pvz. 12,5."
            return
        }
        inputError = nil
        let value = Rules.round4(n)
        if value != w.doneQty { commit(w, value) }
    }

    /// Patvirtinti balso pasiūlymai: eilutė įtraukiama į sąrašą (jei jos nebuvo) ir įrašomas kiekis.
    private func applyVoice(_ picks: [VoicePick], listIds: Set<String>) async -> VoiceApplyResult {
        guard let onVoice else { return VoiceApplyResult(failed: picks.map(\.id), message: nil) }
        let all = works + behind + others
        for p in picks where !listIds.contains(p.id) && !extra.contains(where: { $0.estimateLineId == p.id }) {
            if let w = all.first(where: { $0.estimateLineId == p.id }) { extra.append(w) }
        }
        return await onVoice(picks)
    }

    /// Perkelia „nebaigtą" darbą į šiandienos sąrašą; ✓ tikslas — trūkstamas kiekis.
    private func addBehind(_ w: FieldWork) {
        let id = w.estimateLineId
        extra.append(w)
        behindTargets[id] = Rules.missing(w)
        flash = id
        Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            onReveal(id)
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if flash == id { flash = nil }
        }
    }

    private func toggle(_ w: FieldWork, selected: Bool, locked: Bool) {
        let id = w.estimateLineId
        if selected {
            if locked { return } // atlikta — nenuimti
            extra.removeAll { $0.estimateLineId == id }
        } else {
            extra.append(w)
        }
    }
}

// MARK: - Darbo eilutė

/// Dienos eilutė (`dayRow`): pavadinimas, planas, „iš viso", ✓, kiekis ir „likutis".
private struct WorkDayRow: View {
    let work: FieldWork
    let done: Bool
    let disabled: Bool
    /// Kiekis dabar rašomas — mygtukai laikinai neveikia (be pritemdymo).
    let busy: Bool
    /// Kodėl eilutė nekeičiama (pvz. „sulyginta").
    let note: String?
    let highlighted: Bool
    let onCheck: () -> Void
    let onEdit: () -> Void
    let onRest: () -> Void

    private var rest: Double { Rules.rest(work) }

    private var fraction: Double {
        guard work.contractQty > 0 else { return 0 }
        return min(1, max(0, work.doneTotalQty / work.contractQty))
    }

    private var over: Bool { work.doneTotalQty > work.contractQty }

    private var title: Text {
        let no = work.no.map { $0 + " " } ?? ""
        return Text(no).foregroundColor(Theme.muted) + Text(work.description)
    }

    private var subtitle: Text {
        var s = work.plannedQty > 0 ? "planas \(Format.qty(work.plannedQty))" : "be plano"
        if work.lastQty > 0 {
            s += " · paskutinį kartą \(Format.qty(work.lastQty))"
            if let d = work.lastDate {
                s += " (\(String(d.dropFirst(5).prefix(5))))"
            }
        }
        s += " · iš viso "
        let total = "\(Format.qty(work.doneTotalQty)) / \(Format.qty(work.contractQty)) \(work.unit)"
        if over {
            return Text(s) + Text(total).foregroundColor(Theme.error).bold()
        }
        return Text(s) + Text(total)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    title
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.text)
                    subtitle
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                    if let note {
                        Text(note).font(.caption2).foregroundStyle(Theme.submitted)
                    }
                    if work.contractQty > 0 {
                        ProgressView(value: fraction)
                            .tint(over ? Theme.error : Theme.done)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: onCheck) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(done ? Color.white : Theme.muted)
                        .frame(width: 44, height: 44)
                        .background(done ? Theme.done : Color.white, in: Circle())
                        .overlay(Circle().stroke(done ? Theme.done : Theme.border, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Atlikta")
            }
            HStack(spacing: 8) {
                Button(action: onEdit) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Format.qty(work.doneQty))
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                        Text(work.unit)
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 12)
                    .frame(minWidth: 96, minHeight: 44)
                    .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)

                if work.contractQty > 0 {
                    let on = rest > 0 && work.doneQty == rest
                    Button(action: onRest) {
                        VStack(spacing: 1) {
                            Text("likutis").font(.caption2)
                            Text(Format.qty(rest))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .foregroundStyle(on ? Color.white : Theme.primary)
                        .background(on ? Theme.primary : Color.white, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Theme.primary : Theme.border))
                    }
                    .buttonStyle(.plain)
                    .disabled(rest <= 0)
                    .opacity(rest <= 0 ? 0.5 : 1)
                    .accessibilityLabel("Įrašyti visą sąmatos likutį")
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(highlighted ? Theme.highlight : Color.clear)
        .disabled(disabled || busy)
        .opacity(disabled ? 0.6 : 1)
    }
}

// MARK: - „Pasirinkti darbus"

/// Visos sąmatos eilutės pagal skyrius; pažymėtos lieka tik šiame telefone, kol neįvestas kiekis.
private struct WorkPickerSheet: View {
    let others: [FieldWork]
    let selected: Set<String>
    let onToggle: (FieldWork) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var groups: [WorkGroup] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        var out: [WorkGroup] = []
        for o in others {
            if !q.isEmpty && !o.description.lowercased().contains(q) && !(o.no ?? "").lowercased().contains(q) {
                continue
            }
            if let i = out.firstIndex(where: { $0.section == o.section }) {
                out[i].items.append(o)
            } else {
                out.append(WorkGroup(id: out.count, section: o.section, items: [o]))
            }
        }
        return out
    }

    var body: some View {
        let list = groups
        NavigationStack {
            List {
                if list.isEmpty {
                    Text("Nerasta.").foregroundStyle(Theme.muted)
                }
                ForEach(list) { group in
                    Section(group.section) {
                        ForEach(group.items) { o in
                            row(o)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Ieškoti pagal Nr. ar pavadinimą…")
            .navigationTitle("Pasirinkti darbus")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() } }
            }
        }
    }

    private func row(_ o: FieldWork) -> some View {
        let on = selected.contains(o.estimateLineId)
        let title = (o.no.map { $0 + " · " } ?? "") + o.description
        return Button {
            onToggle(o)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(on ? Theme.primary : Theme.border)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                    Text(o.unit)
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
