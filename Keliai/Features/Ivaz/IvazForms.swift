import KeliaiKit
import PhotosUI
import SwiftUI

// MARK: - Nuotraukos

/// Važtaraščio nuotrauka iš API (su sesija); miniatiūros laikomos atmintyje.
struct IvazPhotoView: View {
    @Environment(AppModel.self) private var app
    let photoId: String
    /// `t` — miniatiūra, `full` — visa.
    var size = "t"
    var fit = false

    @State private var image: UIImage?
    @State private var failed = false

    private static let cache = NSCache<NSString, UIImage>()

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: fit ? .fit : .fill)
            } else if failed {
                Image(systemName: "photo").foregroundStyle(Theme.muted)
            } else {
                ProgressView()
            }
        }
        .task(id: "\(photoId)|\(size)") { await load() }
    }

    private func load() async {
        let key = "\(app.server.host)|ivaz|\(photoId)|\(size)" as NSString
        if let cached = Self.cache.object(forKey: key) {
            image = cached
            return
        }
        do {
            let request = app.api.request("GET", "/api/ivaz/photos/\(photoId)", query: ["size": size])
            let data = try await app.api.perform(request)
            if let loaded = UIImage(data: data) {
                Self.cache.setObject(loaded, forKey: key)
                image = loaded
            } else {
                failed = true
            }
        } catch {
            failed = true
        }
    }
}

private struct IvazPhotoRef: Identifiable {
    let id: String
}

/// Visa nuotrauka per visą ekraną.
private struct IvazPhotoViewer: View {
    let photoId: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            IvazPhotoView(photoId: photoId, size: "full", fit: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() } }
                }
        }
    }
}

// MARK: - Vietinis važtaraštis

private struct IvazLocalLine: Identifiable {
    let id = UUID()
    var materialId = ""
    var quantity = ""
    /// Vienetas, kurį matė žmogus (pasikeitęs kataloge → 409).
    var unit = ""
}

private struct IvazLocalLineSection: View {
    @Binding var line: IvazLocalLine
    let materials: [MaterialItem]
    let canRemove: Bool
    let onRemove: () -> Void

    private func unitOf(_ id: String) -> String { materials.first(where: { $0.id == id })?.unit ?? "" }

    private var material: Binding<String> {
        Binding(
            get: { line.materialId },
            set: { value in
                line.materialId = value
                line.unit = unitOf(value)
            })
    }

    var body: some View {
        Section {
            MaterialPickerLink(materials: materials, siteIds: [], materialId: material, allowNew: false,
                               onCreated: { _ in })
            HStack(spacing: 8) {
                TextField("Kiekis", text: $line.quantity).keyboardType(.decimalPad)
                Text(line.unit).foregroundStyle(Theme.muted)
            }
            Button(role: .destructive, action: onRemove) {
                Label("Pašalinti eilutę", systemImage: "trash")
            }
            .disabled(!canRemove)
        }
    }
}

/// „Vietinis važtaraštis" (v81): popierinis važtaraštis, kurio nėra VMI i.VAZ; su nuotraukomis.
struct IvazLocalSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let initialId: String?
    let openSites: [IvazSiteOption]
    /// Kažkas įrašyta — sąrašas už lakšto perkraunamas (tekstas — pranešimui).
    let onChanged: (String) -> Void

    @State private var id: String?
    @State private var doc: IvazLocalDoc?
    @State private var catalog: MaterialsCatalog?
    @State private var loaded = false
    @State private var loadError: String?
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?

    @State private var day = LocalDate.today().description
    @State private var time = ""
    @State private var docNo = ""
    @State private var supplierText = ""
    @State private var supplierCode = ""
    @State private var siteId = ""
    @State private var lines = [IvazLocalLine()]
    @State private var more = false
    @State private var unloadAddress = ""
    @State private var loadAddress = ""
    @State private var carrierName = ""
    @State private var vehicle = ""
    @State private var driver = ""
    @State private var note = ""
    /// Versija — atidarymo metu: jei kitas pakeitė, serveris atsakys 409.
    @State private var version: Int?

    @State private var picked: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var viewing: IvazPhotoRef?
    @State private var removing: IvazPhotoRef?
    @State private var confirmDelete = false

    private var readOnly: Bool { doc.map { !$0.canEdit } ?? false }
    /// Užrakintame mėnesyje negalima keisti tik priskirto (jo kiekiai jau pristatyme).
    private var locked: Bool { doc.map { $0.locked && $0.status == "ASSIGNED" } ?? false }
    private var frozen: Bool { readOnly || locked }
    private var free: Int { IvazLocalRules.photosMax - (doc?.photos.count ?? 0) }

    private var materials: [MaterialItem] {
        var list = (catalog?.materials ?? []).filter { m in
            (m.active ?? true) || (doc?.lines.contains(where: { $0.materialId == m.id }) ?? false)
        }
        for l in doc?.lines ?? [] where !list.contains(where: { $0.id == l.materialId }) {
            list.append(MaterialItem(id: l.materialId, name: l.materialName, unit: l.unit))
        }
        return list
    }

    /// Sąraše — aktyvūs (ir šio važtaraščio); atpažįstami — visi, kaip serveryje.
    private var suppliers: [MaterialSupplier] {
        (catalog?.suppliers ?? []).filter { ($0.active ?? true) || $0.id == doc?.supplier.id }
    }

    private var match: IvazSupplierMatch {
        IvazLocalRules.supplier(text: supplierText, code: supplierCode, suppliers: catalog?.suppliers ?? [],
                                current: doc?.supplier.id)
    }

    private var supplierHits: [MaterialSupplier] {
        let q = supplierText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty, match.hint != nil else { return [] }
        let found = suppliers.filter { s in
            IvazLocalRules.supplierLabel(name: s.name, code: s.code).lowercased().contains(q)
        }
        return Array(found.prefix(6))
    }

    private var sites: [IvazSiteOption] {
        guard let s = doc?.site, !openSites.contains(where: { $0.id == s.id }) else { return openSites }
        return [IvazSiteOption(id: s.id, code: s.code, name: s.name, mine: false)] + openSites
    }

    var body: some View {
        NavigationStack {
            Form {
                if let loadError {
                    Section { ErrorBanner(message: loadError) { Task { await start() } } }
                } else if !loaded {
                    Section { ProgressView().frame(maxWidth: .infinity) }
                } else {
                    form
                }
            }
            .disabled(busy)
            .navigationTitle(id == nil ? "Naujas vietinis važtaraštis" : "Vietinis važtaraštis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(doc == nil ? "Atšaukti" : "Uždaryti") { dismiss() }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if loaded && !frozen {
                        Button(doc == nil ? "Įrašyti" : "Išsaugoti") { Task { await save() } }.disabled(busy)
                    }
                }
            }
            .task { await start() }
        }
        .interactiveDismissDisabled(busy)
        .onChange(of: picked) { _, items in
            if !items.isEmpty { Task { await upload(items) } }
        }
        .fullScreenCover(isPresented: $camera) {
            JournalCamera { image in
                if let data = JournalImage.shrink(image) {
                    Task { await send([data]) }
                }
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $viewing) { ref in
            IvazPhotoViewer(photoId: ref.id)
        }
        .confirmationDialog("Pašalinti nuotrauką?", isPresented: removingShown, titleVisibility: .visible,
                            presenting: removing) { ref in
            Button("Pašalinti", role: .destructive) { Task { await removePhoto(ref.id) } }
            Button("Atšaukti", role: .cancel) {}
        }
        .confirmationDialog("Ištrinti vietinį važtaraštį Nr. \(doc?.docNo ?? "")?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Ištrinti", role: .destructive) { Task { await remove() } }
            Button("Atšaukti", role: .cancel) {}
        }
    }

    private var removingShown: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }

    // MARK: Forma

    @ViewBuilder
    private var form: some View {
        notices
        headSection
        supplierSection
        siteSection
        ForEach($lines) { $line in
            IvazLocalLineSection(line: $line, materials: materials, canRemove: lines.count > 1) {
                lines.removeAll { $0.id == line.id }
            }
            .disabled(frozen)
        }
        if !frozen {
            Section {
                Button {
                    lines.append(IvazLocalLine())
                } label: {
                    Label("Pridėti eilutę", systemImage: "plus")
                }
                .disabled(lines.count >= IvazLocalRules.linesMax)
            }
        }
        moreSection
        if let doc {
            photosSection(doc)
        } else {
            Section {
                Text("Nuotrauką galėsite pridėti iškart po išsaugojimo.").font(.footnote).foregroundStyle(Theme.muted)
            }
        }
        if let doc, doc.canEdit {
            Section {
                Button("Ištrinti", role: .destructive) { confirmDelete = true }.disabled(locked)
            }
        }
    }

    @ViewBuilder
    private var notices: some View {
        if error != nil || notice != nil || doc?.twin != nil || locked || readOnly || (doc?.locked ?? false) {
            Section {
                if let error { ErrorBanner(message: error) }
                if error == nil, let notice { NoticeText(text: notice) }
                if let twin = doc?.twin, !twin.isEmpty { NoticeText(text: twin) }
                if locked {
                    NoticeText(text: "Mėnuo užrakintas — priskirto važtaraščio keisti ir trinti negalima.")
                }
                if (doc?.locked ?? false) && !locked && !readOnly {
                    NoticeText(text: "Mėnuo užrakintas — objektui priskirti negalima (taisyti ar ištrinti galima).")
                }
                if readOnly && !locked {
                    NoticeText(text: "Peržiūra — keisti gali tik įvedęs žmogus arba vadovas.")
                }
            }
        }
    }

    private var headSection: some View {
        Section {
            ModuleDateField(title: "Data", value: $day)
            HStack {
                Text("Laikas (nebūtina)")
                Spacer(minLength: 8)
                TextField("HH:MM", text: $time)
                    .keyboardType(.numbersAndPunctuation)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 100)
            }
            MaterialTextField(title: "Važtaraščio Nr.", text: $docNo)
        }
        .disabled(frozen)
    }

    private var supplierSection: some View {
        Section {
            MaterialTextField(title: "Tiekėjas", placeholder: "Pradėkite rašyti pavadinimą", text: $supplierText)
            ForEach(supplierHits) { s in
                Button(IvazLocalRules.supplierLabel(name: s.name, code: s.code)) {
                    supplierText = IvazLocalRules.supplierLabel(name: s.name, code: s.code)
                    supplierCode = ""
                }
                .font(.footnote)
            }
            if let hint = match.hint {
                MaterialTextField(title: "Įmonės kodas (nebūtina)", text: $supplierCode)
                Text(hint).font(.caption).foregroundStyle(match.warn ? Theme.warning : Theme.muted)
            }
        }
        .disabled(frozen)
    }

    private var siteSection: some View {
        Section {
            Picker("Objektas (nebūtina)", selection: $siteId) {
                Text("—").tag("")
                ForEach(sites) { s in
                    Text(s.label).tag(s.id)
                }
            }
            if siteId.isEmpty {
                Text("Be objekto — važtaraštis liks „Nauji“.").font(.caption).foregroundStyle(Theme.muted)
            }
        }
        .disabled(frozen)
    }

    private var moreSection: some View {
        Section {
            DisclosureGroup("Daugiau", isExpanded: $more) {
                MaterialTextField(title: "Iškrovimo vieta", text: $unloadAddress)
                MaterialTextField(title: "Pakrovimo vieta", text: $loadAddress)
                MaterialTextField(title: "Vežėjas", text: $carrierName)
                MaterialTextField(title: "Automobilis", text: $vehicle)
                MaterialTextField(title: "Vairuotojas", text: $driver)
                MaterialTextField(title: "Pastaba", text: $note)
            }
        }
        .disabled(frozen)
    }

    private func photoCell(_ p: IvazLocalDoc.Photo, _ canEdit: Bool) -> some View {
        ZStack(alignment: .topTrailing) {
            Button {
                viewing = IvazPhotoRef(id: p.id)
            } label: {
                IvazPhotoView(photoId: p.id)
                    .frame(width: 84, height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            if canEdit {
                Button {
                    removing = IvazPhotoRef(id: p.id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.white, Color.black.opacity(0.6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pašalinti nuotrauką")
            }
        }
    }

    private func photosSection(_ doc: IvazLocalDoc) -> some View {
        Section {
            if !doc.photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(doc.photos) { p in
                            photoCell(p, doc.canEdit)
                        }
                    }
                }
            }
            if doc.canEdit && free > 0 {
                if JournalCamera.available {
                    Button {
                        camera = true
                    } label: {
                        Label("Nufotografuoti", systemImage: "camera")
                    }
                }
                PhotosPicker(selection: $picked, maxSelectionCount: max(1, free), matching: .images) {
                    Label("Iš galerijos", systemImage: "photo.on.rectangle")
                }
            }
        } header: {
            Text("Nuotraukos (\(doc.photos.count))")
        }
    }

    // MARK: Duomenys

    private func fill(_ d: IvazLocalDoc) {
        doc = d
        id = d.id
        version = d.version
        day = String(d.date.prefix(10))
        time = d.time ?? ""
        docNo = d.docNo
        supplierText = IvazLocalRules.supplierLabel(name: d.supplier.name, code: d.supplier.code)
        supplierCode = ""
        siteId = d.site?.id ?? ""
        var list: [IvazLocalLine] = []
        for l in d.lines {
            var line = IvazLocalLine()
            line.materialId = l.materialId
            line.quantity = Format.editable(l.quantity)
            line.unit = l.unit
            list.append(line)
        }
        lines = list.isEmpty ? [IvazLocalLine()] : list
        unloadAddress = d.unloadAddress ?? ""
        loadAddress = d.loadAddress ?? ""
        carrierName = d.carrierName ?? ""
        vehicle = d.vehicle ?? ""
        driver = d.driver ?? ""
        note = d.note ?? ""
        let filled = [unloadAddress, loadAddress, carrierName, vehicle, driver, note].contains { !$0.isEmpty }
        if filled { more = true }
    }

    private func start() async {
        guard !loaded else { return }
        loadError = nil
        do {
            let c: MaterialsCatalog = try await app.api.get("/api/materials/catalog")
            catalog = c
            if let initialId {
                let d: IvazLocalDoc = try await app.api.get("/api/ivaz/local/\(initialId)")
                fill(d)
            }
            loaded = true
        } catch {
            app.handle(error)
            loadError = moduleMessage(error)
        }
    }

    /// Po nuotraukų veiksmo — tik dokumentas (formos laukų neperrašome, versija nesikeičia).
    private func reloadPhotos() async {
        guard let id else { return }
        if let d = try? await app.api.get("/api/ivaz/local/\(id)", as: IvazLocalDoc.self) { doc = d }
    }

    private func fail(_ error: Error) {
        app.handle(error)
        self.error = moduleMessage(error)
        if let api = error as? APIError, api.status == 409 { app.changed() }
    }

    private func text(_ value: String) -> String? {
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    private func save() async {
        guard !busy, !frozen else { return }
        let clock = DriverRules.parseClock(time)
        if clock.isInvalid {
            error = "Laikas — HH:MM (24 val.)."
            return
        }
        let number = docNo.trimmingCharacters(in: .whitespaces)
        if number.isEmpty {
            error = "įrašykite važtaraščio numerį"
            return
        }
        let supplier = match
        if supplier.ambiguous {
            error = "Kataloge keli tiekėjai tokiu pavadinimu — pasirinkite iš sąrašo arba įrašykite kodą."
            return
        }
        if supplierText.trimmingCharacters(in: .whitespaces).isEmpty {
            error = "Nurodykite tiekėją: pasirinkite iš sąrašo arba įrašykite naujo pavadinimą."
            return
        }
        var body: [IvazLocalInput.Line] = []
        for (i, l) in lines.enumerated() {
            if l.materialId.isEmpty {
                error = "Eilutė \(i + 1): pasirinkite medžiagą iš katalogo sąrašo."
                return
            }
            guard let q = Rules.parseNumber(l.quantity) else {
                error = "Eilutė \(i + 1): įrašykite kiekį."
                return
            }
            if let problem = IvazLocalRules.quantityError(q) {
                error = problem
                return
            }
            body.append(IvazLocalInput.Line(materialId: l.materialId, quantity: q, unit: l.unit))
        }
        busy = true
        error = nil
        notice = nil
        let input = IvazLocalInput(
            date: day, time: clock.time, docNo: number, supplier: supplier.choice, siteId: siteId.isEmpty ? nil : siteId,
            unloadAddress: text(unloadAddress), loadAddress: text(loadAddress), carrierName: text(carrierName),
            vehicle: text(vehicle), driver: text(driver), note: text(note), lines: body,
            version: doc == nil ? nil : version)
        do {
            if let current = doc {
                let d: IvazLocalDoc = try await app.api.send("PUT", "/api/ivaz/local/\(current.id)", body: input)
                let tail: String = d.site.map { ", objektas \($0.code)." } ?? " — be objekto („Nauji“)."
                onChanged("Vietinis važtaraštis Nr. \(d.docNo) atnaujintas" + tail)
                dismiss()
            } else {
                let d: IvazLocalDoc = try await app.api.send("POST", "/api/ivaz/local", body: input)
                let tail: String = d.site.map { ", priskirtas objektui \($0.code)." }
                    ?? " — be objekto, liko „Nauji“; objektą priskirkite vėliau."
                let message = "Vietinis važtaraštis Nr. \(d.docNo) įrašytas" + tail
                // Lakštas lieka atidarytas ant išsaugoto važtaraščio — nuotraukoms.
                fill(d)
                notice = message
                onChanged(message)
            }
        } catch {
            fail(error)
        }
        busy = false
    }

    private func remove() async {
        guard !busy, let current = doc else { return }
        busy = true
        error = nil
        do {
            try await app.api.run("DELETE", "/api/ivaz/local/\(current.id)")
            onChanged("Vietinis važtaraštis Nr. \(current.docNo) ištrintas.")
            dismiss()
        } catch {
            fail(error)
        }
        busy = false
    }

    private func upload(_ items: [PhotosPickerItem]) async {
        var files: [Data] = []
        for item in items {
            if let raw = try? await item.loadTransferable(type: Data.self), let data = JournalImage.shrink(raw) {
                files.append(data)
            }
        }
        picked = []
        await send(files)
    }

    /// Nuotraukos siunčiamos po kelias (serverio riba vienam kvietimui).
    private func send(_ files: [Data]) async {
        guard !busy, let current = doc, !files.isEmpty else { return }
        if files.count > free {
            error = "Daugiausia \(IvazLocalRules.photosMax) nuotraukos — galima pridėti dar \(free)."
            return
        }
        busy = true
        error = nil
        notice = nil
        var sent = 0
        do {
            var index = 0
            while index < files.count {
                let part = Array(files[index..<min(index + PostRules.photosPerUpload, files.count)])
                var payload: [(field: String, name: String, type: String, data: Data)] = []
                for (i, data) in part.enumerated() {
                    payload.append((field: "photos", name: "photo-\(index + i + 1).jpg", type: "image/jpeg", data: data))
                }
                let d: IvazLocalDoc = try await app.api.upload("/api/ivaz/local/\(current.id)/photos", files: payload)
                doc = d
                sent += part.count
                index += part.count
            }
            let message = "Nuotraukų prie važtaraščio: \(doc?.photos.count ?? sent)."
            notice = message
            onChanged(message)
        } catch {
            app.handle(error)
            self.error = "Nepavyko įkelti nuotraukų." + (sent > 0 ? " Įkelta \(sent) iš \(files.count)." : "")
            await reloadPhotos()
            if sent > 0 { onChanged("") }
        }
        busy = false
    }

    private func removePhoto(_ photoId: String) async {
        guard !busy else { return }
        removing = nil
        busy = true
        error = nil
        notice = nil
        do {
            try await app.api.run("DELETE", "/api/ivaz/photos/\(photoId)")
            notice = "Nuotrauka pašalinta."
            await reloadPhotos()
            onChanged("Nuotrauka pašalinta.")
        } catch {
            fail(error)
            await reloadPhotos()
        }
        busy = false
    }
}

// MARK: - Prekė → medžiaga

/// „Susieti prekę su medžiaga": galioja šio tiekėjo prekei visuose važtaraščiuose.
struct IvazMapSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let group: IvazGroup
    let product: IvazGroup.Product
    /// Grupės objektas: pasirinktas, siūlomas ar priskirtas; `nil` — nežinomas.
    let site: SiteBrief?
    let onDone: (String) -> Void

    @State private var catalog: MaterialsCatalog?
    @State private var own: Set<String> = []
    @State private var ownFailed = false
    @State private var mode = "material"
    @State private var materialId = ""
    /// `nil` — neliesta: rodomas siūlomas daugiklis (esamas susiejimas arba pagal vienetus).
    @State private var factorInput: String?
    /// Medžiagos vienetas, kuriam daugiklis įrašytas ranka.
    @State private var factorUnit: String?
    @State private var busy = false
    @State private var error: String?
    @State private var ready = false

    private var materials: [MaterialItem] { catalog?.materials ?? [] }
    private var material: MaterialItem? { materials.first(where: { $0.id == materialId }) }
    private var auto: Double? { material.flatMap { IvazLocalRules.factor(from: product.unit, to: $0.unit) } }

    private var suggested: Double? {
        if let map = product.map, let id = map.materialId, id == materialId { return map.factor ?? 1 }
        return auto
    }

    private var factorValue: String {
        if let factorInput { return factorInput }
        return suggested.map { IvazLocalRules.factorText($0) } ?? ""
    }

    private var factor: Double? { Rules.parseNumber(factorValue) }

    private var materialChoice: Binding<String> {
        Binding(get: { materialId }, set: { value in
            materialId = value
            factorInput = nil
        })
    }

    private var factorField: Binding<String> {
        Binding(get: { factorValue }, set: { value in
            factorInput = value
            factorUnit = material?.unit
        })
    }

    private var factorHint: String { auto == nil ? "pvz. 1,65" : "" }

    private var ownCount: Int { materials.filter { ($0.active ?? true) && own.contains($0.id) }.count }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Galioja šio tiekėjo prekei visuose važtaraščiuose — ir būsimuose. Susieti reikia vieną kartą.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    if let error { ErrorBanner(message: error) }
                }
                infoSection
                Section {
                    Picker("", selection: $mode) {
                        Text("Medžiaga").tag("material")
                        Text("Ne medžiaga (transportas, tara)").tag("skip")
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                if mode == "skip" {
                    Section {
                        Text("Eilutė nepateks į pristatymą (transporto paslauga, padėklai, užstatas). Jei važtaraštyje tik "
                            + "tokios eilutės — jį žymėkite „Ne objektui“.")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                } else {
                    materialSection
                }
                if product.map != nil {
                    Section {
                        Button("Atsieti", role: .destructive) { Task { await unlink() } }
                    }
                }
            }
            .disabled(busy)
            .navigationTitle("Susieti prekę su medžiaga")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Atšaukti") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Išsaugoti") { Task { await save() } }.disabled(busy)
                }
            }
            .task { await start() }
        }
        .interactiveDismissDisabled(busy)
    }

    private func info(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundStyle(Theme.muted)
            Spacer(minLength: 8)
            Text(value).foregroundStyle(Theme.text).multilineTextAlignment(.trailing)
        }
        .font(.footnote)
    }

    private var infoSection: some View {
        let code = group.consignorCode ?? ""
        let productCode = product.productCode ?? ""
        return Section {
            info("Tiekėjas", group.consignorName + (code.isEmpty ? "" : " \(code)"))
            info("Prekė", product.description + (productCode.isEmpty ? "" : " · kodas \(productCode)"))
            info("Vienetas", "\(product.unit) · šioje grupėje \(Format.qty(product.quantity)) \(product.unit)")
        }
    }

    private var catalogNote: String {
        guard let site else { return "Rodomas visas katalogas (\(materials.filter { $0.active ?? true }.count))." }
        if ownCount > 0 { return "Rodomos objekto \(site.code) medžiagos (\(ownCount))." }
        return "Rodomas visas katalogas (\(materials.filter { $0.active ?? true }.count))."
    }

    @ViewBuilder
    private var materialSection: some View {
        Section {
            MaterialPickerLink(materials: materials, siteIds: own, materialId: materialChoice,
                               newName: String(product.description.prefix(200)), newUnit: product.unit,
                               onCreated: { m in added(m) })
            if ownFailed, let site {
                Text("Objekto \(site.code) medžiagų įkelti nepavyko — rodomas visas katalogas.")
                    .font(.caption)
                    .foregroundStyle(Theme.warning)
                Button("Bandyti dar kartą") { Task { await loadOwn() } }.font(.caption)
            } else {
                Text(catalogNote).font(.caption).foregroundStyle(Theme.muted)
            }
        } header: {
            Text("Medžiaga iš katalogo")
        }
        if let m = material {
            Section {
                HStack {
                    Text("Daugiklis: 1 \(product.unit) = ? \(m.unit)")
                    Spacer(minLength: 8)
                    TextField(factorHint, text: factorField)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 110)
                }
                if auto == nil {
                    Text("Vienetai skiriasi (\(product.unit) → \(m.unit)) — įrašykite daugiklį (pvz. tankį, kai m³ → t).")
                        .font(.caption)
                        .foregroundStyle(Theme.warning)
                }
                if let f = factor, f > 0 {
                    Text("Šioje grupėje: \(Format.qty(product.quantity)) \(product.unit) → "
                        + "\(Format.number(product.quantity * f, maxFraction: 3)) \(m.unit)")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func added(_ m: MaterialItem) {
        catalog = (catalog ?? MaterialsCatalog(materials: [], suppliers: [])).adding(m)
    }

    private func start() async {
        guard !ready else { return }
        ready = true
        if let map = product.map {
            mode = map.skip ? "skip" : "material"
            materialId = map.materialId ?? ""
        }
        do {
            let c: MaterialsCatalog = try await app.api.get("/api/materials/catalog")
            catalog = c
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        await loadOwn()
    }

    /// Objekto medžiagos (sąmata, likučiai, užsakymai) — sąraše pirmos.
    private func loadOwn() async {
        guard let site else { return }
        ownFailed = false
        do {
            let d: SiteMaterials = try await app.api.get(
                "/api/materials/site", query: ["siteId": site.id, "month": LocalDate.today().monthString])
            var ids = materialSiteIds(d)
            for o in d.orders {
                for l in o.lines { ids.insert(l.materialId) }
            }
            own = ids
        } catch {
            ownFailed = true
        }
    }

    private func send(_ input: IvazMaterialMapInput, _ text: String) async {
        guard !busy else { return }
        busy = true
        error = nil
        do {
            let r: OkWarnings = try await app.api.send("POST", "/api/ivaz/material-map", body: input)
            let warnings = (r.warnings ?? []).joined(separator: " ")
            onDone(warnings.isEmpty ? text : text + " " + warnings)
            dismiss()
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        busy = false
    }

    private func unlink() async {
        await send(IvazMaterialMapInput(consignorCode: group.consignorCode ?? "", productKey: product.productKey,
                                        materialId: nil, skip: false, factor: 1), "Susiejimas pašalintas.")
    }

    private func save() async {
        let code = group.consignorCode ?? ""
        if mode == "skip" {
            await send(IvazMaterialMapInput(consignorCode: code, productKey: product.productKey, materialId: nil,
                                            skip: true, factor: 1), "Pažymėta „ne medžiaga“.")
            return
        }
        guard let m = material else {
            error = "Pasirinkite medžiagą arba „Ne medžiaga“."
            return
        }
        guard let f = factor, f > 0, f <= 1e6 else {
            error = "Daugiklis — teigiamas skaičius (pvz. 1, 0,001 arba tankis 1,65)."
            return
        }
        // Vienetas, kuriam skaičiuotas daugiklis — serveris patikrina, ar jis nepasikeitė.
        let unit: String? = factorInput != nil ? factorUnit : m.unit
        if unit != m.unit {
            factorInput = nil
            error = "Medžiagos vienetas pasikeitė (dabar \(m.unit)) — patikrinkite daugiklį."
            return
        }
        await send(IvazMaterialMapInput(consignorCode: code, productKey: product.productKey, materialId: m.id,
                                        skip: false, factor: f, materialUnit: unit), "Prekė susieta su medžiaga.")
    }
}
