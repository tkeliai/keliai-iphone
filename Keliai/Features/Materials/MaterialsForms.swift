import KeliaiKit
import SwiftUI

// MARK: - Bendri gabalai

/// Klaida formoje. 409 — įrašą kažkas pakeitė: sąrašas už formos perkraunamas, forma lieka su klaida.
@MainActor
func materialFailure(_ error: Error, _ app: AppModel) -> String {
    app.handle(error)
    if let api = error as? APIError, api.status == 409 { app.changed() }
    return moduleMessage(error)
}

/// Laukas be reikšmės siunčiamas kaip `null`.
func materialText(_ text: String) -> String? {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return t.isEmpty ? nil : t
}

/// Objekto medžiagos (sąmata ir likučiai) — sąraše rodomos pirmos.
func materialSiteIds(_ data: SiteMaterials) -> Set<String> {
    var ids = Set<String>()
    for b in data.balances { ids.insert(b.materialId) }
    for p in data.plan { ids.insert(p.materialId) }
    return ids
}

/// Neprivaloma data: jungiklis ir datos laukas.
struct MaterialOptionalDate: View {
    let title: String
    @Binding var value: String
    let initial: String
    var disabled = false

    private var isOn: Binding<Bool> {
        Binding(get: { !value.isEmpty }, set: { value = $0 ? initial : "" })
    }

    var body: some View {
        Toggle(title, isOn: isOn).disabled(disabled)
        if !value.isEmpty {
            ModuleDateField(title: title, value: $value).disabled(disabled)
        }
    }
}

/// Teksto laukas su pavadinimu virš jo.
struct MaterialTextField: View {
    let title: String
    var placeholder = ""
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(Theme.muted)
            TextField(placeholder, text: $text, axis: .vertical).lineLimit(1...3)
        }
    }
}

// MARK: - Medžiagos pasirinkimas

/// Eilutė su pasirinkta medžiaga; paspaudus — sąrašas su paieška ir „+ Nauja medžiaga…".
struct MaterialPickerLink: View {
    let materials: [MaterialItem]
    let siteIds: Set<String>
    @Binding var materialId: String
    var allowNew = true
    var newName = ""
    var newUnit = ""
    let onCreated: (MaterialItem) -> Void

    private var title: String {
        guard let m = materials.first(where: { $0.id == materialId }) else { return "— medžiaga —" }
        return MaterialRules.materialLabel(m)
    }

    var body: some View {
        NavigationLink {
            MaterialPickerList(materials: materials, siteIds: siteIds, materialId: $materialId, allowNew: allowNew,
                               newName: newName, newUnit: newUnit, onCreated: onCreated)
        } label: {
            Text(title).foregroundStyle(materialId.isEmpty ? Theme.muted : Theme.text)
        }
    }
}

struct MaterialPickerList: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let materials: [MaterialItem]
    let siteIds: Set<String>
    @Binding var materialId: String
    let allowNew: Bool
    let newName: String
    let newUnit: String
    let onCreated: (MaterialItem) -> Void

    @State private var search = ""
    @State private var creating = false
    @State private var name = ""
    @State private var unit = ""
    @State private var saving = false
    @State private var error: String?

    private var found: [MaterialItem] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        let list = materials.filter { ($0.active ?? true) || $0.id == materialId }
        if q.isEmpty { return list }
        return list.filter { m in
            let text = "\(m.name) \(m.code ?? "") \(m.category ?? "")".lowercased()
            return text.contains(q)
        }
    }

    private var own: [MaterialItem] { found.filter { siteIds.contains($0.id) } }
    private var other: [MaterialItem] { found.filter { !siteIds.contains($0.id) } }

    var body: some View {
        List {
            if let error {
                Section { ErrorBanner(message: error) }
            }
            if allowNew { newSection }
            if !own.isEmpty {
                Section {
                    ForEach(own) { m in row(m) }
                } header: {
                    Text("Šio objekto medžiagos")
                }
            }
            if !other.isEmpty {
                Section {
                    ForEach(other) { m in row(m) }
                } header: {
                    Text(own.isEmpty ? "" : "Kitos")
                }
            }
        }
        .searchable(text: $search, prompt: Text("Ieškoti: pavadinimas, kodas, kategorija…"))
        .navigationTitle("Medžiaga")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(saving)
    }

    private func row(_ m: MaterialItem) -> some View {
        Button {
            materialId = m.id
            dismiss()
        } label: {
            HStack {
                Text(MaterialRules.materialLabel(m)).foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                if m.id == materialId {
                    Image(systemName: "checkmark").foregroundStyle(Theme.primary)
                }
            }
        }
    }

    @ViewBuilder
    private var newSection: some View {
        if creating {
            Section {
                TextField("Pavadinimas (kaip apskaitoje)", text: $name)
                TextField("vnt.", text: $unit).textInputAutocapitalization(.never)
                Button("Sukurti") { Task { await create() } }
                Button("Atšaukti") { creating = false }
            }
        } else {
            Section {
                Button("+ Nauja medžiaga…") {
                    name = newName
                    unit = newUnit
                    creating = true
                }
            }
        }
    }

    private func create() async {
        let n = name.trimmingCharacters(in: .whitespaces)
        let u = unit.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !u.isEmpty, !saving else { return }
        saving = true
        error = nil
        do {
            let item: MaterialItem = try await app.api.send("POST", "/api/materials/catalog/materials",
                                                            body: MaterialCreateInput(name: n, unit: u))
            onCreated(item)
            materialId = item.id
            dismiss()
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        saving = false
    }
}

// MARK: - Poreikis / užsakymas

struct MaterialOrderLineDraft: Identifiable {
    let id = UUID()
    var lineId: String?
    var materialId = ""
    var quantity = ""
    var price = ""
    var spec = ""
    var workId = ""
    var note: String?
}

struct MaterialOrderLineSection: View {
    @Binding var line: MaterialOrderLineDraft
    let materials: [MaterialItem]
    let siteIds: Set<String>
    let works: [SiteMaterials.Work]
    let manager: Bool
    let onMaterial: (MaterialItem) -> Void
    let onRemove: () -> Void

    private var unit: String { materials.first(where: { $0.id == line.materialId })?.unit ?? "" }

    var body: some View {
        Section {
            MaterialPickerLink(materials: materials, siteIds: siteIds, materialId: $line.materialId,
                               onCreated: onMaterial)
            HStack(spacing: 8) {
                TextField("Kiekis", text: $line.quantity).keyboardType(.decimalPad)
                Text(unit).foregroundStyle(Theme.muted)
                if manager {
                    TextField("Kaina", text: $line.price)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 110)
                }
            }
            TextField("Techninis aprašymas tiekėjui (frakcija, klasė, standartas…)", text: $line.spec, axis: .vertical)
                .lineLimit(1...3)
            if !works.isEmpty {
                Picker("Kuriam darbui", selection: $line.workId) {
                    Text("— darbas (neprivaloma) —").tag("")
                    ForEach(works) { w in
                        Text(MaterialRules.workLabel(w)).tag(w.id)
                    }
                }
            }
            Button(role: .destructive, action: onRemove) {
                Label("Pašalinti eilutę", systemImage: "trash")
            }
        }
    }
}

/// „Medžiagų poreikis" / „Užsakymas Nr. …": DV surašo, ko reikia; vadovas — ir kainas.
struct MaterialOrderSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let data: SiteMaterials
    let catalog: MaterialsCatalog?
    let order: MaterialOrder?
    let date: String
    let onMaterial: (MaterialItem) -> Void
    let onDone: (String) -> Void

    @State private var lines = [MaterialOrderLineDraft()]
    @State private var neededBy = ""
    @State private var deliverTo = "SITE"
    @State private var address = ""
    @State private var contact = ""
    @State private var note = ""
    @State private var saving = false
    @State private var error: String?
    @State private var ready = false

    private var manager: Bool { app.me?.isManager ?? false }
    private var materials: [MaterialItem] { catalog?.materials ?? [] }
    private var title: String {
        guard let order else { return "Medžiagų poreikis" }
        return "Užsakymas Nr. \(order.no)"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Darbų vadovas pateikia poreikį projektų vadovui; tiekėją, kainas ir užsakymo sąlygas nustato "
                        + "projektų vadovas (DV §4.4).")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    if let error { ErrorBanner(message: error) }
                }
                ForEach($lines) { $line in
                    MaterialOrderLineSection(line: $line, materials: materials, siteIds: materialSiteIds(data),
                                             works: data.works, manager: manager, onMaterial: onMaterial) {
                        remove(line.id)
                    }
                }
                Section {
                    Button {
                        lines.append(MaterialOrderLineDraft())
                    } label: {
                        Label("Eilutė", systemImage: "plus")
                    }
                }
                Section {
                    MaterialOptionalDate(title: "Kada reikia objekte", value: $neededBy, initial: date)
                    Picker("Pristatyti", selection: $deliverTo) {
                        Text(MaterialRules.deliverToLabel("SITE")).tag("SITE")
                        Text(MaterialRules.deliverToLabel("WAREHOUSE")).tag("WAREHOUSE")
                    }
                    MaterialTextField(title: "Kontaktinis asmuo objekte", placeholder: "Vardas, tel.", text: $contact)
                    MaterialTextField(title: "Pristatymo adresas",
                                      placeholder: "Objektas arba sandėlis, Mažeikių g. 18, Telšiai", text: $address)
                    MaterialTextField(title: "Pastabos", text: $note)
                }
            }
            .disabled(saving)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(order == nil ? "Pateikti poreikį" : "Išsaugoti") { Task { await save() } }.disabled(saving)
                }
            }
            .onAppear(perform: prepare)
        }
        .interactiveDismissDisabled(saving)
    }

    private func remove(_ id: UUID) {
        lines.removeAll { $0.id == id }
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        guard let o = order else { return }
        var list: [MaterialOrderLineDraft] = []
        for l in o.lines {
            var d = MaterialOrderLineDraft()
            d.lineId = l.id
            d.materialId = l.materialId
            d.quantity = Format.editable(l.quantity)
            if let p = l.unitPrice { d.price = Format.editable(p) }
            d.spec = l.spec ?? ""
            d.workId = l.estimateLineId ?? ""
            d.note = l.note
            list.append(d)
        }
        lines = list
        neededBy = String((o.neededBy ?? "").prefix(10))
        deliverTo = o.deliverTo ?? "SITE"
        address = o.address ?? ""
        contact = o.contact ?? ""
        note = o.note ?? ""
    }

    private func save() async {
        guard !saving else { return }
        var body: [MaterialOrderInput.Line] = []
        for l in lines {
            let qText = l.quantity.trimmingCharacters(in: .whitespaces)
            if l.materialId.isEmpty && qText.isEmpty { continue }
            guard !l.materialId.isEmpty, let q = Rules.parseNumber(qText), q > 0 else {
                error = "Kiekvienai eilutei — medžiaga ir kiekis didesnis už nulį."
                return
            }
            var price: Double?
            if manager {
                switch MachineryRules.optionalNumber(l.price) {
                case let .success(value): price = value
                case .failure:
                    error = "Kaina — skaičius."
                    return
                }
            }
            body.append(MaterialOrderInput.Line(
                id: l.lineId, materialId: l.materialId, quantity: Rules.round4(q), spec: materialText(l.spec),
                unitPrice: price, estimateLineId: l.workId.isEmpty ? nil : l.workId, note: l.note))
        }
        if body.isEmpty {
            error = "Įrašykite bent vieną eilutę."
            return
        }
        saving = true
        error = nil
        let input = MaterialOrderInput(
            siteId: data.siteId, lines: body, neededBy: neededBy.isEmpty ? nil : neededBy, deliverTo: deliverTo,
            address: materialText(address), contact: materialText(contact), note: materialText(note),
            version: order?.version)
        do {
            if let order {
                try await app.api.run("PUT", "/api/materials/orders/\(order.id)", body: input)
                onDone("Užsakymas pakeistas.")
            } else {
                try await app.api.run("POST", "/api/materials/orders", body: input)
                onDone("Poreikis pateiktas.")
            }
            dismiss()
        } catch {
            self.error = materialFailure(error, app)
        }
        saving = false
    }
}

// MARK: - Užsakyti ir pasiūlymas

/// Užsakymo eilutės su kainos lauku (užsakant ir įrašant tiekėjo pasiūlymą).
struct MaterialPriceRows: View {
    let lines: [MaterialOrder.Line]
    @Binding var prices: [String: String]
    var showSum = false

    private func binding(_ id: String) -> Binding<String> {
        Binding(get: { prices[id] ?? "" }, set: { prices[id] = $0 })
    }

    private func sum(_ l: MaterialOrder.Line) -> String {
        guard let p = Rules.parseNumber(prices[l.id] ?? "") else { return "" }
        return "\(MaterialRules.eur(l.quantity * p)) €"
    }

    var body: some View {
        ForEach(lines) { l in
            VStack(alignment: .leading, spacing: 4) {
                Text(l.materialName + (l.spec.map { " (\($0))" } ?? "")).foregroundStyle(Theme.text)
                HStack(spacing: 8) {
                    Text("\(Format.qty(l.quantity)) \(l.unit)").foregroundStyle(Theme.muted)
                    Spacer(minLength: 8)
                    TextField("Kaina, Eur", text: binding(l.id))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 110)
                    if showSum {
                        Text(sum(l)).font(.footnote).foregroundStyle(Theme.muted).frame(minWidth: 70, alignment: .trailing)
                    }
                }
            }
        }
    }
}

/// Kainos iš laukų: tuščia — `nil`; neteisinga — visa forma netinka (`nil` rezultatas).
func materialPrices(_ lines: [MaterialOrder.Line], _ prices: [String: String]) -> [(id: String, price: Double?)]? {
    var out: [(id: String, price: Double?)] = []
    for l in lines {
        switch MachineryRules.optionalNumber(prices[l.id] ?? "") {
        case let .success(value): out.append((id: l.id, price: value))
        case .failure: return nil
        }
    }
    return out
}

/// „Užsakyti — Nr. …": tiekėjas, žadėta data ir sutartos kainos (vadovas).
struct MaterialPlaceSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let order: MaterialOrder
    let catalog: MaterialsCatalog?
    let date: String
    let onDone: (String) -> Void

    @State private var supplierId = ""
    @State private var expectedDate = ""
    @State private var deliverTo = "SITE"
    @State private var prices: [String: String] = [:]
    @State private var note = ""
    @State private var saving = false
    @State private var error: String?
    @State private var ready = false

    private var suppliers: [MaterialSupplier] {
        (catalog?.suppliers ?? []).filter { ($0.active ?? true) || $0.id == order.supplierId }
    }

    private var total: Double {
        var sum = 0.0
        for l in order.lines {
            if let p = Rules.parseNumber(prices[l.id] ?? "") { sum += l.quantity * p }
        }
        return sum
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Tiekėjas, žadėta pristatymo data ir sutartos kainos. Sąskaitoje tiekėjas turi nurodyti objekto "
                        + "numerį ir pavadinimą.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    if let error { ErrorBanner(message: error) }
                }
                Section {
                    Picker("Tiekėjas", selection: $supplierId) {
                        Text("— tiekėjas —").tag("")
                        ForEach(suppliers) { s in
                            Text(s.name).tag(s.id)
                        }
                    }
                    MaterialOptionalDate(title: "Žadėta pristatymo data", value: $expectedDate, initial: date)
                    Picker("Pristatyti", selection: $deliverTo) {
                        Text(MaterialRules.deliverToLabel("SITE")).tag("SITE")
                        Text(MaterialRules.deliverToLabel("WAREHOUSE")).tag("WAREHOUSE")
                    }
                }
                Section {
                    MaterialPriceRows(lines: order.lines, prices: $prices, showSum: true)
                    HStack {
                        Text("Iš viso be PVM").fontWeight(.semibold)
                        Spacer(minLength: 8)
                        Text("\(MaterialRules.eur(total)) €").fontWeight(.semibold).monospacedDigit()
                    }
                }
                Section {
                    MaterialTextField(title: "Pastabos tiekėjui", text: $note)
                }
            }
            .disabled(saving)
            .navigationTitle("Užsakyti — Nr. \(order.no)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Užsakyti") { Task { await save() } }.disabled(saving)
                }
            }
            .onAppear(perform: prepare)
        }
        .interactiveDismissDisabled(saving)
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        supplierId = order.supplierId ?? ""
        expectedDate = String((order.expectedDate ?? "").prefix(10))
        deliverTo = order.deliverTo ?? "SITE"
        note = order.note ?? ""
        var map: [String: String] = [:]
        for l in order.lines {
            if let p = l.unitPrice { map[l.id] = Format.editable(p) }
        }
        prices = map
    }

    private func save() async {
        guard !saving else { return }
        guard let list = materialPrices(order.lines, prices) else {
            error = "Kaina — skaičius."
            return
        }
        if supplierId.isEmpty {
            error = "Pasirinkite tiekėją."
            return
        }
        saving = true
        error = nil
        let input = MaterialOrderPlaceInput(
            supplierId: supplierId, expectedDate: expectedDate.isEmpty ? nil : expectedDate, deliverTo: deliverTo,
            note: materialText(note),
            prices: list.map { MaterialOrderPlaceInput.Price(lineId: $0.id, unitPrice: $0.price) },
            version: order.version)
        do {
            try await app.api.run("POST", "/api/materials/orders/\(order.id)/place", body: input)
            onDone("Užsakyta.")
            dismiss()
        } catch {
            self.error = materialFailure(error, app)
        }
        saving = false
    }
}

/// „Tiekėjo pasiūlymas": kainos užsakymo eilutėms; keli pasiūlymai lyginami užsakyme.
struct MaterialQuoteSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let order: MaterialOrder
    let catalog: MaterialsCatalog?
    let date: String
    let onDone: (String) -> Void

    @State private var supplierId = ""
    @State private var receivedAt = ""
    @State private var validUntil = ""
    @State private var deliveryTerms = ""
    @State private var paymentTerms = ""
    @State private var prices: [String: String] = [:]
    @State private var saving = false
    @State private var error: String?

    private var suppliers: [MaterialSupplier] { (catalog?.suppliers ?? []).filter { $0.active ?? true } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Kainos be PVM; kelių tiekėjų pasiūlymai lyginami užsakyme.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    if let error { ErrorBanner(message: error) }
                }
                Section {
                    Picker("Tiekėjas", selection: $supplierId) {
                        Text("— tiekėjas —").tag("")
                        ForEach(suppliers) { s in
                            Text(s.name).tag(s.id)
                        }
                    }
                    MaterialOptionalDate(title: "Gautas", value: $receivedAt, initial: date)
                    MaterialOptionalDate(title: "Galioja iki", value: $validUntil, initial: date)
                }
                Section {
                    MaterialPriceRows(lines: order.lines, prices: $prices)
                }
                Section {
                    MaterialTextField(title: "Pristatymo sąlygos",
                                      placeholder: "su atvežimu / be pristatymo, 1 reisas 85 €", text: $deliveryTerms)
                    MaterialTextField(title: "Atsiskaitymas", placeholder: "per 15 kalendorinių dienų",
                                      text: $paymentTerms)
                }
            }
            .disabled(saving)
            .navigationTitle("Tiekėjo pasiūlymas — užsakymas Nr. \(order.no)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Įrašyti pasiūlymą") { Task { await save() } }.disabled(saving)
                }
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() async {
        guard !saving else { return }
        if supplierId.isEmpty {
            error = "Pasirinkite tiekėją."
            return
        }
        guard let list = materialPrices(order.lines, prices) else {
            error = "Kaina — skaičius."
            return
        }
        saving = true
        error = nil
        let input = MaterialQuoteInput(
            supplierId: supplierId, receivedAt: receivedAt.isEmpty ? nil : receivedAt,
            validUntil: validUntil.isEmpty ? nil : validUntil, deliveryTerms: materialText(deliveryTerms),
            paymentTerms: materialText(paymentTerms),
            lines: list.map { MaterialQuoteInput.Line(orderLineId: $0.id, unitPrice: $0.price) })
        do {
            try await app.api.run("POST", "/api/materials/orders/\(order.id)/quotes", body: input)
            onDone("Pasiūlymas įrašytas.")
            dismiss()
        } catch {
            self.error = materialFailure(error, app)
        }
        saving = false
    }
}

// MARK: - Pristatymas

struct MaterialDeliveryLineDraft: Identifiable {
    let id = UUID()
    var materialId = ""
    var quantity = ""
    var price = ""
    var orderLineId = ""
    var note: String?
}

struct MaterialDeliveryLineSection: View {
    @Binding var line: MaterialDeliveryLineDraft
    let materials: [MaterialItem]
    let siteIds: Set<String>
    let order: MaterialOrder?
    let canPrices: Bool
    let ivaz: Bool
    let onMaterial: (MaterialItem) -> Void
    let onRemove: () -> Void

    private var unit: String { materials.first(where: { $0.id == line.materialId })?.unit ?? "" }

    /// Pakeitus medžiagą nuoroda į užsakymo eilutę nebegalioja.
    private var material: Binding<String> {
        Binding(
            get: { line.materialId },
            set: { value in
                if value != line.materialId { line.orderLineId = "" }
                line.materialId = value
            })
    }

    var body: some View {
        Section {
            MaterialPickerLink(materials: materials, siteIds: siteIds, materialId: material, onCreated: onMaterial)
                .disabled(ivaz)
            HStack(spacing: 8) {
                TextField("Kiekis", text: $line.quantity).keyboardType(.decimalPad).disabled(ivaz)
                Text(unit).foregroundStyle(Theme.muted)
                priceField
            }
            if let order {
                Picker("Užsakymo eilutė", selection: $line.orderLineId) {
                    Text("— užsakymo eilutė —").tag("")
                    ForEach(order.lines) { ol in
                        Text("\(ol.materialName) · liko \(Format.qty(ol.remaining))").tag(ol.id)
                    }
                }
                .disabled(ivaz)
            }
            if !ivaz {
                Button(role: .destructive, action: onRemove) {
                    Label("Pašalinti eilutę", systemImage: "trash")
                }
            }
        }
    }

    /// Kainą įrašo tik turintis teisę; kitiems rodoma užsakymo kaina.
    @ViewBuilder
    private var priceField: some View {
        if canPrices {
            TextField("Kaina", text: $line.price)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
        } else if !line.price.isEmpty {
            Text("\(line.price) €").foregroundStyle(Theme.muted)
        }
    }
}

/// „Gauta į objektą" / „Pristatymas": važtaraštis — kas, kiek, iš kur; galima pagal užsakymą.
struct MaterialDeliverySheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let data: SiteMaterials
    let catalog: MaterialsCatalog?
    let delivery: MaterialDelivery?
    /// „Gauta pagal užsakymą": naujas pristatymas su eilutėmis iš šio užsakymo.
    let initialOrder: MaterialOrder?
    let date: String
    let onMaterial: (MaterialItem) -> Void
    let onDone: (String) -> Void

    @State private var day = ""
    @State private var source = "SUPPLIER"
    @State private var supplierId = ""
    @State private var orderId = ""
    @State private var docNo = ""
    @State private var invoiceNo = ""
    @State private var note = ""
    @State private var lines = [MaterialDeliveryLineDraft()]
    @State private var saving = false
    @State private var error: String?
    @State private var ready = false

    private var ivaz: Bool { delivery?.ivaz ?? false }
    private var canPrices: Bool { app.me?.can(.materialsPrices) ?? false }
    private var materials: [MaterialItem] { catalog?.materials ?? [] }
    private var suppliers: [MaterialSupplier] {
        (catalog?.suppliers ?? []).filter { ($0.active ?? true) || $0.id == supplierId }
    }

    /// Užsakymai, pagal kuriuos galima gauti (poreikis / užsakyta) ir jau pasirinktas.
    private var orders: [MaterialOrder] {
        data.orders.filter { $0.status == "REQUESTED" || $0.status == "ORDERED" || $0.id == orderId }
    }

    private var order: MaterialOrder? { orders.first(where: { $0.id == orderId }) }

    private var title: String {
        if delivery == nil { return "Gauta į objektą" }
        return ivaz ? "Pristatymas (i.VAZ)" : "Pristatymas"
    }

    private var orderChoice: Binding<String> {
        Binding(get: { orderId }, set: { pickOrder($0) })
    }

    private func orderLabel(_ o: MaterialOrder) -> String {
        "Nr. \(o.no) · \(o.supplierName ?? "be tiekėjo") · \(o.lines.count) eil."
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Važtaraštis: kas, kiek, iš kur. Kaina — jei žinoma (iš užsakymo arba sąskaitos); pagal ją "
                        + "skaičiuojama nurašymo vertė.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    if ivaz {
                        NoticeText(text: "Sudaryta iš i.VAZ važtaraščių — keičiamos tik kainos ir pastabos.")
                    }
                    if let error { ErrorBanner(message: error) }
                }
                headSection
                ForEach($lines) { $line in
                    MaterialDeliveryLineSection(line: $line, materials: materials, siteIds: materialSiteIds(data),
                                                order: order, canPrices: canPrices, ivaz: ivaz,
                                                onMaterial: onMaterial) {
                        remove(line.id)
                    }
                }
                if !ivaz {
                    Section {
                        Button {
                            lines.append(MaterialDeliveryLineDraft())
                        } label: {
                            Label("Eilutė", systemImage: "plus")
                        }
                    }
                }
                Section {
                    MaterialTextField(title: "Važtaraščio Nr.", text: $docNo).disabled(ivaz)
                    MaterialTextField(title: "Sąskaitos Nr.", text: $invoiceNo)
                    MaterialTextField(title: "Pastaba", text: $note)
                }
            }
            .disabled(saving)
            .navigationTitle(title)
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

    private var headSection: some View {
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
            Picker("Pagal užsakymą", selection: orderChoice) {
                Text("— be užsakymo —").tag("")
                ForEach(orders) { o in
                    Text(orderLabel(o)).tag(o.id)
                }
            }
        }
        .disabled(ivaz)
    }

    private func remove(_ id: UUID) {
        lines.removeAll { $0.id == id }
    }

    private func drafts(from o: MaterialOrder) -> [MaterialDeliveryLineDraft] {
        var list: [MaterialDeliveryLineDraft] = []
        for l in MaterialRules.openLines(o) {
            var d = MaterialDeliveryLineDraft()
            d.materialId = l.materialId
            d.quantity = Format.editable(l.remaining)
            if let p = l.unitPrice { d.price = Format.editable(p) }
            d.orderLineId = l.id
            list.append(d)
        }
        return list
    }

    /// Pasirinkus užsakymą — eilutės iš jo (likęs kiekis, sutarta kaina).
    private func pickOrder(_ id: String) {
        orderId = id
        guard let o = data.orders.first(where: { $0.id == id }) else {
            // Be užsakymo — nuorodos į jo eilutes nebegalioja.
            for i in lines.indices { lines[i].orderLineId = "" }
            return
        }
        if let s = o.supplierId { supplierId = s }
        lines = drafts(from: o)
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        day = date
        if let d = delivery {
            day = String(d.date.prefix(10))
            source = d.source
            supplierId = d.supplierId ?? ""
            orderId = d.orderId ?? ""
            docNo = d.docNo ?? ""
            invoiceNo = d.invoiceNo ?? ""
            note = d.note ?? ""
            var list: [MaterialDeliveryLineDraft] = []
            for l in d.lines {
                var draft = MaterialDeliveryLineDraft()
                draft.materialId = l.materialId
                draft.quantity = Format.editable(l.quantity)
                if let p = l.unitPrice { draft.price = Format.editable(p) }
                draft.orderLineId = l.orderLineId ?? ""
                draft.note = l.note
                list.append(draft)
            }
            lines = list
        } else if let o = initialOrder {
            orderId = o.id
            supplierId = o.supplierId ?? ""
            lines = drafts(from: o)
        }
    }

    private func save() async {
        guard !saving else { return }
        let invalid = "Kiekvienai eilutei — medžiaga ir kiekis didesnis už nulį; kaina — skaičius."
        var body: [MaterialDeliveryInput.Line] = []
        for l in lines {
            let qText = l.quantity.trimmingCharacters(in: .whitespaces)
            if l.materialId.isEmpty && qText.isEmpty { continue }
            guard !l.materialId.isEmpty, let q = Rules.parseNumber(qText), q > 0 else {
                error = invalid
                return
            }
            var price: Double?
            switch MachineryRules.optionalNumber(l.price) {
            case let .success(value): price = value
            case .failure:
                error = invalid
                return
            }
            body.append(MaterialDeliveryInput.Line(
                materialId: l.materialId, quantity: Rules.round4(q), unitPrice: price,
                orderLineId: l.orderLineId.isEmpty ? nil : l.orderLineId, note: l.note))
        }
        if body.isEmpty {
            error = "Įrašykite bent vieną eilutę."
            return
        }
        saving = true
        error = nil
        let input = MaterialDeliveryInput(
            siteId: data.siteId, date: day, source: source,
            supplierId: source == "SUPPLIER" && !supplierId.isEmpty ? supplierId : nil,
            orderId: orderId.isEmpty ? nil : orderId, docNo: materialText(docNo), invoiceNo: materialText(invoiceNo),
            note: materialText(note), lines: body, version: delivery?.version)
        do {
            if let delivery {
                try await app.api.run("PUT", "/api/materials/deliveries/\(delivery.id)", body: input)
            } else {
                try await app.api.run("POST", "/api/materials/deliveries", body: input)
            }
            onDone("Pristatymas išsaugotas.")
            dismiss()
        } catch {
            self.error = materialFailure(error, app)
        }
        saving = false
    }
}

// MARK: - Kiekis pagal sąmatą

/// „Pagal sąmatą": iš kurių sąmatos eilučių susideda medžiagos kiekis. Vadovas taiso, kiti — tik mato.
struct MaterialPlanSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let data: SiteMaterials
    let catalog: MaterialsCatalog?
    /// `nil` — nauja eilutė bet kuriai medžiagai.
    let materialId: String?
    let onMaterial: (MaterialItem) -> Void
    let onDone: (String) -> Void

    @State private var editing = false
    @State private var row: MaterialPlanRow?
    @State private var pickedId = ""
    @State private var unit = ""
    @State private var workId = ""
    @State private var quantity = ""
    @State private var note = ""
    @State private var saving = false
    @State private var error: String?
    @State private var ready = false

    private var manager: Bool { app.me?.isManager ?? false }
    private var materials: [MaterialItem] { catalog?.materials ?? [] }
    private var rows: [MaterialPlanRow] { data.plan.filter { $0.materialId == materialId } }
    private var title: String {
        if let m = materials.first(where: { $0.id == materialId }) { return m.name }
        return rows.first?.materialName ?? "Kiekis pagal sąmatą"
    }

    private func unitOf(_ id: String) -> String { materials.first(where: { $0.id == id })?.unit ?? "" }
    private var shownUnit: String { unit.isEmpty ? unitOf(pickedId) : unit }
    private var total: Double {
        var sum = 0.0
        for p in rows { sum += p.quantity }
        return (sum * 1000).rounded() / 1000
    }

    /// Vienetas — koks rodytas pasirenkant: katalogui pasikeitus fone, serveris atmeta (409).
    private var picked: Binding<String> {
        Binding(get: { pickedId }, set: { value in
            pickedId = value
            unit = unitOf(value)
        })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Kiekis pagal sutartinę sąmatą — palyginimui su gautu ir sunaudotu. Likučių, pirkimų ir "
                        + "nurašymų nekeičia.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    if let error { ErrorBanner(message: error) }
                }
                if !rows.isEmpty { rowsSection }
                if manager && editing { editSection }
                if manager && !editing {
                    Section {
                        Button {
                            start(nil)
                        } label: {
                            Label("Pridėti darbui", systemImage: "plus")
                        }
                    }
                }
            }
            .disabled(saving)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(editing ? "Atšaukti" : "Uždaryti") { cancel() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if manager && editing {
                        Button("Išsaugoti") { Task { await save(remove: false) } }.disabled(saving)
                    }
                }
            }
            .onAppear(perform: prepare)
        }
        .interactiveDismissDisabled(saving)
    }

    private func section(of p: MaterialPlanRow) -> String {
        guard let id = p.estimateLineId else { return "" }
        return data.works.first(where: { $0.id == id })?.section ?? ""
    }

    private func source(of p: MaterialPlanRow) -> String {
        var parts: [String] = []
        if let n = p.note, !n.isEmpty { parts.append(n) }
        if !(p.imported ?? false), let who = p.updatedBy, !who.isEmpty { parts.append("įrašė \(who)") }
        return parts.joined(separator: " · ")
    }

    private var rowsSection: some View {
        Section {
            ForEach(rows) { p in
                planRow(p)
            }
            HStack {
                Text("Iš viso").fontWeight(.semibold)
                Spacer(minLength: 8)
                Text("\(Format.qty(total)) \(rows.first?.unit ?? "")").fontWeight(.semibold).monospacedDigit()
            }
        }
    }

    private func planRow(_ p: MaterialPlanRow) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .top) {
                Text(p.work ?? "—").foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                Text("\(Format.qty(p.quantity)) \(p.unit)").monospacedDigit().foregroundStyle(Theme.text)
            }
            if !section(of: p).isEmpty {
                Text(section(of: p)).font(.caption).foregroundStyle(Theme.muted)
            }
            if !source(of: p).isEmpty {
                Text(source(of: p)).font(.caption).foregroundStyle(Theme.muted)
            }
            if manager {
                Button("Keisti") { start(p) }
                    .buttonStyle(PillButtonStyle())
                    .disabled(saving)
            }
        }
    }

    private var editSection: some View {
        Section {
            if materialId == nil {
                MaterialPickerLink(materials: materials, siteIds: materialSiteIds(data), materialId: picked,
                                   onCreated: onMaterial)
            }
            Picker("Sąmatos darbas", selection: $workId) {
                Text("— darbas (neprivaloma) —").tag("")
                ForEach(data.works) { w in
                    Text(MaterialRules.workLabel(w)).tag(w.id)
                }
            }
            HStack {
                Text("Kiekis" + (shownUnit.isEmpty ? "" : ", \(shownUnit)"))
                Spacer(minLength: 8)
                TextField("0", text: $quantity)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120)
            }
            MaterialTextField(title: "Iš ko gauta", placeholder: "pvz. 2639 m2 × 0,2", text: $note)
            if row != nil {
                Button("Pašalinti", role: .destructive) { Task { await save(remove: true) } }
            }
        }
    }

    private func start(_ p: MaterialPlanRow?) {
        error = nil
        row = p
        workId = p?.estimateLineId ?? ""
        quantity = p.map { Format.editable($0.quantity) } ?? ""
        note = p?.note ?? ""
        editing = true
    }

    private func cancel() {
        if editing && materialId != nil {
            editing = false
            error = nil
        } else {
            dismiss()
        }
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        if let materialId {
            pickedId = materialId
            unit = unitOf(materialId)
        } else {
            editing = true
        }
    }

    private func save(remove: Bool) async {
        guard !saving else { return }
        let parsed: Double? = remove ? 0 : Rules.parseNumber(quantity)
        guard !pickedId.isEmpty, let q = parsed, remove || q >= 0.001 else {
            error = "Pasirinkite medžiagą ir įrašykite kiekį."
            return
        }
        let text = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        saving = true
        error = nil
        let input = MaterialPlanLineInput(
            id: row?.id, version: row?.version, siteId: data.siteId, materialId: pickedId, quantity: q,
            estimateLineId: workId.isEmpty ? nil : workId, note: text.isEmpty ? nil : text, unit: unit)
        do {
            try await app.api.run("PUT", "/api/materials/plan", body: input)
            onDone(remove ? "Kiekis pagal sąmatą pašalintas." : "Kiekis pagal sąmatą išsaugotas.")
            dismiss()
        } catch {
            self.error = materialFailure(error, app)
        }
        saving = false
    }
}

// MARK: - Nurašymas

/// Nurašymo kortelė: DV pateikia, PV patvirtina su pagrindu, apskaita nurašo.
struct MaterialWriteOffSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let id: String
    let onChanged: (String) -> Void

    @State private var card: MaterialWriteOffCard?
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?
    @State private var actId = ""
    @State private var basis = ""
    @State private var note = ""
    @State private var showUsages = false
    @State private var confirmRemove = false

    private var manager: Bool { app.me?.isManager ?? false }
    private var canBook: Bool { app.me?.can(.materialsWriteoffBook) ?? false }
    private var admin: Bool { app.me?.isAdmin ?? false }

    private var title: String {
        guard let w = card?.writeOff else { return "Nurašymas" }
        return "Nurašymas Nr. \(w.no) · \(w.siteCode ?? "") · \(w.month)"
    }

    var body: some View {
        NavigationStack {
            Form {
                if let notice {
                    Section { NoticeText(text: notice) }
                }
                if let error {
                    Section { ErrorBanner(message: error) }
                }
                if let card {
                    content(card)
                } else if error == nil {
                    Section { ProgressView().frame(maxWidth: .infinity) }
                }
            }
            .disabled(busy)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() }.disabled(busy) }
            }
            .task { await load() }
        }
        .interactiveDismissDisabled(busy)
    }

    @ViewBuilder
    private func content(_ card: MaterialWriteOffCard) -> some View {
        let w = card.writeOff
        Section {
            HStack {
                ModuleBadge(text: MaterialRules.writeOffStatusLabel(w.status), color: Theme.primary)
                Spacer(minLength: 0)
            }
            Text("\(w.siteName ?? ""). Medžiagos nurašomos, kai užaktuojami darbai, kuriems jos sunaudotos; pagrindas — "
                + "faktinis sunaudojimas (MNP 1.2).")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        linesSection(w)
        signaturesSection(w)
        if w.status == "SUBMITTED" && manager {
            basisSection(card)
        }
        actionsSection(w)
        usagesSection(card)
    }

    private func lineMeta(_ l: MaterialWriteOff.Line) -> String {
        var parts: [String] = []
        if let c = l.code, !c.isEmpty { parts.append("Kodas \(c)") }
        if let s = l.scrapped, s > 0 { parts.append("Iš jų brokas \(Format.qty(s))") }
        if let p = l.avgPrice { parts.append("Vid. kaina \(MaterialRules.eur(p))") }
        if let v = l.value { parts.append("Suma, Eur \(MaterialRules.eur(v))") }
        return parts.joined(separator: " · ")
    }

    private func lineRow(_ l: MaterialWriteOff.Line) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .top) {
                Text(l.name).foregroundStyle(Theme.text)
                Spacer(minLength: 8)
                Text("\(Format.qty(l.quantity)) \(l.unit)").monospacedDigit().foregroundStyle(Theme.text)
            }
            if !lineMeta(l).isEmpty {
                Text(lineMeta(l)).font(.caption).foregroundStyle(Theme.muted)
            }
            if let works = l.works, !works.isEmpty {
                Text(works.joined(separator: "; ")).font(.caption).foregroundStyle(Theme.muted)
            }
        }
    }

    private func linesSection(_ w: MaterialWriteOff) -> some View {
        Section {
            ForEach(w.lines ?? []) { l in
                lineRow(l)
            }
            HStack {
                Text("Iš viso (\(w.usages ?? 0) įr.)").fontWeight(.semibold)
                Spacer(minLength: 8)
                if let total = w.total {
                    Text("\(MaterialRules.eur(total)) €").fontWeight(.semibold).monospacedDigit()
                }
            }
            Text((w.pricesFixed ?? false)
                ? "Vidutinės kainos užfiksuotos PV patvirtinimo metu — vėlesni pristatymai sumos nekeičia."
                : "Vidutinė pirkimo kaina — dabartinė; užfiksuojama, kai PV patvirtina.")
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
    }

    private func signRow(_ title: String, _ s: MaterialSignature?) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundStyle(Theme.muted)
            Spacer(minLength: 8)
            Text(MaterialRules.signature(s)).foregroundStyle(Theme.text).multilineTextAlignment(.trailing)
        }
        .font(.footnote)
    }

    private func basisText(_ w: MaterialWriteOff) -> String {
        var parts: [String] = []
        if let n = w.actNumber { parts.append("Aktas Nr. \(n)") }
        if w.status != "SUBMITTED", let b = w.basis, !b.isEmpty { parts.append(b) }
        return parts.joined(separator: " · ")
    }

    private func signaturesSection(_ w: MaterialWriteOff) -> some View {
        Section {
            signRow("DV patvirtino faktą", w.dvConfirmed)
            signRow("PV patvirtino ir inicijavo", w.pvConfirmed)
            signRow("Apskaita nurašė", w.booked)
            if !basisText(w).isEmpty {
                Text("Sunaudojimo pagrindas: " + basisText(w)).font(.footnote).foregroundStyle(Theme.text)
            }
            if let n = w.note, !n.isEmpty {
                Text(n).font(.footnote).foregroundStyle(Theme.text)
            }
        }
    }

    private func actLabel(_ a: MaterialWriteOffCard.Act) -> String {
        "Aktas Nr. \(a.number) · \(a.month) · \(a.status)"
    }

    private func basisSection(_ card: MaterialWriteOffCard) -> some View {
        Section {
            Picker("Užaktuoti darbai (aktas)", selection: $actId) {
                Text("— aktas nenurodytas —").tag("")
                ForEach(card.acts) { a in
                    Text(actLabel(a)).tag(a.id)
                }
            }
            MaterialTextField(title: "Darbų etapas / pagrindas tekstu", placeholder: "Pagrindo sluoksnis, 1 etapas",
                              text: $basis)
        }
    }

    private func canReturn(_ w: MaterialWriteOff) -> Bool {
        if w.status == "SUBMITTED" || w.status == "APPROVED" { return manager }
        return w.status == "BOOKED" && admin
    }

    @ViewBuilder
    private func actionsSection(_ w: MaterialWriteOff) -> some View {
        let version = w.version ?? 0
        Section {
            MaterialTextField(title: "Pastaba žingsniui", text: $note)
            if w.status == "DRAFT" {
                Button("Patvirtinti faktą ir pateikti (DV)") {
                    step(MaterialWriteOffTransitionInput(action: "SUBMIT", version: version, note: materialText(note)),
                         "Pateikta projektų vadovui.")
                }
                if (w.pending ?? 0) > 0 {
                    Button("Papildyti (\(w.pending ?? 0) naujų įr.)") { Task { await refresh() } }
                }
                Button("Pašalinti juodraštį", role: .destructive) { confirmRemove = true }
                    .confirmationDialog("Pašalinti juodraštį?", isPresented: $confirmRemove,
                                        titleVisibility: .visible) {
                        Button("Pašalinti", role: .destructive) { Task { await remove() } }
                        Button("Atšaukti", role: .cancel) {}
                    }
            }
            if w.status == "SUBMITTED" && manager {
                Button("Patvirtinti ir inicijuoti nurašymą (PV)") {
                    step(MaterialWriteOffTransitionInput(
                        approveVersion: version, note: materialText(note), actId: actId.isEmpty ? nil : actId,
                        basis: materialText(basis)), "Nurašymas patvirtintas — informacija apskaitai.")
                }
            }
            if w.status == "APPROVED" && canBook {
                Button("Nurašyta apskaitoje (A/S)") {
                    step(MaterialWriteOffTransitionInput(action: "BOOK", version: version, note: materialText(note)),
                         "Pažymėta: nurašyta apskaitoje.")
                }
            }
            if canReturn(w) {
                Button("Grąžinti į juodraštį") {
                    step(MaterialWriteOffTransitionInput(action: "RETURN", version: version, note: materialText(note)),
                         "Grąžinta į juodraštį.")
                }
            }
        }
    }

    private func usageText(_ u: MaterialUsage) -> String {
        var parts: [String] = [String(u.date.prefix(10)), MaterialRules.usageKindLabel(u.kind)]
        if let w = u.work, !w.isEmpty { parts.append(w) }
        if let who = u.recordedBy, !who.isEmpty { parts.append(who) }
        return parts.joined(separator: " · ")
    }

    private func usagesSection(_ card: MaterialWriteOffCard) -> some View {
        Section {
            Button(showUsages ? "Slėpti įrašus" : "Rodyti įrašus") { showUsages.toggle() }
            if showUsages {
                ForEach(card.usages) { u in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .top) {
                            Text(u.materialName).foregroundStyle(Theme.text)
                            Spacer(minLength: 8)
                            Text("\(Format.qty(u.quantity)) \(u.unit)").monospacedDigit().foregroundStyle(Theme.text)
                        }
                        Text(usageText(u)).font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
        }
    }

    // MARK: Veiksmai

    private func apply(_ c: MaterialWriteOffCard) {
        card = c
        actId = c.writeOff.actId ?? ""
        basis = c.writeOff.basis ?? ""
    }

    private func load() async {
        do {
            let c: MaterialWriteOffCard = try await app.api.get("/api/materials/writeoffs/\(id)")
            apply(c)
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
    }

    private func step(_ input: MaterialWriteOffTransitionInput, _ text: String) {
        Task {
            await run(text) {
                try await app.api.run("POST", "/api/materials/writeoffs/\(id)/transition", body: input)
            }
        }
    }

    private func refresh() async {
        await run("Juodraštis papildytas.") {
            try await app.api.run("POST", "/api/materials/writeoffs/\(id)/refresh")
        }
    }

    private func run(_ text: String, _ work: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        error = nil
        notice = nil
        do {
            try await work()
            notice = text
            note = ""
            onChanged(text)
        } catch {
            self.error = materialFailure(error, app)
        }
        // Ir po klaidos (409) rodoma naujausia kortelė.
        let failure = error
        await load()
        if let failure { error = failure }
        busy = false
    }

    private func remove() async {
        guard !busy else { return }
        busy = true
        error = nil
        do {
            try await app.api.run("DELETE", "/api/materials/writeoffs/\(id)")
            onChanged("Juodraštis pašalintas.")
            dismiss()
        } catch {
            self.error = materialFailure(error, app)
        }
        busy = false
    }
}
