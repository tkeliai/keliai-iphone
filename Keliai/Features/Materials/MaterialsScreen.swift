import KeliaiKit
import SwiftUI

private enum MaterialForm: Identifiable {
    case usage(MaterialUsage?)
    case delivery
    case order

    var id: String {
        switch self {
        case let .usage(u): "usage-\(u?.id ?? "new")"
        case .delivery: "delivery"
        case .order: "order"
        }
    }
}

/// „Medžiagos" (veb `/m/medziagos`): objekto likučiai, poreikiai, gavimai, sunaudojimas, nurašymai.
struct MaterialsScreen: View {
    @Environment(AppModel.self) private var app

    @State private var data: SiteMaterials?
    @State private var catalog: MaterialsCatalog?
    @State private var loading = false
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?
    @State private var section = Prefs.string("materials.section") ?? "usage"
    @State private var form: MaterialForm?

    private var month: String { app.date.monthString }
    private var loadKey: String { "\(app.siteId ?? "")|\(month)|\(app.revision)" }
    private var isManager: Bool { app.me?.isManager ?? false }
    /// Tik pasirinkto objekto ir mėnesio duomenys — seno objekto rodyti ir į jį rašyti negalima.
    private var current: SiteMaterials? {
        guard let data, data.siteId == app.siteId, data.month == month else { return nil }
        return data
    }

    private static let sections: [(String, String)] = [
        ("balance", "Likučiai"), ("orders", "Užsakymai"), ("deliveries", "Gauta"), ("usage", "Sunaudota"),
        ("writeoffs", "Nurašymai"),
    ]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ModuleSiteButton()
                ModuleDayBar()
                Picker("", selection: $section) {
                    ForEach(Self.sections.indices, id: \.self) { i in
                        Text(Self.sections[i].1).tag(Self.sections[i].0)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .moduleField()
                if let notice { NoticeText(text: notice) }
                if let error { ErrorBanner(message: error) { Task { await load() } } }
                if let data = current {
                    if data.locked { NoticeText(text: "Mėnuo užrakintas — keisti negalima.") }
                    buttons(data)
                    content(data)
                } else if loading || (app.siteId != nil && error == nil) {
                    ProgressView().frame(maxWidth: .infinity).padding(24)
                }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Medžiagos")
        .task(id: loadKey) { await load() }
        .onChange(of: section) { _, value in Prefs.set("materials.section", value) }
        .sheet(item: $form) { item in
            if let data = current {
                switch item {
                case let .usage(usage):
                    MaterialUsageSheet(data: data, catalog: catalog?.materials ?? [], usage: usage,
                                       date: app.date.description) { text in done(text) }
                case .delivery:
                    MaterialLinesSheet(kind: .delivery, data: data, catalog: catalog, date: app.date.description) { text in
                        done(text)
                    }
                case .order:
                    MaterialLinesSheet(kind: .order, data: data, catalog: catalog, date: app.date.description) { text in
                        done(text)
                    }
                }
            }
        }
    }

    private func done(_ text: String) {
        notice = text
        app.changed()
    }

    private func buttons(_ data: SiteMaterials) -> some View {
        HStack(spacing: 8) {
            Button("Įrašyti sunaudojimą") { form = .usage(nil) }.disabled(data.locked)
            Button("Įrašyti gavimą") { form = .delivery }.disabled(data.locked)
            Button("Naujas poreikis") { form = .order }
        }
        .buttonStyle(PillButtonStyle())
        .font(.caption)
        .disabled(busy)
    }

    @ViewBuilder
    private func content(_ data: SiteMaterials) -> some View {
        switch section {
        case "balance": balances(data)
        case "orders": orders(data)
        case "deliveries": deliveries(data)
        case "writeoffs": writeOffs(data)
        default: usages(data)
        }
    }

    // MARK: - Likučiai

    @ViewBuilder
    private func balances(_ data: SiteMaterials) -> some View {
        let rows = MaterialRules.withPlan(balances: data.balances, plan: data.plan, catalog: catalog?.materials ?? [])
        if rows.isEmpty {
            ModuleEmpty(title: "Medžiagų judėjimo dar nėra", text: "Įrašykite pristatymą („Gauta\") arba sunaudojimą.")
        }
        ForEach(rows) { r in
            VStack(alignment: .leading, spacing: 4) {
                Text(r.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                if let planned = r.planned {
                    pair("Pagal sąmatą", planned, r.unit)
                }
                if let b = r.balance {
                    pair("Gauta", b.received + (b.transferredIn ?? 0), r.unit)
                    pair("Sunaudota", b.used, r.unit)
                    let back = (b.returned ?? 0) + (b.transferred ?? 0)
                    if back > 0 { pair("Grąžinta / perkelta", back, r.unit) }
                    if (b.scrapped ?? 0) > 0 { pair("Brokas", b.scrapped ?? 0, r.unit) }
                    pair("Likutis", b.balance, r.unit, strong: true)
                }
            }
            .moduleCard()
        }
    }

    private func pair(_ title: String, _ value: Double, _ unit: String, strong: Bool = false) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.muted)
            Spacer(minLength: 8)
            Text("\(Format.qty(value)) \(unit)")
                .fontWeight(strong ? .semibold : .regular)
                .foregroundStyle(value < 0 ? Theme.error : Theme.text)
                .monospacedDigit()
        }
        .font(.footnote)
    }

    // MARK: - Užsakymai

    private func statusColor(_ status: String) -> Color {
        switch status {
        case "DELIVERED", "BOOKED", "APPROVED": Theme.done
        case "CANCELLED": Theme.muted
        case "ORDERED", "SUBMITTED": Theme.primary
        default: Theme.submitted
        }
    }

    private func orderMeta(_ o: MaterialOrder) -> String {
        var parts: [String] = [MaterialRules.deliverToLabel(o.deliverTo ?? "SITE")]
        if let s = o.supplierName, !s.isEmpty { parts.append(s) }
        if let d = o.neededBy { parts.append("reikia iki \(String(d.prefix(10)))") }
        if let d = o.expectedDate { parts.append("žadėta \(String(d.prefix(10)))") }
        return parts.joined(separator: " · ")
    }

    private func orderWho(_ o: MaterialOrder) -> String {
        var text = "Poreikį pateikė \(o.requestedBy ?? "—"), \(IsoStamp.day(o.createdAt))"
        if let by = o.orderedBy, !by.isEmpty { text += " · užsakė \(by)" }
        return text
    }

    /// Poreikį atšaukia jį pateikęs arba vadovas; užsakytą — tik vadovas (kaip vebe).
    private func canCancel(_ o: MaterialOrder) -> Bool {
        if o.status == "CANCELLED" || o.status == "DELIVERED" { return false }
        if isManager { return true }
        guard let me = app.me?.id, let author = o.requestedById else { return false }
        return o.status == "REQUESTED" && author == me
    }

    @ViewBuilder
    private func orders(_ data: SiteMaterials) -> some View {
        if data.orders.isEmpty {
            ModuleEmpty(title: "Užsakymų nėra",
                        text: "„Poreikis\" — darbų vadovas surašo, ko reikia; projektų vadovas užsako.")
        }
        ForEach(data.orders) { o in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Nr. \(o.no)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    ModuleBadge(text: MaterialRules.orderStatusLabel(o.status), color: statusColor(o.status))
                    Spacer(minLength: 0)
                    if let total = o.total {
                        Text("\(MaterialRules.eur(total)) €").font(.footnote).foregroundStyle(Theme.muted)
                    }
                }
                Text(orderMeta(o)).font(.caption).foregroundStyle(Theme.muted)
                ForEach(o.lines) { l in
                    HStack(alignment: .top) {
                        Text(l.materialName + (l.spec.map { " (\($0))" } ?? "")).foregroundStyle(Theme.text)
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("\(Format.qty(l.quantity)) \(l.unit)").foregroundStyle(Theme.text)
                            if let got = l.deliveredQty, got > 0 {
                                Text("gauta \(Format.qty(got))").foregroundStyle(Theme.done)
                            }
                        }
                    }
                    .font(.footnote)
                }
                if let note = o.note, !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(Theme.text)
                }
                Text(orderWho(o)).font(.caption2).foregroundStyle(Theme.muted)
                if canCancel(o) {
                    Button("Atšaukti") {
                        Task {
                            await act("Užsakymas atšauktas.") {
                                try await app.api.run("POST", "/api/materials/orders/\(o.id)/cancel",
                                                      body: VersionInput(version: o.version))
                            }
                        }
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(busy)
                }
            }
            .moduleCard()
        }
    }

    // MARK: - Gauta

    private func deliveryMeta(_ d: MaterialDelivery) -> String {
        var parts: [String] = [MaterialRules.sourceLabel(d.source)]
        if let s = d.supplierName, !s.isEmpty { parts.append(s) }
        if let n = d.orderNo { parts.append("užs. Nr. \(n)") }
        if let n = d.docNo, !n.isEmpty { parts.append("Nr. \(n)") }
        if let n = d.invoiceNo, !n.isEmpty { parts.append("SF \(n)") }
        if let who = d.receivedBy, !who.isEmpty { parts.append(who) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func deliveries(_ data: SiteMaterials) -> some View {
        if data.deliveries.isEmpty {
            ModuleEmpty(title: "Pristatymų nėra", text: "„Gauta\" — važtaraštis: data, iš kur, kas ir kiek.")
        }
        ForEach(data.deliveries) { d in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(String(d.date.prefix(10))).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    if d.ivaz ?? false { ModuleBadge(text: "i.VAZ", color: Theme.primary) }
                    Spacer(minLength: 0)
                    if let total = d.total {
                        Text("\(MaterialRules.eur(total)) €").font(.footnote).foregroundStyle(Theme.muted)
                    }
                }
                Text(deliveryMeta(d)).font(.caption).foregroundStyle(Theme.muted)
                ForEach(d.lines) { l in
                    HStack {
                        Text(l.materialName).foregroundStyle(Theme.text)
                        Spacer(minLength: 8)
                        Text("\(Format.qty(l.quantity)) \(l.unit)").foregroundStyle(Theme.text)
                    }
                    .font(.footnote)
                }
                if let note = d.note, !note.isEmpty {
                    Text(note).font(.caption).foregroundStyle(Theme.text)
                }
                if isManager && !(d.locked ?? false) && !(d.ivaz ?? false) && !data.locked {
                    Button("Pašalinti") {
                        Task {
                            await act("Įrašas pašalintas.") {
                                try await app.api.run("DELETE", "/api/materials/deliveries/\(d.id)")
                            }
                        }
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(busy)
                }
            }
            .moduleCard()
        }
    }

    // MARK: - Sunaudota

    private func usageMeta(_ u: MaterialUsage) -> String {
        var parts: [String] = [String(u.date.prefix(10)), MaterialRules.usageKindLabel(u.kind)]
        if let w = u.work, !w.isEmpty { parts.append(w) }
        if let c = u.toSiteCode, !c.isEmpty { parts.append("→ \(c)") }
        if let n = u.note, !n.isEmpty { parts.append(n) }
        if let who = u.recordedBy, !who.isEmpty { parts.append(who) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func usages(_ data: SiteMaterials) -> some View {
        if data.usages.isEmpty {
            ModuleEmpty(title: "Sunaudojimo įrašų \(data.month) nėra",
                        text: "„Sunaudota\" — kas, kiek ir kuriam darbui; faktinis kiekis.")
        }
        ForEach(data.usages) { u in
            Button {
                form = .usage(u)
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(u.materialName).font(.subheadline).foregroundStyle(Theme.text)
                        Text(usageMeta(u)).font(.caption).foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 8)
                    if u.locked ?? false {
                        Image(systemName: "lock.fill").font(.caption).foregroundStyle(Theme.muted)
                    }
                    Text("\(Format.qty(u.quantity)) \(u.unit)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .monospacedDigit()
                }
                .moduleCard()
            }
            .buttonStyle(.plain)
            .disabled((u.locked ?? false) || data.locked)
        }
    }

    // MARK: - Nurašymai

    @ViewBuilder
    private func writeOffs(_ data: SiteMaterials) -> some View {
        if data.writeOffs.isEmpty {
            ModuleEmpty(title: "Nurašymų nėra",
                        text: "Nurašymas sudaromas iš mėnesio sunaudojimo: DV pateikia, PV patvirtina su pagrindu, "
                            + "apskaita nurašo.")
        }
        ForEach(data.writeOffs) { w in
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nr. \(w.no) · \(w.month)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    if let total = w.total {
                        Text("\(MaterialRules.eur(total)) €").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                Spacer(minLength: 0)
                ModuleBadge(text: MaterialRules.writeOffStatusLabel(w.status), color: statusColor(w.status))
            }
            .moduleCard()
        }
    }

    // MARK: - Duomenys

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
        guard let siteId = app.siteId else {
            data = nil
            form = nil
            return
        }
        let key = loadKey
        // Pasikeitė objektas ar mėnuo — senų duomenų nelaikome, atidarytą formą uždarome.
        if let old = data, old.siteId != siteId || old.month != month {
            data = nil
            form = nil
        }
        loading = true
        do {
            let d: SiteMaterials = try await app.api.get("/api/materials/site", query: ["siteId": siteId, "month": month])
            if key == loadKey {
                data = d
                if !busy { error = nil }
            }
            if catalog == nil {
                catalog = try? await app.api.get("/api/materials/catalog", as: MaterialsCatalog.self)
            }
        } catch {
            app.handle(error)
            if key == loadKey {
                data = nil
                self.error = moduleMessage(error)
            }
        }
        if key == loadKey { loading = false }
    }
}

// MARK: - Sunaudojimo įrašas

/// „Sunaudota objekte": faktinis kiekis; grąžinimas, perkėlimas ir brokas — likučių sprendimai.
private struct MaterialUsageSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let data: SiteMaterials
    let catalog: [MaterialItem]
    let usage: MaterialUsage?
    let date: String
    let onDone: (String) -> Void

    @State private var day = ""
    @State private var kind = "USED"
    @State private var materialId = ""
    @State private var quantity = ""
    @State private var workId = ""
    @State private var toSiteId = ""
    @State private var note = ""
    @State private var saving = false
    @State private var error: String?
    @State private var ready = false

    /// Pirmiausia — objekte esančios medžiagos, tada likęs katalogas.
    private var materials: [MaterialItem] {
        var seen = Set<String>()
        var list: [MaterialItem] = []
        for b in data.balances where seen.insert(b.materialId).inserted {
            list.append(MaterialItem(id: b.materialId, name: b.name, unit: b.unit))
        }
        for m in catalog where (m.active ?? true) && seen.insert(m.id).inserted { list.append(m) }
        return list
    }

    private var material: MaterialItem? { materials.first { $0.id == materialId } }
    private var balance: MaterialBalance? { data.balances.first { $0.materialId == materialId } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Faktinis kiekis, ne sąmatinis (MNP). Grąžinimas, perkėlimas ir brokas — likučių sprendimai.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    if let error { ErrorBanner(message: error) }
                }
                Section {
                    ModuleDateField(title: "Data", value: $day)
                    Picker("Kas atsitiko", selection: $kind) {
                        ForEach(MaterialRules.usageKinds, id: \.self) { k in
                            Text(MaterialRules.usageKindLabel(k)).tag(k)
                        }
                    }
                    Picker("Medžiaga", selection: $materialId) {
                        Text("— medžiaga —").tag("")
                        ForEach(materials) { m in
                            Text("\(m.name), \(m.unit)").tag(m.id)
                        }
                    }
                    HStack {
                        Text("Kiekis" + (material.map { ", \($0.unit)" } ?? ""))
                        Spacer(minLength: 8)
                        TextField("0", text: $quantity)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120)
                    }
                    if let b = balance {
                        Text("Likutis objekte: \(Format.qty(b.balance)) \(b.unit)").font(.caption).foregroundStyle(Theme.muted)
                    }
                    if kind == "USED" {
                        Picker("Kuriam darbui", selection: $workId) {
                            Text("— darbas (neprivaloma) —").tag("")
                            ForEach(data.works) { w in
                                Text((w.no.map { "\($0) · " } ?? "") + w.description).tag(w.id)
                            }
                        }
                    }
                    if kind == "TRANSFERRED" {
                        Picker("Į kurį objektą", selection: $toSiteId) {
                            Text("— objektas —").tag("")
                            ForEach(data.sites.filter { $0.id != data.siteId }) { s in
                                Text(s.label).tag(s.id)
                            }
                        }
                    }
                    TextField("Pastaba", text: $note, axis: .vertical).lineLimit(1...3)
                }
                if usage != nil {
                    Section {
                        Button("Pašalinti", role: .destructive) { Task { await save(remove: true) } }
                    }
                }
            }
            .disabled(saving)
            .navigationTitle(usage == nil ? "Sunaudota objekte" : "Sunaudojimo įrašas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saugoma…" : "Išsaugoti") { Task { await save(remove: false) } }.disabled(saving)
                }
            }
            .onAppear(perform: prepare)
        }
        .interactiveDismissDisabled(saving)
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        day = date
        guard let u = usage else { return }
        day = String(u.date.prefix(10))
        kind = u.kind
        materialId = u.materialId
        quantity = Format.editable(u.quantity)
        workId = u.estimateLineId ?? ""
        toSiteId = u.toSiteId ?? ""
        note = u.note ?? ""
    }

    private func save(remove: Bool) async {
        let amount = remove ? 0 : (Rules.parseNumber(quantity) ?? 0)
        guard !materialId.isEmpty, remove || amount > 0 else {
            error = "Pasirinkite medžiagą ir įrašykite kiekį."
            return
        }
        if kind == "TRANSFERRED" && toSiteId.isEmpty && !remove {
            error = "Nurodykite, į kurį objektą perkeliama."
            return
        }
        saving = true
        error = nil
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let input = MaterialUsageInput(
            id: usage?.id, siteId: data.siteId, date: day, materialId: materialId, quantity: Rules.round4(amount),
            kind: kind, estimateLineId: kind == "USED" && !workId.isEmpty ? workId : nil,
            toSiteId: kind == "TRANSFERRED" && !toSiteId.isEmpty ? toSiteId : nil,
            note: text.isEmpty ? nil : text, version: usage?.version)
        do {
            try await app.api.run("PUT", "/api/materials/usage", body: input)
            onDone(remove ? "Įrašas pašalintas." : "Išsaugota.")
            dismiss()
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        saving = false
    }
}

// MARK: - Gavimas ir poreikis

private struct MaterialLine: Identifiable {
    let id = UUID()
    var materialId = ""
    var quantity = ""
}

/// Bendra forma su medžiagų eilutėmis: pristatymas („Gauta") arba medžiagų poreikis.
private struct MaterialLinesSheet: View {
    enum Kind { case delivery, order }

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let kind: Kind
    let data: SiteMaterials
    let catalog: MaterialsCatalog?
    let date: String
    let onDone: (String) -> Void

    @State private var day = ""
    @State private var source = "SUPPLIER"
    @State private var supplierId = ""
    @State private var docNo = ""
    @State private var neededBy = ""
    @State private var deliverTo = "SITE"
    @State private var note = ""
    @State private var lines = [MaterialLine()]
    @State private var saving = false
    @State private var error: String?

    private var materials: [MaterialItem] { (catalog?.materials ?? []).filter { $0.active ?? true } }
    private var suppliers: [MaterialSupplier] { (catalog?.suppliers ?? []).filter { $0.active ?? true } }

    var body: some View {
        NavigationStack {
            Form {
                if let error {
                    Section { ErrorBanner(message: error) }
                }
                if kind == .delivery {
                    Section {
                        ModuleDateField(title: "Data", value: $day)
                        Picker("Iš kur", selection: $source) {
                            Text(MaterialRules.sourceLabel("SUPPLIER")).tag("SUPPLIER")
                            Text(MaterialRules.sourceLabel("WAREHOUSE")).tag("WAREHOUSE")
                        }
                        if source == "SUPPLIER" {
                            Picker("Tiekėjas", selection: $supplierId) {
                                Text("— nenurodyta —").tag("")
                                ForEach(suppliers) { s in
                                    Text(s.name).tag(s.id)
                                }
                            }
                        }
                        TextField("Važtaraščio Nr.", text: $docNo)
                    }
                } else {
                    Section {
                        Toggle("Kada reikia objekte", isOn: Binding(
                            get: { !neededBy.isEmpty }, set: { neededBy = $0 ? date : "" }))
                        if !neededBy.isEmpty {
                            ModuleDateField(title: "Kada reikia objekte", value: $neededBy)
                        }
                        Picker("Pristatyti", selection: $deliverTo) {
                            Text(MaterialRules.deliverToLabel("SITE")).tag("SITE")
                            Text(MaterialRules.deliverToLabel("WAREHOUSE")).tag("WAREHOUSE")
                        }
                    }
                }
                Section {
                    ForEach($lines) { $line in
                        HStack(spacing: 8) {
                            Picker("Medžiaga", selection: $line.materialId) {
                                Text("— medžiaga —").tag("")
                                ForEach(materials) { m in
                                    Text("\(m.name), \(m.unit)").tag(m.id)
                                }
                            }
                            .labelsHidden()
                            Spacer(minLength: 0)
                            TextField("0", text: $line.quantity)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                        }
                    }
                    .onDelete { lines.remove(atOffsets: $0) }
                    Button {
                        lines.append(MaterialLine())
                    } label: {
                        Label("Eilutė", systemImage: "plus")
                    }
                }
                Section {
                    TextField(kind == .delivery ? "Pastaba" : "Pastabos", text: $note, axis: .vertical).lineLimit(1...3)
                }
            }
            .disabled(saving)
            .navigationTitle(kind == .delivery ? "Gauta" : "Medžiagų poreikis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saugoma…" : "Išsaugoti") { Task { await save() } }.disabled(saving)
                }
            }
            .onAppear {
                if day.isEmpty { day = date }
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() async {
        let filled = lines.filter { !$0.materialId.isEmpty || !$0.quantity.trimmingCharacters(in: .whitespaces).isEmpty }
        if filled.isEmpty {
            error = "Įrašykite bent vieną eilutę."
            return
        }
        var parsed: [(id: String, quantity: Double)] = []
        for line in filled {
            guard !line.materialId.isEmpty, let q = Rules.parseNumber(line.quantity), q > 0 else {
                error = "Kiekvienai eilutei — medžiaga ir kiekis didesnis už nulį."
                return
            }
            parsed.append((id: line.materialId, quantity: Rules.round4(q)))
        }
        saving = true
        error = nil
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let doc = docNo.trimmingCharacters(in: .whitespaces)
        do {
            switch kind {
            case .delivery:
                let input = MaterialDeliveryInput(
                    siteId: data.siteId, date: day, source: source,
                    supplierId: source == "SUPPLIER" && !supplierId.isEmpty ? supplierId : nil,
                    docNo: doc.isEmpty ? nil : doc, note: text.isEmpty ? nil : text,
                    lines: parsed.map { .init(materialId: $0.id, quantity: $0.quantity) })
                try await app.api.run("POST", "/api/materials/deliveries", body: input)
                onDone("Pristatymas išsaugotas.")
            case .order:
                let input = MaterialOrderInput(
                    siteId: data.siteId, lines: parsed.map { .init(materialId: $0.id, quantity: $0.quantity) },
                    neededBy: neededBy.isEmpty ? nil : neededBy, deliverTo: deliverTo, note: text.isEmpty ? nil : text)
                try await app.api.run("POST", "/api/materials/orders", body: input)
                onDone("Poreikis pateiktas.")
            }
            dismiss()
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        saving = false
    }
}
