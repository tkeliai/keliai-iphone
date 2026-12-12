import KeliaiKit
import SwiftUI

private enum IvazForm: Identifiable {
    /// Vietinis važtaraštis: naujas (`nil`) arba esamas.
    case local(String?)
    case map(IvazGroup, IvazGroup.Product, SiteBrief?)

    var id: String {
        switch self {
        case let .local(id): "local-\(id ?? "new")"
        case let .map(g, p, _): "map-\(g.key)-\(p.productKey)-\(p.unit)"
        }
    }
}

/// „Važtaraščiai" (veb `/m/vaztarasciai`): i.VAZ ir vietiniai važtaraščiai — priskyrimas objektui.
struct IvazScreen: View {
    @Environment(AppModel.self) private var app

    @State private var status: IvazStatus?
    @State private var groups: [IvazGroup] = []
    @State private var more = false
    @State private var sites: [IvazSiteOption] = []
    @State private var loading = false
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?
    @State private var tab = Prefs.string("ivaz.m.tab") ?? "NEW"
    @State private var scope = Prefs.string("ivaz.m.scope") ?? "mine"
    @State private var source = ""
    @State private var from = LocalDate.today().adding(days: -14).description
    @State private var to = LocalDate.today().description
    @State private var search = ""
    @State private var shown = 30
    @State private var uid = ""
    @State private var statusOpen = false
    @State private var form: IvazForm?
    /// Mano vietiniai, priskirti per 14 d. (greitas kelias pridėti nuotrauką, pataisyti kiekį).
    @State private var recent: [IvazRecentLocal] = []
    @State private var recentOpen = false

    private var loadKey: String {
        let period = tab == "NEW" ? "" : from + to
        return "\(tab)|\(source)|\(period)|\(app.revision)"
    }
    private var mineIds: Set<String> { Set(sites.filter(\.mine).map(\.id)) }
    private var hasMine: Bool { !mineIds.isEmpty }
    private var mineOnly: Bool { hasMine && tab != "IGNORED" && scope == "mine" }

    /// Savo grupė: mano įvestas vietinis, arba (siūlomas / priskirtas) objektas — mano.
    private func own(_ g: IvazGroup) -> Bool {
        if g.docs.contains(where: { $0.isLocal && ($0.canEdit ?? false) }) { return true }
        if tab == "NEW" { return IvazRules.suggestedSite(g).map { mineIds.contains($0.id) } ?? false }
        return g.site.map { mineIds.contains($0.id) } ?? false
    }

    private var visible: [IvazGroup] {
        groups.filter { (!mineOnly || own($0)) && IvazRules.matches($0, search: search) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Picker("", selection: $tab) {
                    ForEach(IvazRules.tabs.indices, id: \.self) { i in
                        Text(tabTitle(i)).tag(IvazRules.tabs[i].id)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if hasMine && tab != "IGNORED" {
                    Segmented(options: [("mine", "Mano objektai"), ("all", "Visi objektai")], selection: $scope)
                }
                Segmented(options: [("", "Visi"), ("IVAZ", "i.VAZ"), ("LOCAL", "Vietiniai")], selection: $source)
                if tab != "NEW" {
                    HStack(spacing: 8) {
                        ModuleDateField(title: "Nuo", value: $from)
                        ModuleDateField(title: "iki", value: $to)
                    }
                    .font(.footnote)
                }
                TextField("Tiekėjas, objektas, prekė, Nr., automobilis", text: $search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .moduleField()
                if let status { statusBox(status) }
                Button {
                    form = .local(nil)
                } label: {
                    Label("Vietinis važtaraštis", systemImage: "plus")
                }
                .buttonStyle(PillButtonStyle())
                .disabled(busy)
                if let notice { NoticeText(text: notice) }
                if let error { ErrorBanner(message: error) { Task { await load() } } }
                if more {
                    NoticeText(text: tab == "NEW"
                        ? "Rodomi naujausi 3000 važtaraščių — senesni atsiras sutvarkius šiuos."
                        : "Rodoma ne daugiau kaip 3000 važtaraščių — siaurinkite laikotarpį.")
                }
                if tab == "NEW" && !recent.isEmpty { recentBox }
                list
            }
            .padding(12)
        }
        .sheet(item: $form) { item in
            switch item {
            case let .local(id):
                IvazLocalSheet(initialId: id, openSites: sites) { text in changed(text) }
            case let .map(group, product, site):
                IvazMapSheet(group: group, product: product, site: site) { text in changed(text) }
            }
        }
        .background(Theme.background)
        .navigationTitle("Važtaraščiai")
        .task(id: loadKey) { await load() }
        .task { await loadSites() }
        .onChange(of: tab) { _, value in
            Prefs.set("ivaz.m.tab", value)
            shown = 30
            // Kito skirtuko grupių nerodome, kol kraunasi naujos.
            groups = []
            more = false
            loading = true
        }
        .onChange(of: source) { _, _ in
            shown = 30
            groups = []
            more = false
            loading = true
        }
        .onChange(of: scope) { _, value in Prefs.set("ivaz.m.scope", value) }
    }

    @ViewBuilder
    private var list: some View {
        let rows = visible
        if loading && groups.isEmpty {
            ProgressView().frame(maxWidth: .infinity).padding(24)
        } else if rows.isEmpty && error == nil {
            ModuleEmpty(title: emptyText)
        } else {
            Text("\(rows.count) gr. · \(rows.reduce(0) { $0 + $1.count }) važt.")
                .font(.caption)
                .foregroundStyle(Theme.muted)
            ForEach(Array(rows.prefix(shown))) { g in
                IvazGroupCard(group: g, tab: tab, sites: IvazRules.withSuggested(sites, g), busy: busy,
                              onAssign: { ids, site, remember in await assign(ids, site, remember) },
                              onIgnore: { ids, remember in await ignore(ids, remember) },
                              onReset: { ids in await reset(ids) },
                              onEdit: { id in form = .local(id) },
                              onMap: { product, site in form = .map(g, product, site) })
                    // Kaip vebe: kortelės būsena (varnelės, objektas) — atskira kiekvienam skirtukui.
                    .id("\(tab)|\(g.key)")
            }
            if rows.count > shown {
                Button("Rodyti daugiau (liko \(rows.count - shown))") { shown += 30 }
                    .buttonStyle(PillButtonStyle())
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func tabTitle(_ index: Int) -> String {
        let t = IvazRules.tabs[index]
        guard let status else { return t.title }
        return "\(t.title) (\(status.counts.of(t.id)))"
    }

    private var emptyText: String {
        if !search.trimmingCharacters(in: .whitespaces).isEmpty { return "Pagal paiešką nerasta." }
        if mineOnly && !groups.isEmpty { return "Jūsų objektams važtaraščių nėra. Kiti — „Visi“." }
        switch tab {
        case "NEW": return "Naujų važtaraščių nėra."
        case "ASSIGNED": return "Šiuo laikotarpiu priskirtų važtaraščių nėra."
        default: return "Šiuo laikotarpiu „Ne objektui“ pažymėtų nėra."
        }
    }

    /// Forma kažką įrašė: pranešimas ir sąrašo perkrovimas.
    private func changed(_ text: String) {
        if !text.isEmpty {
            notice = text
            error = nil
        }
        app.changed()
    }

    private var recentBox: some View {
        DisclosureGroup("Jūsų vietiniai, priskirti per 14 d. (\(recent.count))", isExpanded: $recentOpen) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(recent) { r in
                    Button {
                        form = .local(r.id)
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(r.title).font(.caption).foregroundStyle(Theme.text)
                                Text(r.detail).font(.caption2).foregroundStyle(Theme.muted)
                            }
                            Spacer(minLength: 8)
                            if r.photos > 0 {
                                Label("\(r.photos)", systemImage: "camera").font(.caption2).foregroundStyle(Theme.muted)
                            } else {
                                Text("be nuotr.").font(.caption2).foregroundStyle(Theme.warning)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 6)
        }
        .font(.footnote.weight(.semibold))
        .tint(Theme.text)
        .moduleCard()
    }

    // MARK: - i.VAZ būsena

    private func summary(_ s: IvazStatus) -> String {
        if s.running { return "Skaitoma iš i.VAZ…" }
        if let to = s.syncedTo { return "i.VAZ nuskaityta iki \(IsoStamp.dateTime(to))" }
        return "i.VAZ dar nenuskaityta"
    }

    @ViewBuilder
    private func statusBox(_ s: IvazStatus) -> some View {
        if !s.configured {
            NoticeText(text: "i.VAZ prieiga nesukonfigūruota — važtaraščiai iš VMI neskaitomi (kreipkitės į "
                + "administratorių). Vietinius važtaraščius įvesti galima.")
        }
        if let warning = IvazRules.certWarning(s.certExpires) {
            NoticeText(text: warning)
        }
        if let failure = s.lastRun?.error, !failure.isEmpty {
            ErrorBanner(message: "Paskutinis skaitymas nepavyko: \(failure)")
        }
        if s.configured {
            DisclosureGroup(summary(s), isExpanded: $statusOpen) {
                VStack(alignment: .leading, spacing: 8) {
                    if let run = s.lastRun {
                        Text(runText(run, running: s.running))
                        if let skipped = run.skipped, skipped > 0 {
                            Text(skippedText(run, skipped))
                        }
                    }
                    Text((s.syncMinutes ?? 0) > 0
                        ? "Skaitoma savaime kas \(s.syncMinutes ?? 0) min."
                        : "Savaime neskaitoma — tik „Sinchronizuoti dabar“.")
                    if s.canSync ?? false {
                        Button(s.running || busy ? "Skaitoma…" : "Sinchronizuoti dabar") { Task { await sync() } }
                            .buttonStyle(PillButtonStyle(filled: true))
                            .disabled(s.running || busy)
                        Text("Važtaraščio dar nėra? Raskite pagal i.VAZ numerį nuo popieriaus:")
                        HStack(spacing: 6) {
                            TextField("R02FRJ-20261116", text: $uid)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .moduleField()
                            Button("Rasti pagal numerį") { Task { await fetch() } }
                                .buttonStyle(PillButtonStyle())
                                .disabled(busy || uid.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .padding(.top, 6)
            }
            .font(.footnote.weight(.semibold))
            .tint(Theme.text)
            .moduleCard()
        }
    }

    private func runText(_ run: IvazStatus.Run, running: Bool) -> String {
        let who: String = run.by.map { "paleido \($0)" } ?? "automatiškai"
        var text = "Paskutinis skaitymas \(IsoStamp.dateTime(run.startedAt)), \(who): "
        text += "iš i.VAZ \(run.fetched ?? 0), naujų \(run.created ?? 0)."
        if run.finishedAt == nil { text += running ? " — vyksta…" : " — nebaigtas." }
        return text
    }

    private func skippedText(_ run: IvazStatus.Run, _ skipped: Int) -> String {
        var text = "Praleista važtaraščių be būtinų duomenų: \(skipped)"
        if let uids = run.skippedUids, !uids.isEmpty { text += " (\(uids))" }
        return text + "."
    }

    // MARK: - Veiksmai

    private func chunks(_ ids: [String]) -> [[String]] {
        stride(from: 0, to: ids.count, by: IvazRules.chunk).map { Array(ids[$0..<min($0 + IvazRules.chunk, ids.count)]) }
    }

    /// Grąžina, ar veiksmas pavyko (užimta — ne).
    @discardableResult
    private func perform(_ work: () async throws -> String) async -> Bool {
        guard !busy else { return false }
        busy = true
        error = nil
        notice = nil
        var done = false
        do {
            notice = try await work()
            done = true
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        await load()
        busy = false
        return done
    }

    private func assign(_ ids: [String], _ site: IvazSiteOption, _ remember: Bool) async -> Bool {
        await perform {
            var count = 0
            var without = 0
            for part in chunks(ids) {
                let r: IvazActionResult = try await app.api.send(
                    "POST", "/api/ivaz/assign", body: IvazAssignInput(ids: part, siteId: site.id, remember: remember))
                count += r.count
                without += r.withoutMaterials ?? 0
            }
            return "Priskirta objektui \(site.code): \(count) važt."
                + (without > 0 ? " (\(without) važt. — be medžiagų pristatymo: prekės dar nesusietos)." : "")
        }
    }

    private func ignore(_ ids: [String], _ remember: Bool) async -> Bool {
        await perform {
            var count = 0
            for part in chunks(ids) {
                let r: IvazActionResult = try await app.api.send(
                    "POST", "/api/ivaz/ignore", body: IvazIgnoreInput(ids: part, remember: remember))
                count += r.count
            }
            return "Pažymėta „Ne objektui“: \(count) važt."
        }
    }

    private func reset(_ ids: [String]) async -> Bool {
        await perform {
            var count = 0
            for part in chunks(ids) {
                let r: IvazActionResult = try await app.api.send("POST", "/api/ivaz/reset", body: IvazResetInput(ids: part))
                count += r.count
            }
            return "Grąžinta į „Nauji“: \(count) važt."
        }
    }

    private func sync() async {
        await perform {
            let r: IvazSyncResult = try await app.api.send("POST", "/api/ivaz/sync", body: EmptyBody())
            return r.started
                ? "Nuskaityta iš i.VAZ: \(r.fetched ?? 0), naujų — \(r.created ?? 0)."
                : "Skaitymas jau vyksta — po kelių minučių atnaujinkite sąrašą."
        }
    }

    private func fetch() async {
        guard let code = IvazRules.normalizeUid(uid) else {
            error = "i.VAZ numeris — pvz. R02FRJ-20261116"
            return
        }
        await perform {
            let r: IvazActionResult = try await app.api.send("POST", "/api/ivaz/fetch", body: IvazFetchInput(uid: code))
            uid = ""
            return r.count > 0
                ? "Važtaraštis \(code) rastas ir įtrauktas į „Nauji“."
                : "Važtaraštis \(code) jau yra sąraše."
        }
    }

    private func load() async {
        let key = loadKey
        loading = true
        var query = ["status": tab]
        if !source.isEmpty { query["source"] = source }
        if tab != "NEW" {
            query["from"] = from
            query["to"] = to
        }
        do {
            let s: IvazStatus = try await app.api.get("/api/ivaz/status")
            let g: IvazGroups = try await app.api.get("/api/ivaz/groups", query: query)
            if key == loadKey {
                status = s
                groups = g.groups
                more = g.more ?? false
                if !busy { error = nil }
            }
        } catch {
            app.handle(error)
            if key == loadKey {
                groups = []
                self.error = moduleMessage(error)
            }
        }
        if key == loadKey { loading = false }
        if tab == "NEW" { await loadRecent() }
    }

    private func loadRecent() async {
        let today = LocalDate.today()
        let query = ["status": "ASSIGNED", "from": today.adding(days: -14).description, "to": today.description,
                     "source": "LOCAL"]
        guard let g = try? await app.api.get("/api/ivaz/groups", query: query, as: IvazGroups.self) else { return }
        recent = IvazRecentLocal.list(g.groups)
    }

    private func loadSites() async {
        if let list = try? await app.api.get("/api/sites", query: ["open": "1"], as: IvazSiteList.self) {
            sites = IvazRules.options(list.sites)
        }
    }
}

/// Mano neseniai priskirtas vietinis važtaraštis (`RecentLocal`).
private struct IvazRecentLocal: Identifiable {
    let id: String
    let day: String
    let time: String
    let title: String
    let detail: String
    let photos: Int

    static func list(_ groups: [IvazGroup]) -> [IvazRecentLocal] {
        var rows: [IvazRecentLocal] = []
        for g in groups {
            for d in g.docs where d.canEdit ?? false {
                let day = String(g.day.prefix(10))
                let short = LocalDate(day)?.headerTitle ?? day
                rows.append(IvazRecentLocal(
                    id: d.id, day: day, time: d.time, title: "\(short) Nr. \(d.docNo) · \(g.consignorName)",
                    detail: "\(g.site?.code ?? "") · \(d.summary ?? "")", photos: d.photos ?? 0))
            }
        }
        rows.sort { a, b in
            if a.day != b.day { return a.day > b.day }
            return a.time > b.time
        }
        return Array(rows.prefix(10))
    }
}

/// Važtaraščių grupė (diena + iškrovimo vieta + tiekėjas) su veiksmais.
private struct IvazGroupCard: View {
    let group: IvazGroup
    let tab: String
    let sites: [IvazSiteOption]
    let busy: Bool
    /// Veiksmai grąžina, ar pavyko: po sėkmės vėl pažymėta visa grupė (kaip web `pick.after`).
    let onAssign: ([String], IvazSiteOption, Bool) async -> Bool
    let onIgnore: ([String], Bool) async -> Bool
    let onReset: ([String]) async -> Bool
    let onEdit: (String) -> Void
    let onMap: (IvazGroup.Product, SiteBrief?) -> Void

    @State private var docsOpen = false
    @State private var unchecked: Set<String> = []
    /// Rankinis pasirinkimas; `nil` — rodomas siūlymas, "" — „— objektas —".
    @State private var manual: String?
    @State private var remember = false

    private var allLocal: Bool { !group.docs.isEmpty && group.docs.allSatisfy(\.isLocal) }
    private var locked: Bool { group.locked ?? false }
    private var picked: [IvazGroup.Doc] { group.docs.filter { !unchecked.contains($0.id) } }
    /// „Ne objektui" ir grąžinti kito žmogaus vietinio važtaraščio negalima.
    private var editable: [IvazGroup.Doc] { picked.filter { !$0.isLocal || ($0.canEdit ?? false) } }
    private var foreign: [IvazGroup.Doc] { picked.filter { $0.isLocal && !($0.canEdit ?? false) } }
    private var suggested: SiteBrief? { IvazRules.suggestedSite(group) }
    private var chosen: IvazSiteOption? {
        let id = manual ?? suggested?.id ?? ""
        return sites.first { $0.id == id }
    }

    /// Objektas prekės susiejimui: „Nauji" — pasirinktas, „Priskirti" — grupės; kitur nežinomas.
    private var mapSite: SiteBrief? {
        if tab == "NEW" { return chosen.map { SiteBrief(id: $0.id, code: $0.code, name: $0.name) } }
        return tab == "ASSIGNED" ? group.site : nil
    }

    private var why: String {
        if let s = group.suggestion { return s.reason == "CODE" ? "kodas adrese" : "įsiminta vieta" }
        if let ai = group.ai { return "DI: \(IvazRules.confidenceLabel(ai.confidence))" }
        return ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(String(group.day.prefix(10))).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                if allLocal { ModuleBadge(text: "Vietinis", color: Theme.primary) }
                Spacer(minLength: 0)
                Text("\(group.count) reis.").font(.caption).foregroundStyle(Theme.muted)
            }
            Text(group.consignorName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            Text(group.unloadAddress).font(.footnote).foregroundStyle(Theme.text)
            if let load = group.loadAddress, !load.isEmpty {
                Text("iš: \(load)").font(.caption).foregroundStyle(Theme.muted)
            }
            if tab == "ASSIGNED", let site = group.site {
                Text("Objektas: \(site.label)").font(.footnote.weight(.semibold)).foregroundStyle(Theme.primary)
            }
            ForEach(group.products) { p in
                productRow(p)
            }
            docs
            if let via = group.decidedVia, !via.isEmpty {
                Text(via).font(.caption).foregroundStyle(Theme.muted)
            }
            actions
        }
        .moduleCard()
    }

    private func aiText(_ ai: IvazGroup.AI) -> String {
        let verdict: String = ai.ignore ? "ne objektui" : (ai.site?.label ?? "nežino")
        var text = "DI (\(IvazRules.confidenceLabel(ai.confidence))): \(verdict)"
        if let reason = ai.reason, !reason.isEmpty { text += " — \(reason)" }
        return text
    }

    private var ignoreLabel: String {
        let count: String = foreign.isEmpty ? "\(picked.count)" : "\(editable.count) iš \(picked.count)"
        return "Ne objektui (\(count))"
    }

    /// Mygtuko tekstas prie prekės: „Susieti", „ne medžiaga" arba „→ medžiaga" (`Products`).
    private func productState(_ p: IvazGroup.Product) -> String {
        guard let map = p.map else { return "Susieti" }
        if map.skip { return "ne medžiaga" }
        var text = "→ \(map.materialName ?? "")"
        let factor = map.factor ?? 1
        if factor != 1 || (map.materialUnit ?? p.unit) != p.unit {
            text += " · \(Format.number(p.quantity * factor, maxFraction: 3)) \(map.materialUnit ?? "")"
        }
        return text
    }

    private func productRow(_ p: IvazGroup.Product) -> some View {
        let canMap = !(p.local ?? false) && !(group.consignorCode ?? "").isEmpty
        return VStack(alignment: .leading, spacing: 1) {
            Text("\(Format.qty(p.quantity)) \(p.unit) \(p.description)").font(.caption).foregroundStyle(Theme.text)
            if canMap {
                Button(productState(p)) { onMap(p, mapSite) }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(p.map == nil ? Theme.warning : Theme.primary)
                    .buttonStyle(.borderless)
                    .disabled(busy)
            }
        }
    }

    private func localLink(_ d: IvazGroup.Doc) -> String {
        let photos = d.photos ?? 0
        return "Vietinis Nr. \(d.docNo)" + (photos > 0 ? " · nuotr. \(photos)" : "") + " — "
            + ((d.canEdit ?? false) ? "taisyti" : "peržiūrėti")
    }

    private func docTitle(_ d: IvazGroup.Doc) -> String {
        var text = "\(IvazRules.localTime(d.time)) · Nr. \(d.docNo)"
        if d.isLocal { text += " · Vietinis" }
        if let n = d.photos, n > 0 { text += " · nuotr. \(n)" }
        return text
    }

    @ViewBuilder
    private var docs: some View {
        Button {
            docsOpen.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: docsOpen ? "chevron.down" : "chevron.right").font(.caption2)
                Text("Važtaraščiai (\(group.docs.count))"
                    + (unchecked.isEmpty ? "" : " · pažymėta \(picked.count)"))
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(Theme.primary)
        }
        .buttonStyle(.borderless)
        if !docsOpen {
            // Suskleista — greitas kelias prie vietinio (pridėti nuotrauką, pataisyti kiekį).
            ForEach(group.docs.filter(\.isLocal)) { d in
                Button(localLink(d)) { onEdit(d.id) }
                    .font(.caption)
                    .buttonStyle(.borderless)
            }
        }
        if docsOpen {
            Button {
                unchecked = unchecked.isEmpty ? Set(group.docs.map(\.id)) : []
            } label: {
                Label("Visi grupės važtaraščiai (\(group.docs.count))",
                      systemImage: unchecked.isEmpty ? "checkmark.square.fill" : "square")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            ForEach(group.docs) { d in
                Button {
                    if unchecked.contains(d.id) { unchecked.remove(d.id) } else { unchecked.insert(d.id) }
                } label: {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: unchecked.contains(d.id) ? "square" : "checkmark.square.fill")
                            .foregroundStyle(Theme.primary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(docTitle(d)).font(.caption).foregroundStyle(Theme.text)
                            if let summary = d.summary, !summary.isEmpty {
                                Text(summary).font(.caption2).foregroundStyle(Theme.muted)
                            }
                            Text([d.uid, d.vehicle, d.carrierName, d.driver].compactMap { $0 }.filter { !$0.isEmpty }
                                .joined(separator: " · "))
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                            if let twin = d.twin, !twin.isEmpty {
                                Text(twin).font(.caption2).foregroundStyle(Theme.warning)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if d.isLocal {
                    Button((d.canEdit ?? false) ? "Taisyti, nuotraukos" : "Peržiūrėti") { onEdit(d.id) }
                        .font(.caption)
                        .buttonStyle(.borderless)
                        .padding(.leading, 26)
                }
            }
            Text(unchecked.isEmpty
                ? "Veiksmas taikomas visiems; nuimkite varneles, jei reikia tik dalies."
                : "Pažymėta \(picked.count) iš \(group.docs.count) — veiksmas taikomas tik joms.")
                .font(.caption2)
                .foregroundStyle(Theme.muted)
        }
    }

    @ViewBuilder
    private var actions: some View {
        let ids = picked.map(\.id)
        let editableIds = editable.map(\.id)
        if locked {
            NoticeText(text: tab == "NEW"
                ? "Mėnuo užrakintas — priskirti objektui negalima."
                : "Mėnuo užrakintas — grąžinti į „Nauji“ negalima.")
        }
        if tab == "NEW" {
            let mapping = IvazRules.mapping(group)
            if locked {
                EmptyView()
            } else if mapping.unmapped > 0 {
                Text("Nesusietos prekės (\(mapping.unmapped)) į medžiagų pristatymą neįeis, kol jų nesusiesite "
                    + "(„Susieti“ — galima ir vėliau).")
                    .font(.caption2)
                    .foregroundStyle(Theme.warning)
            } else if mapping.noMaterials {
                Text("Važtaraščiuose nėra medžiagų — bus priskirti objektui be medžiagų pristatymo.")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
            if group.suggestIgnore ?? false {
                Text("Ši vieta anksčiau pažymėta „Ne objektui“.").font(.caption2).foregroundStyle(Theme.muted)
            }
            if let ai = group.ai {
                Text(aiText(ai))
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
            if !locked {
                Picker("Objektas", selection: Binding(get: { chosen?.id ?? "" }, set: { manual = $0 })) {
                    Text("— objektas —").tag("")
                    ForEach(sites) { s in
                        Text(s.label).tag(s.id)
                    }
                }
                .pickerStyle(.menu)
                if manual == nil, let s = suggested {
                    Text("Siūloma: \(s.label)" + (why.isEmpty ? "" : " (\(why))"))
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
            }
            if !allLocal {
                Toggle("Įsiminti vietą (kitą kartą siūlyti tą patį)", isOn: $remember).font(.caption)
            }
            if !foreign.isEmpty {
                Text("Kito žmogaus vietinis Nr. \(foreign.map(\.docNo).joined(separator: ", ")) praleidžiamas — "
                    + "„Ne objektui“ žymėti jį gali tik įvedęs ar vadovas.")
                    .font(.caption2)
                    .foregroundStyle(Theme.warning)
            }
            HStack(spacing: 8) {
                // Užrakintą mėnesį priskirti negalima, „Ne objektui" — galima (kaip vebe).
                if !locked, let site = chosen {
                    Button("Priskirti \(site.code) (\(ids.count))") {
                        let keep = !allLocal && remember
                        Task {
                            if await onAssign(ids, site, keep) { unchecked = [] }
                        }
                    }
                    .buttonStyle(PillButtonStyle(filled: true))
                    .disabled(busy || ids.isEmpty)
                }
                if !editableIds.isEmpty {
                    Button(ignoreLabel) {
                        let keep = !allLocal && remember
                        Task {
                            if await onIgnore(editableIds, keep) { unchecked = [] }
                        }
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(busy)
                }
            }
        } else {
            if !foreign.isEmpty {
                Text("Kito žmogaus vietinis Nr. \(foreign.map(\.docNo).joined(separator: ", ")) praleidžiamas — "
                    + "grąžinti jį gali tik įvedęs ar vadovas.")
                    .font(.caption2)
                    .foregroundStyle(Theme.warning)
            }
            Button("Grąžinti į „Nauji“") {
                Task {
                    if await onReset(editableIds) { unchecked = [] }
                }
            }
            .buttonStyle(PillButtonStyle())
            // Užrakintą mėnesį grąžinti negalima (kaip vebe).
            .disabled(busy || editableIds.isEmpty || locked)
        }
    }
}
