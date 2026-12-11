import KeliaiKit
import SwiftUI

private struct WeekEdit: Identifiable {
    let work: WeekWork
    let days: [WeekDayInfo]
    var id: String { work.id }
}

/// Darbų savaitės vaizdas (veb `WorksList` su `view = week`): savaitės planas, faktas dienomis.
struct WorksWeekView: View {
    @Environment(AppModel.self) private var app
    /// `site` | `mine` | `all`.
    let scope: String

    @State private var site: WeekSiteDay?
    @State private var multi: WeekSites?
    @State private var loadedKey = ""
    @State private var loadError: String?
    @State private var saveError: String?
    @State private var saving = false
    @State private var behindOpen = false
    @State private var editing: WeekEdit?
    /// „Pasirinkti darbus": šiai savaitei pridėti darbai (tik šiame telefone, kol neįvestas kiekis).
    @State private var extra: Set<String> = []
    @State private var picking = false

    private var today: String { LocalDate.today().description }

    private var dataKey: String {
        let siteId = scope == "site" ? (app.siteId ?? "") : ""
        return "\(scope)|\(siteId)|\(app.date.weekStart.description)"
    }

    private var loadKey: String { "\(dataKey)|\(app.date.description)|\(app.revision)" }

    private var fallbackDays: [WeekDayInfo] {
        let start = app.date.weekStart
        return (0..<7).map { WeekDayInfo(date: start.adding(days: $0).description, locked: false) }
    }

    private func days(_ list: [WeekDayInfo]?) -> [WeekDayInfo] {
        guard let list, list.count == 7 else { return fallbackDays }
        return list.map { WeekDayInfo(date: String($0.date.prefix(10)), locked: $0.locked) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let saveError { ErrorBanner(message: saveError) }
                if let loadError { ErrorBanner(message: loadError) { Task { await load() } } }
                if loadedKey != dataKey {
                    if loadError == nil { ProgressView().frame(maxWidth: .infinity).padding(24) }
                } else if scope == "site" {
                    if let site { siteContent(site) }
                } else if let multi {
                    multiContent(multi)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .refreshable { await Task { await load() }.value }
        .task(id: loadKey) { await load() }
        // Kitas objektas ar savaitė — pasirinkti darbai nebegalioja.
        .onChange(of: dataKey) { _, _ in
            extra = []
            picking = false
        }
        .sheet(isPresented: $picking) {
            if scope == "site", loadedKey == dataKey, let site {
                WeekPickerSheet(others: candidates(site), selected: extra) { id in
                    if extra.contains(id) { extra.remove(id) } else { extra.insert(id) }
                }
            }
        }
        .sheet(item: $editing) { edit in
            WorksWeekSheet(work: edit.work, days: edit.days, today: today, busy: saving) { next in
                await save(edit.work, edit.days, next)
            }
        }
    }

    // MARK: - Turinys

    @ViewBuilder
    private func siteContent(_ d: WeekSiteDay) -> some View {
        let all = d.all
        // Savaitės darbai ir „Pasirinkti darbus" pridėti (kaip vebe: `base + extra`).
        let week = all.filter { $0.inWeek || extra.contains($0.id) }
        let behind = all.filter { !$0.inWeek && $0.missing > 0 && !extra.contains($0.id) }
        let dayList = days(d.weekDays)
        let canPick = !(d.locked ?? false) && !candidates(d).isEmpty
        section(title: "Šios savaitės darbai", works: week, days: dayList, canPick: canPick)
        if week.isEmpty {
            emptyText("Šiai savaitei darbų nesuplanuota. Pridėkite iš sąmatos arba suplanuokite kompiuteryje.")
        }
        behindSection(behind, dayList)
    }

    @ViewBuilder
    private func multiContent(_ m: WeekSites) -> some View {
        let sites = m.sites.filter { !($0.weekWorks ?? []).isEmpty || !($0.behindWorks ?? []).isEmpty }
        if sites.isEmpty {
            emptyText(scope == "mine"
                ? "Šiai savaitei jūsų objektuose darbų nesuplanuota ir atsilikimų nėra."
                : "Šiai savaitei darbų nesuplanuota.")
        }
        ForEach(sites) { s in
            let dayList = days(s.weekDays)
            let week = s.weekWorks ?? []
            let weekIds = Set(week.map(\.id))
            HStack(spacing: 6) {
                Text(s.siteCode).font(.subheadline.bold()).foregroundStyle(Theme.primary)
                Text(s.siteName).font(.subheadline).foregroundStyle(Theme.text).lineLimit(1)
            }
            section(title: "Šios savaitės darbai", works: week, days: dayList)
            behindSection((s.behindWorks ?? []).filter { !weekIds.contains($0.id) && $0.missing > 0 }, dayList)
        }
    }

    /// Sąmatos darbai, kurių šią savaitę nėra (nei plano, nei fakto).
    private func candidates(_ d: WeekSiteDay) -> [WeekWork] {
        d.all.filter { !$0.inWeek }
    }

    @ViewBuilder
    private func section(title: String, works: [WeekWork], days: [WeekDayInfo], canPick: Bool = false) -> some View {
        if !works.isEmpty || canPick {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(.subheadline.bold()).foregroundStyle(Theme.text)
                Text("atlikta \(works.filter { $0.doneTotal > 0 }.count) iš \(works.count)")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                if canPick {
                    Button {
                        picking = true
                    } label: {
                        Label("Pasirinkti darbus", systemImage: "list.clipboard")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                }
            }
            ForEach(works) { w in
                row(w, days)
            }
        }
    }

    @ViewBuilder
    private func behindSection(_ works: [WeekWork], _ days: [WeekDayInfo]) -> some View {
        if !works.isEmpty {
            Button {
                behindOpen.toggle()
            } label: {
                HStack {
                    Text("Nebaigti darbai").font(.subheadline.bold())
                    Text("\(works.count)").font(.caption.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: behindOpen ? "chevron.up" : "chevron.down").font(.caption)
                }
                .foregroundStyle(Theme.warning)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if behindOpen {
                ForEach(works) { w in
                    row(w, days)
                }
            }
        }
    }

    private func emptyText(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(16)
    }

    private func subtitle(_ w: WeekWork) -> String {
        let plan = w.planTotal
        let head = plan > 0 ? "savaitės planas \(Format.qty(plan))" : "be plano"
        return "\(head) · iš viso \(Format.qty(w.total)) / \(Format.qty(w.contractQty)) \(w.unit)"
    }

    private func row(_ w: WeekWork, _ days: [WeekDayInfo]) -> some View {
        let plan = w.planTotal
        let done = w.doneTotal
        let on = plan > 0 && abs(done - plan) < 1e-9
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text((w.no.map { "\($0) " } ?? "") + w.description)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                        .lineLimit(3)
                    Text(subtitle(w)).font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                Button {
                    if plan <= 0 {
                        editing = WeekEdit(work: w, days: days)
                    } else {
                        setTotal(w, days, on ? 0 : plan)
                    }
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .bold))
                        .frame(width: 40, height: 40)
                        .foregroundStyle(on ? Color.white : Theme.done)
                        .background(on ? Theme.done : Color.white, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Theme.done : Theme.border))
                }
                .buttonStyle(.plain)
                .disabled(saving)
                .accessibilityLabel("Atlikta pagal savaitės planą")
            }
            Button {
                editing = WeekEdit(work: w, days: days)
            } label: {
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { i in
                        let value = w.done(i)
                        let closed = i < days.count && WeekRules.closed(days[i], work: w, today: today) != nil
                        VStack(spacing: 1) {
                            Text(LocalDate.dayNames[i]).font(.caption2).foregroundStyle(Theme.muted)
                            Text(value > 0 ? Format.number(value, maxFraction: 1) : "·")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(value > 0 ? Theme.done : Theme.muted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(w.plan(i) > 0 ? Theme.highlight : Theme.background,
                                    in: RoundedRectangle(cornerRadius: 8))
                        .opacity(closed ? 0.55 : 1)
                    }
                    VStack(spacing: 1) {
                        Text("savaitė").font(.caption2).foregroundStyle(Theme.muted)
                        Text(done > 0 ? Format.qty(done) : "—")
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .frame(minWidth: 52, minHeight: 36)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Savaitės dienos")
        }
        .padding(12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Įrašymas

    /// Savaitės suma → dienos (`setWeekTotal`).
    private func setTotal(_ w: WeekWork, _ days: [WeekDayInfo], _ total: Double) {
        let cells = days.indices.map { i in
            (current: w.done(i), plan: w.plan(i), open: WeekRules.closed(days[i], work: w, today: today) == nil)
        }
        guard let next = WeekRules.spreadWeek(total: total, days: cells) else {
            saveError = cells.contains { $0.open }
                ? "„\(String(w.description.prefix(40)))\": uždarose dienose jau įrašyta daugiau nei \(Format.qty(total))."
                : "Šios savaitės dienų keisti negalima (užrakinta arba dar neprasidėjo)."
            return
        }
        Task { await save(w, days, next) }
    }

    @discardableResult
    private func save(_ w: WeekWork, _ days: [WeekDayInfo], _ next: [Double]) async -> String? {
        let changes = WeekRules.changes(work: w, days: days, next: next)
        if changes.isEmpty { return nil }
        guard !saving else { return APIError.generic }
        saving = true
        saveError = nil
        var failure: String?
        do {
            try await app.api.run("PUT", "/api/field/progress/week",
                                  body: ProgressWeekInput(estimateLineId: w.estimateLineId, days: changes))
        } catch {
            app.handle(error)
            failure = moduleMessage(error)
            saveError = failure
            // 409: kažkas jau pakeitė — forma su senais kiekiais uždaroma, duomenys perkraunami (kaip vebe).
            if (error as? APIError)?.status == 409 { editing = nil }
        }
        saving = false
        // Kiti ekranai (diena, pradžia) perkraunami; šis — per `revision`.
        app.changed()
        return failure
    }

    private func load() async {
        let key = dataKey
        let date = app.date.description
        do {
            if scope == "site" {
                guard let siteId = app.siteId else { return }
                let d: WeekSiteDay = try await app.api.get("/api/field/day", query: ["siteId": siteId, "date": date])
                guard key == dataKey else { return }
                site = d
            } else {
                let m: WeekSites = try await app.api.get("/api/field/works", query: ["date": date, "scope": scope])
                guard key == dataKey else { return }
                multi = m
            }
            loadedKey = key
            loadError = nil
        } catch {
            guard key == dataKey else { return }
            app.handle(error)
            loadError = moduleMessage(error)
        }
    }
}

private struct WeekPickGroup: Identifiable {
    let id: Int
    let section: String
    var items: [WeekWork]
}

/// „Pasirinkti darbus" savaitei: sąmatos eilutės pagal skyrius.
private struct WeekPickerSheet: View {
    let others: [WeekWork]
    let selected: Set<String>
    let onToggle: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var groups: [WeekPickGroup] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        var out: [WeekPickGroup] = []
        for o in others {
            if !q.isEmpty && !o.description.lowercased().contains(q) && !(o.no ?? "").lowercased().contains(q) {
                continue
            }
            let name = o.section ?? ""
            if let i = out.firstIndex(where: { $0.section == name }) {
                out[i].items.append(o)
            } else {
                out.append(WeekPickGroup(id: out.count, section: name, items: [o]))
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

    private func row(_ o: WeekWork) -> some View {
        let on = selected.contains(o.id)
        let title = (o.no.map { $0 + " · " } ?? "") + o.description
        return Button {
            onToggle(o.id)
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

/// „Savaitės kiekiai": vieno darbo kiekiai dienomis; įrašomos tik pasikeitusios dienos.
private struct WorksWeekSheet: View {
    let work: WeekWork
    let days: [WeekDayInfo]
    let today: String
    let busy: Bool
    /// Grąžina klaidos tekstą arba `nil`, kai pavyko.
    let onSave: ([Double]) async -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var texts: [String] = Array(repeating: "", count: 7)
    @State private var totalText = ""
    @State private var saving = false
    @State private var error: String?
    @State private var ready = false

    private func closed(_ i: Int) -> String? {
        i < days.count ? WeekRules.closed(days[i], work: work, today: today) : "uždaryta"
    }

    private var values: [Double]? {
        var out: [Double] = []
        for i in 0..<7 {
            let t = texts[i].trimmingCharacters(in: .whitespaces)
            if t.isEmpty {
                out.append(0)
            } else if let v = Rules.parseNumber(t), v >= 0 {
                out.append(Rules.round4(v))
            } else {
                return nil
            }
        }
        return out
    }

    private var changed: Bool {
        guard let values else { return false }
        return !WeekRules.changes(work: work, days: days, next: values).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text((work.no.map { "\($0) " } ?? "") + work.description).font(.subheadline)
                    Text("sąmata \(Format.qty(work.contractQty)) \(work.unit) · iki šios savaitės "
                        + "\(Format.qty(work.doneExceptWeekQty)) · likutis \(Format.qty(work.rest))")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                    if let error { ErrorBanner(message: error) }
                }
                Section {
                    HStack {
                        Text("Savaitės suma, \(work.unit)")
                        Spacer(minLength: 8)
                        TextField("0", text: $totalText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 110)
                            .onSubmit { applyTotal() }
                        Button("Paskirstyti") { applyTotal() }
                            .buttonStyle(.borderless)
                    }
                    HStack(spacing: 8) {
                        if work.planTotal > 0 {
                            Button("= planas \(Format.qty(work.planTotal))") { spread(work.planTotal) }
                        }
                        if work.rest > 0 {
                            Button("Likutis \(Format.qty(work.rest))") { spread(work.rest) }
                        }
                        Button("Išvalyti") { spread(0) }
                    }
                    .buttonStyle(PillButtonStyle())
                    .font(.caption)
                }
                Section {
                    ForEach(0..<7, id: \.self) { i in
                        dayRow(i)
                    }
                }
            }
            .disabled(saving || busy)
            .navigationTitle("Savaitės kiekiai")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(changed ? "Atšaukti" : "Uždaryti") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saugoma…" : "Išsaugoti") { Task { await submit() } }
                        .disabled(saving || busy || !changed)
                }
            }
            .onAppear(perform: prepare)
        }
        .interactiveDismissDisabled(saving)
    }

    private func dayRow(_ i: Int) -> some View {
        let reason = closed(i)
        let date = i < days.count ? IsoStamp.md(days[i].date) : ""
        return HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(LocalDate.dayNames[i]) \(date)").font(.subheadline)
                if work.plan(i) > 0 {
                    Text("planas \(Format.qty(Rules.round4(work.plan(i))))").font(.caption2).foregroundStyle(Theme.muted)
                }
                if let reason {
                    Text(reason).font(.caption2).foregroundStyle(Theme.submitted)
                }
            }
            Spacer(minLength: 8)
            TextField("0", text: $texts[i])
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
                .disabled(reason != nil)
                .foregroundStyle(reason != nil ? Theme.muted : Theme.text)
        }
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        texts = (0..<7).map { work.done($0) > 0 ? Format.editable(work.done($0)) : "" }
        totalText = work.doneTotal > 0 ? Format.editable(work.doneTotal) : ""
    }

    private func applyTotal() {
        let t = totalText.trimmingCharacters(in: .whitespaces)
        let parsed: Double? = t.isEmpty ? 0 : Rules.parseNumber(t)
        guard let total = parsed, total >= 0 else {
            error = "Neteisingas kiekis „\(t)“ — įveskite skaičių, pvz. 12,5."
            return
        }
        spread(total)
    }

    private func spread(_ total: Double) {
        let current = values ?? (0..<7).map { work.done($0) }
        let cells = (0..<7).map { i in (current: current[i], plan: work.plan(i), open: closed(i) == nil) }
        guard let next = WeekRules.spreadWeek(total: total, days: cells) else {
            error = cells.contains { $0.open }
                ? "„\(String(work.description.prefix(40)))\": uždarose dienose jau įrašyta daugiau nei \(Format.qty(total))."
                : "Šios savaitės dienų keisti negalima (užrakinta arba dar neprasidėjo)."
            return
        }
        error = nil
        texts = next.map { $0 > 0 ? Format.editable($0) : "" }
        totalText = total > 0 ? Format.editable(total) : ""
    }

    private func submit() async {
        guard let values else {
            error = "Neteisingas kiekis — įveskite skaičių, pvz. 12,5."
            return
        }
        saving = true
        error = await onSave(values)
        saving = false
        if error == nil { dismiss() }
    }
}
