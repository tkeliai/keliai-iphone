import KeliaiKit
import SwiftUI

private struct LapasPendingGroup: Identifiable {
    let id: String
    let trips: [DriverTrip]
}

/// Darbų vadovo ekranas (v63): užbaigtos žiniaraščio eilutės, laukiančios patvirtinimo.
struct LapasPendingScreen: View {
    let session: LapasSession
    let onBack: () -> Void
    @State private var cmd: LapasCommand
    @State private var data: DriverPending?
    @State private var error: String?
    @State private var all = false
    @State private var returning: DriverTrip?
    @State private var showReturned = false

    init(session: LapasSession, onBack: @escaping () -> Void) {
        self.session = session
        self.onBack = onBack
        _cmd = State(initialValue: LapasCommand(session: session))
    }

    private func load() async {
        guard let api = session.api else { return }
        do {
            data = try await api.get("/api/driver/pending", as: DriverPending.self)
            error = nil
        } catch {
            let message = session.message(error)
            if data == nil { self.error = message }
        }
    }

    /// Kas neturi savo objektų (vadovas, administratorius) — iš karto mato visas; darbų vadovas — savo.
    private func shown(_ list: [DriverTrip], _ d: DriverPending) -> [DriverTrip] {
        list.filter { all || !d.own || $0.mine == true }
    }

    private func groups(_ rows: [DriverTrip]) -> [LapasPendingGroup] {
        var order: [String] = []
        var by: [String: [DriverTrip]] = [:]
        for t in rows {
            if by[t.date] == nil { order.append(t.date) }
            by[t.date, default: []].append(t)
        }
        return order.map { LapasPendingGroup(id: $0, trips: by[$0] ?? []) }
    }

    private func confirm(_ list: [DriverTrip]) {
        guard let api = session.api else { return }
        let body = DriverConfirmManyInput(trips: list.map { DriverStampRef(id: $0.id, stamp: $0.stamp ?? "") })
        Task {
            let next = await cmd.run {
                try await api.send("POST", "/api/driver/pending/confirm", body: body, as: DriverPending.self)
            }
            if let next {
                data = next
            } else {
                await load()
            }
        }
    }

    private func machineText(_ t: DriverTrip) -> String {
        t.machine?.plate ?? t.machine?.name ?? ""
    }

    var body: some View {
        // Vienu paspaudimu — ne daugiau kaip serveris priima; likusios atsiras sąraše po patvirtinimo.
        let rows = data.map { shown($0.trips, $0) } ?? []
        let batch = Array(rows.filter { $0.canConfirm == true }.prefix(DriverRules.pendingLimit))
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Atgal")
                Text("Laukia patvirtinimo").font(.subheadline.weight(.bold)).frame(maxWidth: .infinity)
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 8)
            .foregroundStyle(Color.white)
            .background(Theme.header)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let data {
                        content(data, rows)
                    } else if let error {
                        ErrorBanner(message: error) {
                            Task { await load() }
                        }
                    } else {
                        LapasLoading()
                    }
                }
                .padding(16)
            }
            if batch.count > 1 {
                Button {
                    confirm(batch)
                } label: {
                    Label("Tvirtinti visas · \(batch.count)", systemImage: "checkmark.circle")
                }
                .buttonStyle(LapasButtonStyle(kind: .go))
                .disabled(cmd.busy)
                .padding(16)
            }
        }
        .background(Theme.background)
        .task(id: session.revision) {
            await load()
            // Kaip veb (`refetchInterval: 60_000`): sąrašas atnaujinamas kas minutę.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if Task.isCancelled { break }
                await load()
            }
        }
        .sheet(item: $returning) { row in
            // Grąžinimo lange — šviežia eilutė (su dabartiniu antspaudu).
            let fresh = data?.trips.first(where: { $0.id == row.id })
            LapasReturnSheet(session: session, row: row, changed: fresh == nil || fresh?.stamp != row.stamp,
                             onStale: { Task { await load() } },
                             onClose: { returning = nil },
                             onDone: { next in
                                 data = next
                                 returning = nil
                                 session.changed()
                             })
        }
    }

    @ViewBuilder private func content(_ d: DriverPending, _ rows: [DriverTrip]) -> some View {
        let onlyAll = !d.own
        let returned = shown(d.returned, d)
        let changed = shown(d.changedDocuments ?? [], d)
        if !onlyAll {
            LapasSeg(options: [(false, "Mano objektai · \(d.mine)"), (true, "Visos · \(d.total)")], selection: all) {
                all = $0
            }
        }
        if let error = cmd.error { ErrorBanner(message: error) }
        if rows.isEmpty {
            LapasCard {
                Image(systemName: "checkmark.circle").font(.largeTitle).foregroundStyle(Theme.done)
                Text(!onlyAll && !all ? "Jūsų objektuose viskas patvirtinta" : "Viskas patvirtinta").font(.headline)
                LapasHint("Kai mechanizatorius užbaigs darbą jūsų objekte, eilutė atsiras čia — gausite pranešimą, jei jie įjungti („Priminimai“).")
            }
        }
        ForEach(groups(rows)) { group in
            LapasLabel((group.id == d.today ? "Šiandien" : DriverRules.dayShort(group.id)) + " · \(group.trips.count)")
            ForEach(group.trips) { t in
                card(t)
            }
        }
        if !changed.isEmpty {
            LapasLabel("Patvirtintos eilutės su pakeistu važtaraščiu")
            ForEach(changed) { t in
                LapasCard {
                    Text("\(DriverRules.dayShort(t.date)) · \(machineText(t))").font(.subheadline)
                    Text(DriverRules.pendingRoute(t)).font(.subheadline)
                    LapasTripStatus(trip: t)
                }
            }
        }
        if !returned.isEmpty {
            Button {
                showReturned.toggle()
            } label: {
                Label("Grąžinta taisyti · \(returned.count)", systemImage: "arrow.uturn.backward")
                    .font(.footnote.weight(.semibold))
            }
            .buttonStyle(.borderless)
            if showReturned {
                LapasList {
                    ForEach(returned) { t in
                        returnedRow(t)
                    }
                }
            }
        }
    }

    private func returnedRow(_ t: DriverTrip) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(DriverRules.dayShort(t.date)) · \(machineText(t))").font(.subheadline.weight(.medium)).lineLimit(1)
            Text("\(DriverRules.pendingRoute(t)) · \(t.driver ?? "—")").font(.caption).foregroundStyle(Theme.muted)
                .lineLimit(1)
            Text("„\(t.returned?.note ?? "")“").font(.caption).foregroundStyle(Theme.error)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
    }

    private func card(_ t: DriverTrip) -> some View {
        let plate = t.machine?.plate ?? t.machine?.code ?? ""
        let facts = DriverRules.pendingFacts(t).joined(separator: " · ")
        let manager = t.manager ?? ""
        return LapasCard {
            HStack(spacing: 6) {
                if !plate.isEmpty {
                    Text(plate)
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.border))
                }
                Text(t.machine?.name ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if t.mine != true, !manager.isEmpty {
                    Text("DV \(manager)").font(.caption).foregroundStyle(Theme.muted)
                }
            }
            Label(DriverRules.pendingRoute(t), systemImage: "mappin.and.ellipse").font(.subheadline)
            Label(t.driver ?? "—", systemImage: "person").font(.footnote).foregroundStyle(Theme.muted)
            Label(facts.isEmpty ? "—" : facts, systemImage: "clock").font(.footnote.weight(.semibold))
            if t.canConfirm == true {
                HStack(spacing: 8) {
                    Button {
                        cmd.clearError()
                        returning = t
                    } label: {
                        Label("Grąžinti", systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(LapasButtonStyle(small: true))
                    .disabled(cmd.busy)
                    Button {
                        confirm([t])
                    } label: {
                        Label("Tvirtinti", systemImage: "checkmark.circle")
                    }
                    .buttonStyle(LapasButtonStyle(kind: .go, small: true))
                    .disabled(cmd.busy)
                }
            } else {
                Text("Tvirtina " + (manager.isEmpty ? "administratorius" : "DV " + manager))
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
    }
}

/// „Grąžinti taisyti": priežastis mechanizatoriui.
struct LapasReturnSheet: View {
    let session: LapasSession
    let row: DriverTrip
    /// Eilutė po lango atidarymo pakeista (ar jos nebėra): grąžinama tik tai, kas matyta.
    let changed: Bool
    let onStale: () -> Void
    let onClose: () -> Void
    let onDone: (DriverPending) -> Void
    @State private var note = ""
    @State private var busy = false
    @State private var error: String?

    private let reasons = [
        "Per daug valandų",
        "Ne tas objektas",
        "Tą dieną čia nedirbo",
        "Patikslinkite ridą / motovalandas",
    ]

    private var trimmed: String { note.trimmingCharacters(in: .whitespaces) }

    private var summary: String {
        var text = "\(DriverRules.dayShort(row.date)) · \(row.machine?.plate ?? row.machine?.name ?? "") · "
        text += DriverRules.pendingRoute(row)
        if let driver = row.driver, !driver.isEmpty { text += " · \(driver)" }
        return text
    }

    private func send() {
        guard let api = session.api, !busy else { return }
        let body = DriverReturnInput(stamp: row.stamp ?? "", note: trimmed)
        let path = "/api/driver/trips/\(row.id)/return"
        busy = true
        error = nil
        Task {
            do {
                let next = try await api.send("POST", path, body: body, as: DriverPending.self)
                onDone(next)
            } catch {
                self.error = session.message(error)
                busy = false
                onStale()
            }
        }
    }

    var body: some View {
        LapasSheet(title: "Grąžinti taisyti", doneLabel: "Atšaukti", onClose: onClose) {
            LapasHint(summary)
            if let error { ErrorBanner(message: error) }
            if changed {
                NoticeText(text: "Eilutė ką tik pakeista arba dėl jos jau nuspręsta — uždarykite šį langą ir peržiūrėkite atnaujintą sąrašą.")
            }
            LapasLabel("Ką pataisyti?")
            LapasFlow {
                ForEach(reasons, id: \.self) { r in
                    LapasChip(title: r, on: note == r) { note = r }
                }
            }
            LapasField(label: "Arba savo žodžiais", text: $note,
                       hint: "Mechanizatorius tai matys prie eilutės ir galės ją pataisyti.",
                       placeholder: "pvz. dirbo iki 15 val., ne iki 17")
        } footer: {
            Button {
                send()
            } label: {
                Label("Grąžinti mechanizatoriui", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(LapasButtonStyle(kind: .stop))
            .disabled(busy || changed || trimmed.count < 2 || trimmed.count > DriverRules.returnNoteMax)
        }
    }
}
