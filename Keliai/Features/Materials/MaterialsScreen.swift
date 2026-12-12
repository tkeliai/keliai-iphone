import KeliaiKit
import SwiftUI

private enum MaterialForm: Identifiable {
    case usage(MaterialUsage?)
    /// Pristatymas: redaguojamas arba naujas (ir „Gauta pagal užsakymą").
    case delivery(MaterialDelivery?, MaterialOrder?)
    case order(MaterialOrder?)
    case place(MaterialOrder)
    case quote(MaterialOrder)
    case writeOff(String)
    case plan(String?)

    var id: String {
        switch self {
        case let .usage(u): "usage-\(u?.id ?? "new")"
        case let .delivery(d, o): "delivery-\(d?.id ?? "new")-\(o?.id ?? "")"
        case let .order(o): "order-\(o?.id ?? "new")"
        case let .place(o): "place-\(o.id)"
        case let .quote(o): "quote-\(o.id)"
        case let .writeOff(id): "writeoff-\(id)"
        case let .plan(id): "plan-\(id ?? "new")"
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
    /// Laukia patvirtinimo: atšaukiamas užsakymas, šalinamas pristatymas.
    @State private var cancelling: MaterialOrder?
    @State private var removing: MaterialDelivery?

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
                sheet(item, data)
            }
        }
        .confirmationDialog("Atšaukti užsakymą?", isPresented: cancellingShown, titleVisibility: .visible,
                            presenting: cancelling) { o in
            Button("Atšaukti užsakymą", role: .destructive) {
                Task {
                    await act("Užsakymas atšauktas.") {
                        try await app.api.run("POST", "/api/materials/orders/\(o.id)/cancel",
                                              body: VersionInput(version: o.version))
                    }
                }
            }
            Button("Uždaryti", role: .cancel) {}
        }
        .confirmationDialog("Pašalinti pristatymą?", isPresented: removingShown, titleVisibility: .visible,
                            presenting: removing) { d in
            Button("Pašalinti", role: .destructive) {
                Task {
                    await act("Pristatymas pašalintas.") {
                        try await app.api.run("DELETE", "/api/materials/deliveries/\(d.id)")
                    }
                }
            }
            Button("Atšaukti", role: .cancel) {}
        }
    }

    private var cancellingShown: Binding<Bool> {
        Binding(get: { cancelling != nil }, set: { if !$0 { cancelling = nil } })
    }

    private var removingShown: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }

    @ViewBuilder
    private func sheet(_ item: MaterialForm, _ data: SiteMaterials) -> some View {
        let day = app.date.description
        switch item {
        case let .usage(usage):
            MaterialUsageSheet(data: data, catalog: catalog?.materials ?? [], usage: usage, date: day) { text in
                done(text)
            }
        case let .delivery(delivery, order):
            MaterialDeliverySheet(data: data, catalog: catalog, delivery: delivery, initialOrder: order, date: day,
                                  onMaterial: { m in added(m) }, onDone: { text in done(text) })
        case let .order(order):
            MaterialOrderSheet(data: data, catalog: catalog, order: order, date: day,
                               onMaterial: { m in added(m) }, onDone: { text in done(text) })
        case let .place(order):
            MaterialPlaceSheet(order: order, catalog: catalog, date: day) { text in done(text) }
        case let .quote(order):
            MaterialQuoteSheet(order: order, catalog: catalog, date: day) { text in done(text) }
        case let .writeOff(id):
            MaterialWriteOffSheet(id: id) { text in done(text) }
        case let .plan(materialId):
            MaterialPlanSheet(data: data, catalog: catalog, materialId: materialId,
                              onMaterial: { m in added(m) }, onDone: { text in done(text) })
        }
    }

    private func done(_ text: String) {
        notice = text
        app.changed()
    }

    /// Formoje sukurta nauja medžiaga — iškart į katalogą.
    private func added(_ material: MaterialItem) {
        catalog = (catalog ?? MaterialsCatalog(materials: [], suppliers: [])).adding(material)
    }

    private func buttons(_ data: SiteMaterials) -> some View {
        HStack(spacing: 8) {
            Button("Įrašyti sunaudojimą") { form = .usage(nil) }.disabled(data.locked)
            Button("Įrašyti gavimą") { form = .delivery(nil, nil) }.disabled(data.locked)
            Button("Naujas poreikis") { form = .order(nil) }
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
            balanceCard(r)
        }
        if isManager {
            Button {
                form = .plan(nil)
            } label: {
                Label("Kiekis pagal sąmatą", systemImage: "plus")
            }
            .buttonStyle(PillButtonStyle())
            .disabled(busy)
        }
    }

    private func balanceCard(_ r: PlannedBalance) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(r.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            if let planned = r.planned {
                // Paspaudus — iš kurių sąmatos darbų susideda kiekis.
                Button {
                    form = .plan(r.materialId)
                } label: {
                    HStack {
                        Text("Pagal sąmatą").foregroundStyle(Theme.primary)
                        Spacer(minLength: 8)
                        Text("\(Format.qty(planned)) \(r.unit)").foregroundStyle(Theme.primary).monospacedDigit()
                    }
                    .font(.footnote)
                }
                .buttonStyle(.plain)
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
        if let by = o.orderedBy, !by.isEmpty {
            text += " · užsakė \(by)"
            if let at = o.orderedAt { text += ", \(IsoStamp.day(at))" }
        }
        return text
    }

    private func isOwn(_ o: MaterialOrder) -> Bool {
        guard let me = app.me?.id, let author = o.requestedById else { return false }
        return author == me
    }

    /// Poreikį keičia jį pateikęs arba vadovas; užsakytą — tik vadovas (kaip vebe).
    private func canEdit(_ o: MaterialOrder) -> Bool {
        if o.status == "REQUESTED" { return isManager || isOwn(o) }
        return o.status == "ORDERED" && isManager
    }

    /// Poreikį atšaukia jį pateikęs arba vadovas; užsakytą — tik vadovas (kaip vebe).
    private func canCancel(_ o: MaterialOrder) -> Bool {
        if o.status == "CANCELLED" || o.status == "DELIVERED" { return false }
        if isManager { return true }
        return o.status == "REQUESTED" && isOwn(o)
    }

    private func isOpen(_ o: MaterialOrder) -> Bool { o.status == "REQUESTED" || o.status == "ORDERED" }

    @ViewBuilder
    private func orders(_ data: SiteMaterials) -> some View {
        if data.orders.isEmpty {
            ModuleEmpty(title: "Užsakymų nėra",
                        text: "„Poreikis\" — darbų vadovas surašo, ko reikia; projektų vadovas užsako.")
        }
        ForEach(data.orders) { o in
            orderCard(o, data)
        }
    }

    private func orderLine(_ l: MaterialOrder.Line) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .top) {
                Text(l.materialName + (l.spec.map { " (\($0))" } ?? "")).foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(Format.qty(l.quantity)) \(l.unit)").foregroundStyle(Theme.text)
                    if let got = l.deliveredQty, got > 0 {
                        Text("gauta \(Format.qty(got))").foregroundStyle(Theme.done)
                    }
                    if let p = l.unitPrice {
                        Text("\(MaterialRules.eur(p)) €").foregroundStyle(Theme.muted)
                    }
                }
            }
            if let w = l.work, !w.isEmpty {
                Text(w).font(.caption2).foregroundStyle(Theme.muted)
            }
        }
        .font(.footnote)
    }

    private func quoteTerms(_ q: MaterialOrder.Quote) -> String {
        var parts: [String] = []
        if let t = q.deliveryTerms, !t.isEmpty { parts.append(t) }
        if let t = q.paymentTerms, !t.isEmpty { parts.append(t) }
        return parts.joined(separator: "; ")
    }

    private func quoteTitle(_ q: MaterialOrder.Quote) -> String {
        var text = q.supplierName
        if q.chosen ?? false { text += " ✓" }
        if let at = q.receivedAt { text += " · \(String(at.prefix(10)))" }
        return text
    }

    private func quoteSum(_ q: MaterialOrder.Quote) -> String {
        let sum = q.total.map { "\(MaterialRules.eur($0)) €" } ?? "—"
        return (q.complete ?? true) ? sum : sum + " *"
    }

    private func canChoose(_ q: MaterialOrder.Quote, _ o: MaterialOrder) -> Bool {
        isManager && !(q.chosen ?? false) && o.status != "CANCELLED" && o.status != "DELIVERED"
    }

    private func quoteRow(_ q: MaterialOrder.Quote, _ o: MaterialOrder) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                Text(quoteTitle(q)).foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                Text(quoteSum(q)).foregroundStyle(Theme.text).monospacedDigit()
            }
            if !quoteTerms(q).isEmpty {
                Text(quoteTerms(q)).font(.caption2).foregroundStyle(Theme.muted)
            }
            if !(q.complete ?? true) {
                Text("Ne visos eilutės įkainotos").font(.caption2).foregroundStyle(Theme.muted)
            }
            if canChoose(q, o) {
                Button("Pasirinkti") {
                    Task {
                        await act("Pasiūlymas pasirinktas — tiekėjas ir kainos perkelti į užsakymą.") {
                            try await app.api.run("POST", "/api/materials/orders/\(o.id)/quotes/\(q.id)/choose",
                                                  body: VersionInput(version: o.version))
                        }
                    }
                }
                .buttonStyle(PillButtonStyle())
                .disabled(busy)
            }
        }
        .font(.footnote)
    }

    @ViewBuilder
    private func quotes(_ o: MaterialOrder) -> some View {
        let list = o.quotes ?? []
        if !list.isEmpty {
            Divider()
            Text("Pasiūlymas").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
            ForEach(list) { q in
                quoteRow(q, o)
            }
        }
    }

    private func orderActions(_ o: MaterialOrder, _ data: SiteMaterials) -> some View {
        LapasFlow(spacing: 6) {
            if canEdit(o) {
                Button("Redaguoti") { form = .order(o) }
            }
            if isManager && isOpen(o) {
                Button(o.status == "REQUESTED" ? "Užsakyti" : "Keisti užsakymą") { form = .place(o) }
                Button("Pasiūlymas") { form = .quote(o) }
            }
            if isOpen(o) {
                Button("Gauta pagal užsakymą") { form = .delivery(nil, o) }.disabled(data.locked)
            }
            if isManager && o.status == "ORDERED" {
                Button("Užbaigti") {
                    Task {
                        await act("Užsakymas užbaigtas.") {
                            try await app.api.run("POST", "/api/materials/orders/\(o.id)/close",
                                                  body: VersionInput(version: o.version))
                        }
                    }
                }
            }
            if canCancel(o) {
                Button("Atšaukti") { cancelling = o }
            }
        }
        .buttonStyle(PillButtonStyle())
        .disabled(busy)
    }

    private func orderCard(_ o: MaterialOrder, _ data: SiteMaterials) -> some View {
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
                orderLine(l)
            }
            if let note = o.note, !note.isEmpty {
                Text(note).font(.caption).foregroundStyle(Theme.text)
            }
            Text(orderWho(o)).font(.caption2).foregroundStyle(Theme.muted)
            quotes(o)
            orderActions(o, data)
        }
        .moduleCard()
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
            deliveryCard(d, data)
        }
    }

    private func deliveryLine(_ l: MaterialDelivery.Line) -> some View {
        HStack(alignment: .top) {
            Text(l.materialName).foregroundStyle(Theme.text)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(Format.qty(l.quantity)) \(l.unit)").foregroundStyle(Theme.text)
                if let p = l.unitPrice {
                    Text("\(MaterialRules.eur(p)) €").foregroundStyle(Theme.muted)
                }
            }
        }
        .font(.footnote)
    }

    private func deliveryCard(_ d: MaterialDelivery, _ data: SiteMaterials) -> some View {
        let locked = d.locked ?? false
        return VStack(alignment: .leading, spacing: 4) {
            // Paspaudus — pristatymo forma (užrakinto mėnesio — neatidaroma).
            Button {
                form = .delivery(d, nil)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(String(d.date.prefix(10))).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        if d.ivaz ?? false { ModuleBadge(text: "i.VAZ", color: Theme.primary) }
                        if locked { Image(systemName: "lock.fill").font(.caption).foregroundStyle(Theme.muted) }
                        Spacer(minLength: 0)
                        if let total = d.total {
                            Text("\(MaterialRules.eur(total)) €").font(.footnote).foregroundStyle(Theme.muted)
                        }
                    }
                    Text(deliveryMeta(d)).font(.caption).foregroundStyle(Theme.muted)
                    ForEach(d.lines) { l in
                        deliveryLine(l)
                    }
                    if let note = d.note, !note.isEmpty {
                        Text(note).font(.caption).foregroundStyle(Theme.text)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(locked || busy)
            if isManager && !locked && !(d.ivaz ?? false) {
                Button("Pašalinti") { removing = d }
                .buttonStyle(PillButtonStyle())
                .disabled(busy)
            }
        }
        .moduleCard()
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

    private func writeOffWho(_ w: MaterialWriteOff) -> String {
        var parts: [String] = []
        if let total = w.total { parts.append("\(MaterialRules.eur(total)) €") }
        if let s = w.dvConfirmed { parts.append("DV \(s.name)") }
        if let s = w.pvConfirmed { parts.append("PV \(s.name)") }
        if let s = w.booked { parts.append("Apskaita \(String(s.at.prefix(10)))") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func writeOffs(_ data: SiteMaterials) -> some View {
        let pending = MaterialRules.pendingWriteOff(data.usages)
        Button("Sudaryti nurašymą už \(data.month)") {
            Task { await createWriteOff(data) }
        }
        .buttonStyle(PillButtonStyle(filled: true))
        .disabled(busy || pending == 0)
        Text(pending > 0 ? "\(pending) įr. dar neįtraukta į nurašymą" : "Visi šio mėnesio įrašai jau nurašymuose")
            .font(.caption)
            .foregroundStyle(Theme.muted)
        if data.writeOffs.isEmpty {
            ModuleEmpty(title: "Nurašymų nėra",
                        text: "Nurašymas sudaromas iš mėnesio sunaudojimo: DV pateikia, PV patvirtina su pagrindu, "
                            + "apskaita nurašo.")
        }
        ForEach(data.writeOffs) { w in
            Button {
                form = .writeOff(w.id)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Nr. \(w.no) · \(w.month)").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        if !writeOffWho(w).isEmpty {
                            Text(writeOffWho(w)).font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                    ModuleBadge(text: MaterialRules.writeOffStatusLabel(w.status), color: statusColor(w.status))
                }
                .moduleCard()
            }
            .buttonStyle(.plain)
            .disabled(busy)
        }
    }

    /// Juodraštis iš mėnesio sunaudojimo; sukūrus — iškart atidaroma kortelė.
    private func createWriteOff(_ data: SiteMaterials) async {
        guard !busy else { return }
        busy = true
        error = nil
        notice = nil
        do {
            let card: MaterialWriteOffCard = try await app.api.send(
                "POST", "/api/materials/writeoffs", body: MaterialWriteOffCreateInput(siteId: data.siteId, month: data.month))
            notice = "Nurašymo juodraštis sudarytas."
            await load()
            form = .writeOff(card.writeOff.id)
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
            await load()
        }
        busy = false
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
                // Atidaryta forma laikosi ant šių duomenų — neatsinaujinus jie paliekami (forma neužsidaro,
                // įvestis nedingsta); klaida rodoma virš senų duomenų.
                if form == nil { data = nil }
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
