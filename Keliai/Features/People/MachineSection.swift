import KeliaiKit
import SwiftUI

/// „Technika" po žmonėmis (tik „Šis objektas", modulis `machinery`): valandos ir operatorius.
struct MachineSection: View {
    @Environment(AppModel.self) private var app
    @Environment(PeopleRouter.self) private var router
    let siteId: String
    @State private var model = MachineModel()

    private var taskKey: String { "\(siteId)|\(app.date)|\(app.revision)" }

    var body: some View {
        if !model.unavailable {
            Section {
                header
                    .task(id: taskKey) { await model.load(app, siteId: siteId, date: app.date) }
                if let error = model.loadError, model.day == nil {
                    ErrorBanner(message: error) { Task { await model.load(app, siteId: siteId, date: app.date) } }
                }
                if let error = model.actionError { ErrorBanner(message: error) }
                if let notice = model.notice { NoticeText(text: notice) }
                ForEach(model.visible) { m in
                    MachineRow(machine: m, model: model)
                }
                if model.day != nil {
                    if model.visible.isEmpty {
                        Text("Technikos šiai dienai nėra.").font(.footnote).foregroundStyle(Theme.muted)
                    }
                    Button {
                        router.sheet = .addMachine(model)
                    } label: {
                        Label("Kita mašina", systemImage: "plus")
                    }
                    .disabled(model.busy || model.locked)
                    Toggle("Kartu įrašyti operatoriaus valandas žiniaraštyje", isOn: Binding(
                        get: { model.operatorHours }, set: { model.operatorHours = $0 }))
                        .font(.footnote)
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: "truck.box").foregroundStyle(Theme.primary)
            Text("Technika").font(.headline)
            Spacer()
            if model.total > 0 {
                Text("\(Format.hours(model.total)) val.").font(.subheadline.weight(.semibold)).monospacedDigit()
            }
        }
    }
}

private struct MachineRow: View {
    @Environment(AppModel.self) private var app
    @Environment(PeopleRouter.self) private var router
    let machine: MachineHoursRow
    let model: MachineModel

    var body: some View {
        let m = machine
        let off = model.busy || model.locked
        let max = Swift.max(0, Rules.maxMachineDayMinutes - m.elsewhereMinutes)
        HStack(spacing: 10) {
            Avatar(name: m.name, size: 30, symbol: "truck.box")
            VStack(alignment: .leading, spacing: 2) {
                Text(m.title).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(subtitle(m)).font(.caption2).foregroundStyle(Theme.muted).lineLimit(2)
                Button {
                    router.sheet = .machineOperator(model, m)
                } label: {
                    Label(model.operatorLabel(m), systemImage: "person.crop.circle")
                        .font(.caption.weight(.medium))
                }
                .disabled(off || m.withOperator)
            }
            Spacer(minLength: 4)
            if m.minutes != 480 {
                Button("8 val.") { Task { await model.save(app, m.machineId, minutes: 480) } }
                    .buttonStyle(PillButtonStyle())
                    .disabled(off || max < 480)
            }
            Button {
                router.sheet = .machine(model, m)
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(m.minutes > 0 ? Format.hours(m.minutes) : "—").font(.title3.bold()).monospacedDigit()
                    Text("val.").font(.caption2)
                }
                .frame(minWidth: 60, minHeight: 40)
                .foregroundStyle(Theme.text)
                .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 10))
            }
            .disabled(off)
        }
        .buttonStyle(.borderless)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !off {
                Button("Pašalinti") { Task { await model.remove(app, m) } }
                    .tint(Theme.header)
            }
        }
    }

    private func subtitle(_ m: MachineHoursRow) -> String {
        var parts = [m.typeName]
        if !m.assigned { parts.append("nepaskirta") }
        if !m.elsewhere.isEmpty {
            parts.append("kitur \(m.elsewhere.map(\.siteCode).joined(separator: ", ")) \(Format.hours(m.elsewhereMinutes)) val.")
        }
        return parts.joined(separator: " · ")
    }
}

/// Operatoriaus pasirinkimas: be operatoriaus, šiandien šiame objekte, kiti mechanizatoriai.
struct OperatorSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let model: MachineModel
    let machine: MachineHoursRow

    var body: some View {
        let people = model.day?.people ?? []
        let here = people.filter(\.here)
        let others = people.filter { !$0.here }
        NavigationStack {
            List {
                Button("Be operatoriaus") { pick(.none) }
                if !here.isEmpty {
                    Section("Šiandien šiame objekte") { ForEach(here) { row($0) } }
                }
                if !others.isEmpty {
                    Section("Kiti mechanizatoriai") { ForEach(others) { row($0) } }
                }
            }
            .navigationTitle(machine.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() } } }
        }
    }

    private func row(_ p: MachinePerson) -> some View {
        Button {
            pick(.person(p.id))
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(p.name).foregroundStyle(Theme.text)
                    if let title = p.jobTitle ?? p.company {
                        Text(title).font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                Spacer()
                if p.id == machine.defaultOperator?.id {
                    Text("nuolatinis").font(.caption).foregroundStyle(Theme.muted)
                }
                if p.id == machine.operator?.id {
                    Image(systemName: "checkmark").foregroundStyle(Theme.primary)
                }
            }
        }
    }

    private func pick(_ patch: OperatorPatch) {
        Task { await model.chooseOperator(app, machine, patch) }
        dismiss()
    }
}

/// „+ Kita mašina": paslėptos ir kitos mašinos; pasirinkus — 8 val.
struct AddMachineSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let model: MachineModel
    @State private var search = ""

    var body: some View {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        let list = model.addable.filter {
            q.isEmpty || $0.title.lowercased().contains(q) || $0.typeName.lowercased().contains(q)
                || ($0.plate ?? "").lowercased().contains(q)
        }
        NavigationStack {
            List {
                ForEach(list) { m in
                    Button {
                        Task { await model.add(app, m.machineId) }
                        dismiss()
                    } label: {
                        VStack(alignment: .leading) {
                            Text(m.title).foregroundStyle(Theme.text)
                            Text([m.typeName, m.plate].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
                if list.isEmpty { Text("Nerasta.").foregroundStyle(Theme.muted) }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ieškoti…")
            .navigationTitle("Kita mašina")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() } } }
        }
    }
}
