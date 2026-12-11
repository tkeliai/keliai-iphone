import KeliaiKit
import Observation
import SwiftUI

enum LapasTab: String {
    case form, day, month

    var title: String {
        switch self {
        case .form: return "Dienos pildymo forma"
        case .day: return "Mygtukais"
        case .month: return "Mėnuo"
        }
    }
}

/// Mašinų sąrašas, pasirinkta mašina ir laukiančių eilučių skaičius.
@MainActor
@Observable
final class LapasWorkModel {
    let session: LapasSession
    let me: DriverMe
    var machines: [DriverMachine]?
    var error: String?
    var pending: DriverPending?
    var machineId: String?

    init(session: LapasSession, me: DriverMe) {
        self.session = session
        self.me = me
        machineId = Prefs.string(Self.storeKey(me))
    }

    static func storeKey(_ me: DriverMe) -> String { "lapas.machine.\(me.sessionSource).\(me.actorId)" }

    /// Vykstantis mano darbas (v62): kol jis nebaigtas, mechanizatorius dirba tik ta mašina.
    var myWork: DriverMachine? { machines?.first(where: { $0.myWork == true }) }
    var working: DriverMachine? { me.isStaff ? nil : myWork }
    var machine: DriverMachine? {
        working ?? machines?.first(where: { $0.id == machineId }) ?? myWork
    }

    /// Darbų vadovui — tik jo objektų eilutės; neturinčiam savo objektų — visos.
    var waiting: Int { pending?.waiting ?? me.pending ?? 0 }

    func choose(_ id: String) {
        Prefs.set(Self.storeKey(me), id)
        machineId = id
    }

    func load() async {
        guard let api = session.api else { return }
        do {
            let list: DriverMachineList = try await api.get("/api/driver/machines")
            machines = list.machines
            error = nil
            // Darbas pradėtas kitu telefonu ar kita mašina, nei įsiminta: ji tampa dabartine.
            if let id = working?.id, id != machineId { choose(id) }
        } catch {
            let message = session.message(error)
            if machines == nil { self.error = message }
        }
        if me.isStaff, let api = session.api {
            if let next = try? await api.get("/api/driver/pending", as: DriverPending.self) { pending = next }
        }
    }
}

/// Kelionės lapo pildymas (v60): pasirenkama mašina, tada trys skirtukai.
struct LapasWork: View {
    let session: LapasSession
    @State private var model: LapasWorkModel
    @State private var picking = false
    @State private var tab: LapasTab = .form
    @State private var date = ""
    @State private var menu = false
    @State private var help = false
    @State private var reviewing = false
    @State private var reporting: DriverMachine?
    @State private var feedback: LapasFeedbackRequest?

    init(session: LapasSession, me: DriverMe) {
        self.session = session
        _model = State(initialValue: LapasWorkModel(session: session, me: me))
    }

    private var me: DriverMe { model.me }
    private var staff: Bool { me.isStaff }
    /// Pranešti apie programėlę — tik SMS lape (kaip veb `/lapas`); sistemos naudotojui — „Keliai" viduje.
    private var canReport: Bool { !session.system && session.feedbackEnabled }

    var body: some View {
        VStack(spacing: 0) {
            if let machines = model.machines {
                if reviewing {
                    LapasPendingScreen(session: session) { reviewing = false }
                } else if let machine = model.machine, !(picking && model.working == nil) {
                    work(machine)
                } else {
                    LapasMachinePicker(
                        session: session, machines: machines, current: model.machine?.id,
                        waiting: staff ? model.waiting : nil,
                        onPick: { id in
                            model.choose(id)
                            picking = false
                            tab = .form
                            date = ""
                        },
                        onBack: model.machine == nil ? nil : { picking = false },
                        onReview: { reviewing = true },
                        onHelp: { help = true })
                }
            } else if let error = model.error {
                ErrorBanner(message: error) {
                    Task { await model.load() }
                }
                .padding(16)
                Button("← Keliai") { session.leave() }
                    .buttonStyle(LapasButtonStyle(kind: .ghost))
                    .padding(.horizontal, 16)
                Spacer()
            } else {
                LapasLoading().frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .task(id: session.revision) { await model.load() }
        .onChange(of: session.dayRevision) { _, _ in
            // Prasidėjo kita diena (Vilniaus laiku) — lapas grįžta į „šiandien".
            date = ""
        }
        .sheet(isPresented: $help) {
            LapasHelp(staff: staff) { help = false }
        }
        .sheet(item: $reporting) { machine in
            LapasMachineReport(session: session, machine: machine) { reporting = nil }
        }
        .sheet(item: $feedback) { request in
            LapasFeedback(session: session, request: request) { feedback = nil }
        }
        .sheet(isPresented: $menu) {
            account
        }
    }

    private func openFeedback(_ machine: DriverMachine) {
        var context: [String: String] = [
            "machine": machine.title + (machine.plate.map { " (\($0))" } ?? ""),
            "tab": tab.title,
        ]
        if !date.isEmpty { context["date"] = date }
        feedback = LapasFeedbackRequest(shot: LapasScreenshot.capture(), context: context)
    }

    @ViewBuilder private func work(_ machine: DriverMachine) -> some View {
        header(machine)
        HStack(spacing: 0) {
            ForEach([LapasTab.form, .day, .month], id: \.self) { item in
                Button {
                    tab = item
                } label: {
                    Text(item.title)
                        .font(.footnote.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(tab == item ? Theme.primary : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(tab == item ? Theme.primary : Color.clear).frame(height: 2)
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .background(Color.white)
        LapasBody(session: session, machine: machine, me: me, tab: $tab, date: $date) {
            reporting = machine
        }
        .id(machine.id)
    }

    private func header(_ machine: DriverMachine) -> some View {
        HStack(spacing: 10) {
            if session.system {
                Button {
                    session.leave()
                } label: {
                    Image(systemName: "house").frame(width: 36, height: 36)
                }
                .accessibilityLabel("Keliai")
            }
            Button {
                if staff { picking = true }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "truck.box")
                    Text(machine.title).lineLimit(1)
                    if let plate = machine.plate, !plate.isEmpty {
                        Text(plate)
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 5))
                    }
                    // Mechanizatoriui mašina keičiama tik per „Paskyra" (v62) — kad nepakeistų netyčia.
                    if staff { Image(systemName: "chevron.down").font(.caption) }
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .allowsHitTesting(staff)
            if staff {
                Button {
                    reviewing = true
                } label: {
                    Image(systemName: "checklist")
                        .frame(width: 36, height: 36)
                        .overlay(alignment: .topTrailing) {
                            if model.waiting > 0 {
                                Text(model.waiting > 99 ? "99+" : String(model.waiting))
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 4)
                                    .background(Theme.warning, in: Capsule())
                            }
                        }
                }
                .accessibilityLabel("Laukia patvirtinimo: \(model.waiting)")
            }
            if session.system {
                Button {
                    help = true
                } label: {
                    Image(systemName: "questionmark.circle").frame(width: 36, height: 36)
                }
                .accessibilityLabel("Kaip pildyti")
            } else {
                if canReport {
                    Button {
                        openFeedback(machine)
                    } label: {
                        Image(systemName: "plus.bubble").frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Pranešti apie klaidą ar pasiūlymą")
                }
                Button {
                    menu = true
                } label: {
                    Text(Format.initials(me.name))
                        .font(.caption.weight(.bold))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.2), in: Circle())
                }
                .accessibilityLabel("Paskyra")
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.white)
        .padding(.horizontal, 12)
        .frame(minHeight: 52)
        .background(Theme.header)
    }

    /// „Paskyra" (tik SMS lape).
    private var account: some View {
        LapasSheet(title: "Paskyra", onClose: { menu = false }) {
            Text(me.name).font(.body.weight(.semibold))
            if let phone = me.phone, !phone.isEmpty { LapasHint(phone) }
            if let machine = model.machine {
                Button {
                    menu = false
                    reporting = machine
                } label: {
                    Label("Pranešti apie mašiną", systemImage: "bubble.left")
                }
                .buttonStyle(LapasButtonStyle(kind: .ghost))
                if canReport {
                    Button {
                        menu = false
                        openFeedback(machine)
                    } label: {
                        Label("Pranešti apie programėlę · mano pranešimai", systemImage: "plus.bubble")
                    }
                    .buttonStyle(LapasButtonStyle(kind: .ghost))
                }
            }
            Button {
                menu = false
                picking = true
            } label: {
                Label("Keisti mašiną", systemImage: "truck.box")
            }
            .buttonStyle(LapasButtonStyle(kind: .ghost))
            .disabled(model.working != nil)
            if let working = model.working {
                LapasHint("Darbas su \(working.title) dar nebaigtas — pirma paspauskite „Baigti darbą“, tada galėsite keisti mašiną.")
            }
            Button {
                menu = false
                help = true
            } label: {
                Label("Kaip pildyti", systemImage: "questionmark.circle")
            }
            .buttonStyle(LapasButtonStyle(kind: .ghost))
            LapasHint("Vieta užfiksuojama tik tą akimirką, kai paspaudžiate veiksmo mygtuką („Pradėti“, „Atvykau“, „Pyliau kurą“, „Baigti“). Nuolat ji nesekama.")
            if !session.logoutError.isEmpty { ErrorBanner(message: session.logoutError) }
            Button {
                Task {
                    await session.logout()
                    if session.logoutError.isEmpty { menu = false }
                }
            } label: {
                Label("Atsijungti", systemImage: "rectangle.portrait.and.arrow.right")
            }
            .buttonStyle(LapasButtonStyle(kind: .ghost))
            Button("← Keliai") {
                menu = false
                session.leave()
            }
            .buttonStyle(LapasButtonStyle(kind: .ghost))
        }
    }
}

/// Mašinos pasirinkimas: „Mano mašinos" viršuje, paieška, užimtos mašinos žyma.
private struct LapasMachinePicker: View {
    let session: LapasSession
    let machines: [DriverMachine]
    let current: String?
    /// Personalui: kiek eilučių laukia patvirtinimo (`nil` — mechanizatorius, kortelė nerodoma).
    let waiting: Int?
    let onPick: (String) -> Void
    let onBack: (() -> Void)?
    let onReview: () -> Void
    let onHelp: () -> Void
    @State private var search = ""

    private var rows: [DriverMachine] {
        let s = search.trimmingCharacters(in: .whitespaces).lowercased()
        if s.isEmpty { return machines }
        return machines.filter { m in
            let text = "\(m.code ?? "") \(m.name) \(m.plate ?? "") \(m.typeName ?? "") \(m.operator ?? "")"
            return text.lowercased().contains(s)
        }
    }

    var body: some View {
        let mine = rows.filter { $0.mine == true }
        let others = rows.filter { $0.mine != true }
        VStack(spacing: 0) {
            HStack {
                if let onBack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left").frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Atgal")
                } else {
                    Button {
                        session.leave()
                    } label: {
                        Image(systemName: "house").frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Keliai")
                }
                Text("Pasirinkite mašiną").font(.subheadline.weight(.bold)).frame(maxWidth: .infinity)
                if !session.system, onBack == nil {
                    Button {
                        Task { await session.logout() }
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right").frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Atsijungti")
                } else {
                    Button(action: onHelp) {
                        Image(systemName: "questionmark.circle").frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Kaip pildyti")
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.white)
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .background(Theme.header)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if !session.logoutError.isEmpty { ErrorBanner(message: session.logoutError) }
                    if let waiting, onBack == nil {
                        Button(action: onReview) {
                            HStack(spacing: 10) {
                                Image(systemName: "checklist")
                                    .font(.title3)
                                    .foregroundStyle(waiting > 0 ? Theme.warning : Theme.muted)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(waiting > 0 ? "Laukia patvirtinimo: \(waiting)" : "Eilučių tvirtinimas")
                                        .font(.subheadline.weight(.bold))
                                    Text(waiting > 0 ? "Mechanizatorių užbaigti darbai jūsų objektuose"
                                        : "Šiuo metu nėra ko tvirtinti")
                                        .font(.caption)
                                        .foregroundStyle(Theme.muted)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                            }
                            .padding(12)
                            .foregroundStyle(Theme.text)
                            .background(waiting > 0 ? Theme.submittedBackground : Color.white,
                                        in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
                        }
                        .buttonStyle(.plain)
                    }
                    LapasSearch(placeholder: "Ieškoti: kodas, pavadinimas, valst. Nr.…", text: $search)
                    if !mine.isEmpty {
                        LapasLabel("Mano mašinos")
                        LapasList { ForEach(mine) { row($0) } }
                    }
                    if !others.isEmpty {
                        LapasLabel(mine.isEmpty ? "Technika" : "Kita technika")
                        LapasList { ForEach(others) { row($0) } }
                    }
                    if mine.isEmpty, others.isEmpty {
                        LapasHint("Technikos nerasta.")
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func row(_ m: DriverMachine) -> some View {
        LapasRow(on: m.id == current, action: { onPick(m.id) }) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    if let code = m.code, !code.isEmpty {
                        Text(code).font(.caption.weight(.bold)).foregroundStyle(Theme.primary)
                    }
                    Text(m.name).font(.body.weight(.medium)).lineLimit(1)
                    if let plate = m.plate, !plate.isEmpty {
                        Text(plate)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 5)
                            .background(Theme.background, in: RoundedRectangle(cornerRadius: 4))
                    }
                }
                Text([m.typeName, m.operator].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                LapasMachineWarnings(machine: m)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let busy = m.busy {
                let who = busy.by.flatMap { $0.split(separator: " ").first }.map { " \($0)" } ?? ""
                Text("dirba\(who) nuo \(DriverRules.clock(iso: busy.since))")
                    .font(.caption)
                    .foregroundStyle(Theme.submitted)
            } else if m.id == current {
                Image(systemName: "checkmark").foregroundStyle(Theme.primary)
            }
        }
    }
}

/// Vienos mašinos diena: įkėlimas ir veiksmai (bendra „Mygtukais" ir formai).
@MainActor
@Observable
final class LapasDayModel {
    let session: LapasSession
    let machine: DriverMachine
    let me: DriverMe
    let cmd: LapasCommand
    @ObservationIgnored let op = LapasOp()
    var day: DriverDay?
    var error: String?
    /// Formos juodraštis persikuria tik aiškiai: pakeitus dieną, išsaugojus arba paspaudus „Atnaujinti".
    var formKey = 0
    @ObservationIgnored private var wanted = ""
    @ObservationIgnored private var queue: Task<Void, Never>?

    init(session: LapasSession, machine: DriverMachine, me: DriverMe) {
        self.session = session
        self.machine = machine
        self.me = me
        cmd = LapasCommand(session: session)
    }

    private static func utcToday() -> String {
        String(DriverRules.iso(Date()).prefix(10))
    }

    /// Dienos įkėlimai vyksta iš eilės — grįžus iš `load`, duomenys ne senesni už kvietimo momentą.
    func load(date: String) async {
        wanted = date
        let previous = queue
        let task = Task { @MainActor in
            await previous?.value
            await self.fetch(date)
        }
        queue = task
        await task.value
    }

    private func fetch(_ date: String) async {
        guard let api = session.api, wanted == date else { return }
        // Kol diena nepasirinkta, klausiama „šiandien" serverio akimis: bet kuri data grąžina `today`.
        let probe = date.isEmpty ? Self.utcToday() : date
        do {
            let next: DriverDay = try await api.get("/api/driver/day", query: ["machineId": machine.id, "date": probe])
            guard wanted == date else { return }
            day = next
            error = nil
        } catch {
            let message = session.message(error)
            if wanted == date, day?.date != probe { self.error = message }
        }
    }

    /// Įvykis („Pradėti", „Atvykau", „Pyliau kurą", „Baigti"). Raktas tas pats, kol baigtis neaiški.
    func send(_ input: DriverEventInput, position: LapasPosition?) async -> Bool {
        guard let api = session.api, let day else { return false }
        var body = input
        let sig = body.signature
        // Diena — įvykio (žymint atgaline data — jo), ne tik „šiandien".
        let eventDay = body.at.flatMap { DriverRules.instant($0) }.map { DriverRules.day($0) } ?? day.today
        let scope = "\(body.kind)|\(eventDay)"
        if !op.scope.isEmpty, op.scope != scope || (!op.unknown && op.sig != sig) { op.renew() }
        op.sig = sig
        op.scope = scope
        body.machineId = day.machine.id
        body.clientOperationId = op.id
        if let position {
            body.lat = position.lat
            body.lng = position.lng
            body.accuracy = position.accuracy
        }
        let key = self.op
        var used = false
        let request = body
        let done = await cmd.run {
            do {
                try await api.run("POST", "/api/driver/events", body: request)
                key.unknown = false
            } catch {
                if let e = error as? APIError {
                    key.unknown = e.status == 0 || e.status >= 500
                    // Ankstesnis siuntimas tuo raktu vis dėlto buvo įrašytas: kitam bandymui — naujas raktas.
                    used = e.status == 409 && e.message.lowercased().contains("jau įrašytas")
                }
                throw error
            }
        }
        if done != nil || used { op.renew() }
        return done != nil
    }
}

/// Dienos naršymas ir skirtukų turinys.
private struct LapasBody: View {
    let session: LapasSession
    @Binding var tab: LapasTab
    @Binding var date: String
    let onReport: () -> Void
    @State private var model: LapasDayModel

    init(session: LapasSession, machine: DriverMachine, me: DriverMe, tab: Binding<LapasTab>, date: Binding<String>,
         onReport: @escaping () -> Void) {
        self.session = session
        _tab = tab
        _date = date
        self.onReport = onReport
        _model = State(initialValue: LapasDayModel(session: session, machine: machine, me: me))
    }

    private var today: String { model.day?.today ?? "" }

    var body: some View {
        Group {
            if tab == .month {
                LapasMonthTab(session: session, machine: model.machine,
                              initial: String((date.isEmpty ? today : date).prefix(7))) { picked in
                    date = picked
                    tab = .form
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        nav
                        LapasMachineWarnings(machine: model.day?.machine ?? model.machine)
                        if let day = model.day, !date.isEmpty, day.date == date {
                            if tab == .day {
                                LapasDayTab(model: model, day: day) { picked in
                                    if let picked { date = picked }
                                    tab = .form
                                }
                            }
                            // Forma lieka sukurta ir paslėpta — perjungus skirtuką surinktas tekstas nedingsta.
                            LapasFormTab(model: model, day: day)
                                .id("\(day.date).\(model.formKey)")
                                .frame(height: tab == .form ? nil : 0, alignment: .top)
                                .clipped()
                                .opacity(tab == .form ? 1 : 0)
                                .allowsHitTesting(tab == .form)
                                .accessibilityHidden(tab != .form)
                        } else if let error = model.error {
                            ErrorBanner(message: error) {
                                Task { await model.load(date: date) }
                            }
                        } else {
                            LapasLoading()
                        }
                        Button(action: onReport) {
                            Label("Pranešti apie mašiną", systemImage: "bubble.left")
                        }
                        .buttonStyle(LapasButtonStyle(kind: .ghost))
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .task(id: "\(date)|\(session.revision)") {
            await model.load(date: date)
            // Dienos pradžia — serverio „šiandien" (Vilniaus laiku), ne telefono laikrodis.
            if date.isEmpty, let today = model.day?.today { date = today }
        }
    }

    private var nav: some View {
        HStack {
            Button {
                date = DriverRules.addDays(date, -1)
            } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 40)
            }
            .disabled(date.isEmpty)
            .accessibilityLabel("Ankstesnė diena")
            Button {
                if !today.isEmpty { date = today }
            } label: {
                Text(date.isEmpty ? "…" : (date == today ? "Šiandien, \(DriverRules.md(date))" : DriverRules.dayShort(date)))
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 40)
            }
            Button {
                date = DriverRules.addDays(date, 1)
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 40)
            }
            .disabled(date.isEmpty || date >= today)
            .accessibilityLabel("Kita diena")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.text)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
    }
}
