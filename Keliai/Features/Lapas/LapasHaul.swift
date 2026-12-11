import KeliaiKit
import Observation
import SwiftUI

/// Reisų rašymas (`useHaulWrite`): pakartojus tą patį veiksmą po ryšio klaidos, siunčiamas ir tas pats
/// laikas, ir tas pats raktas.
@MainActor
@Observable
final class LapasHaulWriter {
    let cmd: LapasCommand
    @ObservationIgnored private var signature = ""
    @ObservationIgnored private var operationId = ""
    @ObservationIgnored private var operationAt = ""
    @ObservationIgnored private var sending = false

    init(session: LapasSession) {
        cmd = LapasCommand(session: session)
    }

    func write(_ signature: String, _ send: (_ id: String, _ at: String) async throws -> Void) async -> Bool {
        guard !sending else { return false }
        sending = true
        defer { sending = false }
        if self.signature != signature || operationId.isEmpty {
            self.signature = signature
            operationId = UUID().uuidString.lowercased()
            operationAt = DriverRules.iso(Date())
        }
        let id = operationId
        let at = operationAt
        var rejected = false
        let done = await cmd.run {
            do {
                try await send(id, at)
            } catch {
                rejected = (error as? APIError)?.status == 400
                throw error
            }
        }
        if done != nil || rejected { operationId = "" }
        return done != nil
    }

    /// Reiso žyma (`POST …/haul/marks`). `at` — tik laiko taisymui; kitaip — operacijos laikas.
    func mark(api: APIClient?, tripId: String, action: String, revision: Int, tripStamp: String? = nil,
              at: String? = nil, targetMarkId: String? = nil, reason: String? = nil,
              documentId: String? = nil) async -> Bool {
        guard let api else { return false }
        let parts: [String?] = [tripId, action, String(revision), tripStamp, at, targetMarkId, reason, documentId]
        let signature = parts.map { $0 ?? "∅" }.joined(separator: "¦")
        return await write(signature) { id, stamp in
            let body = DriverHaulMarkInput(action: action, expectedRevision: revision, tripStamp: tripStamp,
                                           at: at ?? stamp, clientOperationId: id, targetMarkId: targetMarkId,
                                           reason: reason, documentId: documentId)
            try await api.run("POST", "/api/driver/trips/\(tripId)/haul/marks", body: body)
        }
    }

    /// Važtaraščio susiejimas su pakrovimu.
    func link(api: APIClient?, load: DriverHaulLoad, document: DriverHaulDocument) async -> Bool {
        guard let api else { return false }
        let body = DriverHaulLinkInput(expectedRevision: load.revision, documentId: document.id)
        let path = "/api/driver/trips/\(load.tripId)/haul/documents/\(load.markId)"
        return await write("\(load.markId)¦\(document.id)¦\(load.revision)") { _, _ in
            try await api.run("PUT", path, body: body)
        }
    }
}

/// „Pradėti reisus".
struct LapasHaulStartButton: View {
    let model: LapasDayModel
    let day: DriverDay
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            Label("Pradėti reisus", systemImage: "truck.box")
        }
        .buttonStyle(LapasButtonStyle())
        .disabled(!(day.machine.startBlockedReason ?? "").isEmpty)
        .sheet(isPresented: $open) {
            LapasHaulStartSheet(session: model.session, day: day, haul: nil) { open = false }
        }
    }
}

/// Gamykla ir objektas (`RouteFields`).
struct LapasRouteFields: View {
    let session: LapasSession
    let day: DriverDay
    @Binding var plant: String
    @Binding var siteId: String
    var suggestLast = false
    @State private var position = LapasPositionModel()

    var body: some View {
        let selected = day.sites.first(where: { $0.id == siteId })
        let plants = DriverRules.plantChoices(locations: day.locations ?? [], haulPlants: day.haulPlants ?? [],
                                              lat: position.pos?.lat, lng: position.pos?.lng)
        if suggestLast, let last = day.lastHaul, let lastSite = day.sites.first(where: { $0.id == last.siteId }) {
            Button("Kaip vakar: \(last.plant) → \(lastSite.code)") {
                plant = last.plant
                siteId = last.siteId
            }
            .buttonStyle(LapasButtonStyle(small: true))
        }
        LapasField(label: "Gamykla", text: $plant, placeholder: "Pakrovimo vieta")
            .onChange(of: plant) { _, value in
                if value.count > 120 { plant = String(value.prefix(120)) }
            }
        if !plants.isEmpty {
            LapasFlow {
                ForEach(plants.indices, id: \.self) { i in
                    LapasChip(title: plants[i].name + (plants[i].here ? " · čia" : ""), on: plant == plants[i].name) {
                        plant = plants[i].name
                    }
                }
            }
        }
        if let selected {
            LapasChosen(title: selected.label) { siteId = "" }
        } else {
            LapasPlaceList(day: day, near: position.near, sitesOnly: true, locating: position.locating) { picked in
                siteId = picked.siteId ?? ""
            }
        }
        Color.clear.frame(height: 0)
            .task { position.start(api: session.api, machineId: day.machine.id) }
    }
}

/// „Pradėti reisus" arba „Keisti maršrutą" (`HaulStartSheet`).
struct LapasHaulStartSheet: View {
    let session: LapasSession
    let day: DriverDay
    let onClose: () -> Void
    @State private var previous: DriverHaul?
    @State private var writer: LapasHaulWriter
    @State private var readings = LapasReadings()
    @State private var lunch: Int?
    @State private var plant: String
    @State private var siteId = ""
    @State private var atPlant = true
    @State private var techOk = false

    init(session: LapasSession, day: DriverDay, haul: DriverHaul?, onClose: @escaping () -> Void) {
        self.session = session
        self.day = day
        self.onClose = onClose
        _previous = State(initialValue: haul)
        _writer = State(initialValue: LapasHaulWriter(session: session))
        _plant = State(initialValue: haul?.plant ?? "")
    }

    private var trimmed: String { plant.trimmingCharacters(in: .whitespaces) }

    private func start(marked: Double?) {
        guard let api = session.api else { return }
        let machineId = day.machine.id
        let site = siteId
        let name = String(trimmed.prefix(120))
        let odo = readings.odoValue
        let hours = readings.hoursValue
        let here = atPlant
        Task {
            var done = false
            if let previous {
                var body = DriverEventInput(machineId: machineId, kind: "ARRIVE")
                body.tripId = previous.tripId
                body.haulRevision = previous.revision
                body.haulRoute = DriverHaulRouteChange(plant: name, atPlant: here)
                body.siteId = site
                body.odo = odo
                body.hours = hours
                body.breakMinutes = marked == nil ? (lunch ?? 0) : nil
                let event = body
                done = await writer.write(event.signature) { id, at in
                    var request = event
                    request.clientOperationId = id
                    request.at = at
                    try await api.run("POST", "/api/driver/events", body: request)
                }
            } else {
                let check = techOk
                // Parašas — visas kūnas (kaip veb), su skaitiklių parodymais.
                let sign = ["start", machineId, site, name, String(here), String(check),
                            odo.map { String($0) } ?? "∅", hours.map { String($0) } ?? "∅"].joined(separator: "¦")
                done = await writer.write(sign) { id, at in
                    let request = DriverHaulStartInput(machineId: machineId, siteId: site, plant: name, at: at,
                                                       atPlant: here, techOk: check, clientOperationId: id,
                                                       odo: odo, hours: hours)
                    try await api.run("POST", "/api/driver/hauls/start", body: request)
                }
            }
            if done { onClose() }
        }
    }

    var body: some View {
        let needsCheck = previous == nil && !DriverRules.alreadyChecked(day: day)
        let unchanged = previous != nil && siteId == previous?.site?.id && trimmed == previous?.plant
        let marked = previous.flatMap { DriverRules.haulMarkedBreakMinutes($0.marks) }
        let blocked = !(day.machine.startBlockedReason ?? "").isEmpty || (needsCheck && !techOk) || siteId.isEmpty
            || trimmed.isEmpty || readings.bad(day) || unchanged || writer.cmd.busy
        let label = previous == nil ? "Pradėti reisus" : "Keisti maršrutą"
        LapasSheet(title: label, doneLabel: "Atšaukti", onClose: onClose) {
            LapasRouteFields(session: session, day: day, plant: $plant, siteId: $siteId, suggestLast: previous == nil)
            LapasSeg(options: [(true, "Esu gamykloje"), (false, "Važiuoju į gamyklą")], selection: atPlant) {
                atPlant = $0
            }
            LapasReadingFields(day: day, readings: $readings)
            if previous != nil { LapasLunchField(chosen: $lunch, auto: 0, marked: marked) }
            if needsCheck {
                LapasCheck(title: "Prieš važiuodamas mašiną patikrinau — tvarkinga", on: techOk) { techOk.toggle() }
            }
            if let error = writer.cmd.error { ErrorBanner(message: error) }
        } footer: {
            Button {
                start(marked: marked)
            } label: {
                Label(label, systemImage: "truck.box")
            }
            .buttonStyle(LapasButtonStyle(kind: .go))
            .disabled(blocked)
        }
    }
}

/// Vykstantys reisai: fazė, kitas žingsnis, važtaraščiai, taisymai (`HaulPanel`).
struct LapasHaulPanel: View {
    let model: LapasDayModel
    let id: String
    let day: DriverDay
    let editable: Bool
    let onFuel: () -> Void
    let onFinish: (DriverHaul) -> Void
    @State private var writer: LapasHaulWriter
    @State private var haul: DriverHaul?
    @State private var error: String?
    @State private var documents: DriverHaulDocuments?
    @State private var documentsError: String?
    @State private var current: DriverDay?
    @State private var currentError: String?
    @State private var switching = false
    @State private var editing = false

    init(model: LapasDayModel, id: String, day: DriverDay, editable: Bool, onFuel: @escaping () -> Void,
         onFinish: @escaping (DriverHaul) -> Void) {
        self.model = model
        self.id = id
        self.day = day
        self.editable = editable
        self.onFuel = onFuel
        self.onFinish = onFinish
        _writer = State(initialValue: LapasHaulWriter(session: model.session))
    }

    private var session: LapasSession { model.session }
    private var ivaz: Bool { session.ivazEnabled && editable }

    private func load() async {
        guard let api = session.api else { return }
        do {
            haul = try await api.get("/api/driver/trips/\(id)/haul", as: DriverHaul.self)
            error = nil
        } catch {
            let message = session.message(error)
            if haul == nil { self.error = message }
            return
        }
        await loadDocuments(quiet: false)
        // Naktinės pamainos lapas gali likti vakarykštis; išvykstama šiandien.
        if day.date != day.today {
            do {
                current = try await api.get("/api/driver/day", query: ["machineId": day.machine.id, "date": day.today],
                                            as: DriverDay.self)
                currentError = nil
            } catch {
                currentError = session.message(error)
            }
        }
    }

    /// Važtaraščių sąrašas. `quiet` — foninis atnaujinimas: nepavykus paliekamas ankstesnis sąrašas.
    private func loadDocuments(quiet: Bool) async {
        guard ivaz, haul != nil, let api = session.api else { return }
        do {
            documents = try await api.get("/api/driver/trips/\(id)/haul/documents", as: DriverHaulDocuments.self)
            documentsError = nil
        } catch {
            // Personalas gali matyti ir kito vairuotojo darbą, tačiau jo važtaraščių pasirinkti negali.
            if (error as? APIError)?.status == 403 {
                documents = DriverHaulDocuments()
                documentsError = nil
            } else if quiet, documents != nil {
                session.handle(error)
            } else {
                documentsError = session.message(error)
            }
        }
    }

    private func step(_ action: String, _ h: DriverHaul, documentId: String? = nil) {
        Task {
            _ = await writer.mark(api: session.api, tripId: id, action: action, revision: h.revision,
                                  documentId: documentId)
        }
    }

    private func subLine(_ h: DriverHaul) -> String {
        let deliveries = Format.number(h.totals.deliveries, maxFraction: 0)
        return "Pristatymai per pamainą · \(deliveries) · Laukta: \(DriverRules.haulWaitLabel(h))"
    }

    var body: some View {
        Group {
            if let h = haul {
                content(h)
            } else if let error {
                ErrorBanner(message: error) {
                    Task { await load() }
                }
            } else {
                LapasLoading()
            }
        }
        .task(id: "\(id)|\(session.revision)") {
            await load()
            // Kaip veb (`refetchInterval: 60_000`): važtaraščiai atnaujinami kas minutę.
            while ivaz, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if Task.isCancelled { break }
                await loadDocuments(quiet: true)
            }
        }
    }

    @ViewBuilder private func content(_ h: DriverHaul) -> some View {
        let eventDay: DriverDay? = day.date == day.today ? day : current
        let drivingBlocked = eventDay == nil || !(eventDay?.machine.startBlockedReason ?? "").isEmpty
        let next = DriverRules.haulNextAction[h.phase]
        let quick = DriverRules.haulQuickAction[h.phase]
        let locked = !editable || writer.cmd.busy
        let exact = (documents?.documents ?? []).filter { $0.match == "exact" && ($0.reviewReason ?? "").isEmpty }
        let loads = documents?.loads ?? []
        let currentChoices = exact.filter { $0.fits(trip: id) }
        let lateChoices = exact.filter { d in loads.contains { d.fits(trip: $0.tripId) } }
        let justLoaded = h.phase == "TO_SITE" ? loads.first(where: { $0.markId == h.lastMarkId }) : nil
        let currentDocument = session.ivazEnabled && h.phase == "TO_SITE"
            ? h.marks.first(where: { $0.id == h.lastMarkId })?.document : nil
        Group {
            VStack(spacing: 4) {
                Label(DriverRules.haulPhaseLabel(h.phase), systemImage: h.phase == "DONE" ? "checkmark.circle" : "circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.done)
                if h.phase != "DONE" { LapasTimer(since: h.phaseAt) }
                Text("\(h.plant) → \(h.site?.code ?? "")").font(.headline).multilineTextAlignment(.center)
                if let site = h.site {
                    Text(site.short).font(.footnote).foregroundStyle(Theme.muted).lineLimit(1)
                }
                if let doc = currentDocument {
                    Text("Važtaraštis Nr. \(doc.docNo) · \(DriverRules.tonnesLabel(doc.tonnes))")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                Text(subLine(h)).font(.footnote).foregroundStyle(Theme.muted)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border))
            if let error = writer.cmd.error { ErrorBanner(message: error) }
            if day.date != day.today, let currentError {
                ErrorBanner(message: currentError) {
                    Task { await load() }
                }
            }
            if day.date != day.today, let reason = eventDay?.machine.startBlockedReason, !reason.isEmpty {
                NoticeText(text: reason)
            }
            if let next {
                Button {
                    step(next, h)
                } label: {
                    HStack {
                        Text(DriverRules.haulActionLabel(next))
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(LapasButtonStyle(kind: .go))
                .disabled(locked || (drivingBlocked && DriverRules.haulStartsDriving(next, intervals: h.intervals)))
            }
            if !currentChoices.isEmpty, h.phase == "LOADING" || justLoaded != nil {
                LapasHaulDocumentChoices(documents: currentChoices, day: day.today, loading: h.phase == "LOADING",
                                         disabled: locked || (h.phase == "LOADING" && drivingBlocked)) { doc in
                    if h.phase == "LOADING" {
                        step("LOADED", h, documentId: doc.id)
                    } else if let justLoaded {
                        Task { _ = await writer.link(api: session.api, load: justLoaded, document: doc) }
                    }
                }
            }
        }
        Group {
            LapasFlow {
                if let quick {
                    Button(DriverRules.haulActionLabel(quick)) { step(quick, h) }
                        .buttonStyle(PillButtonStyle())
                        .disabled(locked)
                }
                if h.phase == "UNLOADING" {
                    Button(DriverRules.haulActionLabel("UNLOADED_STAY")) { step("UNLOADED_STAY", h) }
                        .buttonStyle(PillButtonStyle())
                        .disabled(locked)
                }
                if h.phase != "BREAK", h.phase != "DONE" {
                    Button {
                        step("PAUSE", h)
                    } label: {
                        Label("Pertrauka", systemImage: "pause")
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(locked)
                }
                Button {
                    switching = true
                } label: {
                    Label("Keisti maršrutą", systemImage: "mappin.and.ellipse")
                }
                .buttonStyle(PillButtonStyle())
                .disabled(locked || drivingBlocked)
                Button(action: onFuel) {
                    Label("Pyliau kurą", systemImage: "fuelpump")
                }
                .buttonStyle(PillButtonStyle())
                .disabled(locked)
            }
            if h.lastMarkId != nil || h.phase != "DONE" {
                Button {
                    editing = true
                } label: {
                    Label(h.phase == "DONE" || h.phase == "BREAK" ? "Taisyti laiką" : "Taisyti laiką / Praleidau žingsnį",
                          systemImage: "pencil")
                }
                .buttonStyle(LapasButtonStyle(small: true))
                .disabled(locked)
            }
            Button {
                onFinish(h)
            } label: {
                Label("Baigti darbą", systemImage: "flag")
            }
            .buttonStyle(LapasButtonStyle(kind: .stop, small: next != nil))
            .disabled(writer.cmd.busy)
            if ivaz, let documentsError {
                ErrorBanner(message: documentsError) {
                    Task { await load() }
                }
            }
            if !lateChoices.isEmpty {
                LapasLateDocuments(documents: lateChoices, loads: loads, day: day.today, disabled: locked) { load, doc in
                    await writer.link(api: session.api, load: load, document: doc)
                }
            }
        }
        .sheet(isPresented: $switching) {
            if let eventDay {
                LapasHaulStartSheet(session: session, day: eventDay, haul: h) { switching = false }
            }
        }
        .sheet(isPresented: $editing) {
            LapasCorrectionSheet(session: session, day: day, haul: h, drivingBlocked: drivingBlocked) { editing = false }
        }
    }
}

/// Pakrovimo važtaraščio pasirinkimas (`HaulDocumentChoices`).
struct LapasHaulDocumentChoices: View {
    let documents: [DriverHaulDocument]
    let day: String
    let loading: Bool
    let disabled: Bool
    let select: (DriverHaulDocument) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loading ? "Pakroviau su važtaraščiu" : "Susieti su ką tik pažymėtu pakrovimu")
                .font(.subheadline.weight(.semibold))
            ForEach(documents) { doc in
                Button {
                    select(doc)
                } label: {
                    Text(DriverRules.documentLabel(doc, day: day)).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(LapasButtonStyle(small: true))
                .disabled(disabled)
            }
        }
    }
}

/// Vėliau atsiradę važtaraščiai: susiejami su ankstesniu pakrovimu (`LateHaulDocuments`).
struct LapasLateDocuments: View {
    let documents: [DriverHaulDocument]
    let loads: [DriverHaulLoad]
    let day: String
    let disabled: Bool
    let link: (DriverHaulLoad, DriverHaulDocument) async -> Bool
    @State private var open = false
    @State private var docId = ""
    @State private var markId = ""

    private func loadLabel(_ l: DriverHaulLoad) -> String {
        let date = DriverRules.instant(l.at).map { DriverRules.md(DriverRules.day($0)) } ?? ""
        return "\(date) \(DriverRules.clock(iso: l.at)) · \(l.plant) → \(l.site)"
    }

    var body: some View {
        let doc = documents.first(where: { $0.id == docId })
        let fitting = loads.filter { l in doc?.fits(trip: l.tripId) ?? true }
        let load = fitting.first(where: { $0.markId == markId })
        VStack(alignment: .leading, spacing: 8) {
            LapasFold(title: "Nesusieti važtaraščiai (\(documents.count))", open: open) { open.toggle() }
            if open {
                Picker("Važtaraštis", selection: $docId) {
                    Text("Pasirinkite važtaraštį").tag("")
                    ForEach(documents) { d in
                        Text("Nr. \(d.docNo) · \(DriverRules.tonnesLabel(d.tonnes))").tag(d.id)
                    }
                }
                .pickerStyle(.menu)
                .disabled(disabled)
                if let doc { Text(DriverRules.documentLabel(doc, day: day)).font(.footnote) }
                Picker("Reiso pakrovimas", selection: $markId) {
                    Text("Pasirinkite reiso pakrovimą").tag("")
                    ForEach(fitting) { l in
                        Text(loadLabel(l)).tag(l.markId)
                    }
                }
                .pickerStyle(.menu)
                .disabled(disabled)
                Button("Susieti važtaraštį") {
                    guard let doc, let load else { return }
                    Task {
                        if await link(load, doc) {
                            docId = ""
                            markId = ""
                        }
                    }
                }
                .buttonStyle(LapasButtonStyle(small: true))
                .disabled(disabled || doc == nil || load == nil)
            }
        }
    }
}

/// Reiso taisymas iš dienos sąrašo ar formos: pirma perskaitoma reiso būsena (`HaulTripCorrection`).
struct LapasHaulTripCorrection: View {
    let model: LapasDayModel
    let day: DriverDay
    let id: String
    let onClose: () -> Void
    @State private var haul: DriverHaul?
    @State private var error: String?

    private func load() async {
        guard let api = model.session.api else { return }
        do {
            haul = try await api.get("/api/driver/trips/\(id)/haul", as: DriverHaul.self)
            error = nil
        } catch {
            let message = model.session.message(error)
            if haul == nil { self.error = message }
        }
    }

    var body: some View {
        Group {
            if let haul {
                LapasCorrectionSheet(session: model.session, day: day, haul: haul,
                                     drivingBlocked: !(day.machine.startBlockedReason ?? "").isEmpty, onClose: onClose)
            } else {
                LapasSheet(title: "Taisyti reiso laiką", onClose: onClose) {
                    if let error {
                        ErrorBanner(message: error) {
                            Task { await load() }
                        }
                    } else {
                        LapasLoading()
                    }
                }
            }
        }
        .task(id: model.session.revision) { await load() }
    }
}

/// Reiso žymos taisymas: laikas, praleistas žingsnis arba grąžinto reiso maršrutas (`CorrectionSheet`).
struct LapasCorrectionSheet: View {
    let session: LapasSession
    let day: DriverDay
    let haul: DriverHaul
    let drivingBlocked: Bool
    let onClose: () -> Void
    /// Taisoma atidarant matyta žyma ir versija, net jei tuo metu kitas telefonas pažymėjo naują žingsnį.
    @State private var h: DriverHaul
    @State private var writer: LapasHaulWriter
    @State private var routeCmd: LapasCommand
    @State private var plant: String
    @State private var siteId: String
    @State private var date: Date
    @State private var clock: String
    @State private var mode: String
    @State private var phase = ""
    @State private var reason = ""

    init(session: LapasSession, day: DriverDay, haul: DriverHaul, drivingBlocked: Bool, onClose: @escaping () -> Void) {
        self.session = session
        self.day = day
        self.haul = haul
        self.drivingBlocked = drivingBlocked
        self.onClose = onClose
        _h = State(initialValue: haul)
        _writer = State(initialValue: LapasHaulWriter(session: session))
        _routeCmd = State(initialValue: LapasCommand(session: session))
        _plant = State(initialValue: haul.plant)
        _siteId = State(initialValue: haul.site?.id ?? "")
        let target = haul.marks.first(where: { $0.id == haul.lastMarkId })
        let corrected = haul.marks.last(where: { $0.action == "CORRECT_TIME" && $0.targetMarkId == haul.lastMarkId })
        let instant = DriverRules.instant(corrected?.at ?? target?.at ?? haul.phaseAt) ?? Date()
        _date = State(initialValue: instant)
        _clock = State(initialValue: DriverRules.clock(instant))
        let returned = !(haul.returnNote ?? "").isEmpty
        _mode = State(initialValue: returned ? "route" : (target != nil ? "time" : "skip"))
    }

    private var target: DriverHaulMark? { h.marks.first(where: { $0.id == h.lastMarkId }) }
    private var returnNote: String { h.returnNote ?? "" }
    private var canSkip: Bool { h.phase != "DONE" && h.phase != "BREAK" }
    private var trimmedReason: String { reason.trimmingCharacters(in: .whitespaces) }
    private var trimmedPlant: String { plant.trimmingCharacters(in: .whitespaces) }
    private var time: String? { DriverRules.parseClock(clock).time }

    private func skipBlocked(_ p: String) -> Bool {
        guard let action = DriverRules.haulSkipAction[p] else { return true }
        return drivingBlocked && DriverRules.haulStartsDriving(action, intervals: h.intervals)
    }

    private var modes: [(String, String)] {
        var list = [("time", "Taisyti laiką")]
        if canSkip { list.append(("skip", "Praleidau žingsnį")) }
        if !returnNote.isEmpty { list.append(("route", "Taisyti maršrutą")) }
        return list
    }

    private var invalid: Bool {
        if trimmedReason.isEmpty { return true }
        switch mode {
        case "route":
            return siteId.isEmpty || trimmedPlant.isEmpty || (siteId == h.site?.id && trimmedPlant == h.plant)
        case "time":
            return time == nil || target == nil
        default:
            return phase.isEmpty || skipBlocked(phase)
        }
    }

    private func submit() {
        guard !invalid, let api = session.api else { return }
        let tripId = h.tripId
        let why = String(trimmedReason.prefix(300))
        if mode == "route" {
            let body = DriverHaulRouteInput(tripStamp: h.tripStamp, siteId: siteId, plant: String(trimmedPlant.prefix(120)),
                                            reason: why)
            Task {
                let done = await routeCmd.run {
                    try await api.run("PUT", "/api/driver/trips/\(tripId)/haul/route", body: body)
                }
                if done != nil { onClose() }
            }
            return
        }
        var action = ""
        var at: String?
        var targetId: String?
        if mode == "time", let target, let time,
           let moment = DriverRules.zonedInstant(day: DriverRules.day(date), clock: time) {
            action = "CORRECT_TIME"
            at = DriverRules.iso(moment)
            targetId = target.id
        } else if mode == "skip", canSkip, let skip = DriverRules.haulSkipAction[phase], !skipBlocked(phase) {
            action = skip
        } else {
            return
        }
        let revision = h.revision
        let stamp = h.tripStamp
        let name = action
        let moment = at
        let mark = targetId
        Task {
            let done = await writer.mark(api: api, tripId: tripId, action: name, revision: revision, tripStamp: stamp,
                                         at: moment, targetMarkId: mark, reason: why)
            if done { onClose() }
        }
    }

    var body: some View {
        let outdated = haul.revision != h.revision || haul.tripStamp != h.tripStamp
        let phases = DriverRules.haulWorkPhases.filter { $0 != h.phase }
        LapasSheet(title: returnNote.isEmpty ? "Reiso žymos taisymas" : "Grąžinto reiso taisymas", onClose: onClose) {
            if outdated {
                NoticeText(text: "Reiso žymos pasikeitė. Uždarykite langą ir peržiūrėkite naujausią žymą.")
            }
            if !returnNote.isEmpty {
                Text("Darbų vadovas: „\(returnNote)“").font(.footnote).foregroundStyle(Theme.error)
            }
            if day.editable, target != nil, canSkip || !returnNote.isEmpty {
                LapasSeg(options: modes, selection: mode) { mode = $0 }
            }
            if mode == "route" {
                LapasRouteFields(session: session, day: day, plant: $plant, siteId: $siteId)
            } else if mode == "time", let target {
                Text("„\(DriverRules.haulActionLabel(target.action))“ laikas")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                DatePicker("Data", selection: $date, displayedComponents: .date)
                    .environment(\.timeZone, LocalDate.vilnius)
                LapasField(label: "Laikas", text: $clock, bad: time == nil, placeholder: "07:30",
                           keyboard: .numbersAndPunctuation)
            } else if canSkip {
                Text("Ką dabar darote?").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                LapasFlow {
                    ForEach(phases, id: \.self) { p in
                        LapasChip(title: DriverRules.haulPhaseLabel(p), on: phase == p, disabled: skipBlocked(p)) {
                            phase = p
                        }
                    }
                }
                LapasHint("Laikas nuo ankstesnės žymos bus pažymėtas kaip nežinomas.")
            } else {
                Text("Šio reiso žymų, kurių laiką galima taisyti, nėra.").font(.subheadline)
            }
            if target != nil || canSkip || !returnNote.isEmpty {
                LapasField(label: "Taisymo priežastis", text: $reason)
                    .onChange(of: reason) { _, value in
                        if value.count > 300 { reason = String(value.prefix(300)) }
                    }
                Button("Išsaugoti") { submit() }
                    .buttonStyle(LapasButtonStyle(kind: .primary))
                    .disabled(outdated || invalid || writer.cmd.busy || routeCmd.busy)
            }
            if let error = writer.cmd.error ?? routeCmd.error { ErrorBanner(message: error) }
        }
    }
}
