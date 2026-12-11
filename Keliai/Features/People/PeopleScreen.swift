import KeliaiKit
import Observation
import SwiftUI

/// Lapai, atidaromi iš sąrašo eilučių, — viename ekrano lygmens `.sheet` (eilutės `List` viduje
/// gali būti perpanaudotos, todėl lapas prie jų nekabinamas).
enum PeopleSheet: Identifiable {
    case person(PeopleDayModel, FieldPerson)
    case addPerson(PeopleDayModel)
    case crewTime(PeopleDayModel)
    case machine(MachineModel, MachineHoursRow)
    case machineOperator(MachineModel, MachineHoursRow)
    case addMachine(MachineModel)
    case weekCell(WeekModel, FieldWeek.Person, Int)

    var id: String {
        switch self {
        case let .person(_, p): "person.\(p.employeeId)"
        case .addPerson: "addPerson"
        case .crewTime: "crewTime"
        case let .machine(_, m): "machine.\(m.machineId)"
        case let .machineOperator(_, m): "operator.\(m.machineId)"
        case .addMachine: "addMachine"
        case let .weekCell(_, p, i): "week.\(p.employeeId).\(i)"
        }
    }
}

@MainActor
@Observable
final class PeopleRouter {
    var sheet: PeopleSheet?
}

/// Žmonės — valandos (docs/04, pagrindinis ekranas): diena (šis objektas / mano objektai) ir savaitė.
struct PeopleScreen: View {
    @Environment(AppModel.self) private var app
    @AppStorage("field.view") private var view = "day"
    @AppStorage("field.people.scope") private var scope = "site"
    @State private var router = PeopleRouter()

    var body: some View {
        @Bindable var router = router
        DayScreen(weekly: view == "week") {
            Segmented(options: [("day", "Diena"), ("week", "Savaitė")], selection: $view)
            if view != "week" {
                Segmented(options: [("site", "Šis objektas"), ("mine", "Mano objektai")], selection: $scope)
            }
        } content: {
            if view == "week" {
                if let siteId = app.siteId { WeekGridView(siteId: siteId) }
            } else if scope == "mine" {
                MinePeopleList()
            } else if let siteId = app.siteId {
                List {
                    PeopleSiteSection(siteId: siteId, title: nil)
                    if app.has("machinery") { MachineSection(siteId: siteId).id("\(siteId)|\(app.date)") }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .refreshable { app.changed() }
            }
        }
        .environment(router)
        .sheet(item: $router.sheet) { sheet in
            PeopleSheetView(sheet: sheet).environment(app)
        }
    }
}

/// „Mano objektai": kiekvienam mano objektui — atskiras žmonių blokas.
private struct MinePeopleList: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let mine = app.sites.filter(\.mine)
        if mine.isEmpty {
            Text("Jūs nepriskirtas objektams — pasirinkite „Šis objektas“.")
                .foregroundStyle(Theme.muted)
                .padding(24)
            Spacer()
        } else {
            List {
                ForEach(mine) { site in
                    PeopleSiteSection(siteId: site.id, title: "\(site.code) · \(String(site.name.prefix(60)))")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .refreshable { app.changed() }
        }
    }
}

/// Vieno objekto dienos žmonės: suvestinė, „Kaip vakar", „Visiems", eilutės.
struct PeopleSiteSection: View {
    @Environment(AppModel.self) private var app
    @Environment(PeopleRouter.self) private var router
    let siteId: String
    let title: String?
    @State private var model = PeopleDayModel()
    @AppStorage("field.hoursMode") private var hoursMode = "time"

    private var taskKey: String { "\(siteId)|\(app.date)|\(app.revision)" }

    var body: some View {
        Section {
            summary
                .task(id: taskKey) { await model.load(app, siteId: siteId, date: app.date) }
            if let error = model.loadError, model.day == nil {
                ErrorBanner(message: error) { Task { await model.load(app, siteId: siteId, date: app.date) } }
            }
            if model.locked { NoticeText(text: "Mėnuo užrakintas — keisti negalima.") }
            if let error = model.actionError { ErrorBanner(message: error) }
            if model.day != nil {
                allRow
                ForEach(model.visible) { person in
                    PersonRow(person: person, model: model)
                }
                if model.visible.isEmpty {
                    Text("Žmonių sąraše nėra — „Pridėti žmogų“.").font(.footnote).foregroundStyle(Theme.muted)
                }
            } else if model.loadError == nil {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: {
            if let title { Text(title).font(.subheadline.bold()).foregroundStyle(Theme.text).textCase(nil) }
        } footer: {
            if model.day != nil {
                Text("Palieskite valandas · braukite kairėn, jei norite pašalinti")
            }
        }
    }

    private var summary: some View {
        let visible = model.visible
        let total = visible.reduce(0) { $0 + $1.minutes }
        let worked = visible.filter { $0.minutes > 0 }.count
        let untimed = hoursMode == "time" ? visible.filter { $0.minutes > 0 && $0.startTime == nil }.count : 0
        let canCopy = !Rules.copyCandidates(model.crew, oneSitePerDay: app.mode?.oneSitePerDay ?? false).isEmpty
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Žmonės").font(.headline)
                (Text("\(worked) iš \(visible.count) · \(Format.hours(total)) val.")
                    + (untimed > 0 ? Text(" · be laiko \(untimed)").foregroundColor(Theme.warning) : Text("")))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Button {
                Task { await model.copyPrevious(app) }
            } label: {
                Label("Kaip vakar", systemImage: "doc.on.doc").font(.footnote.weight(.semibold))
            }
            .buttonStyle(.borderless)
            .disabled(model.busy || model.locked || !canCopy)
            Button {
                router.sheet = .addPerson(model)
            } label: {
                Label("Pridėti žmogų", systemImage: "person.badge.plus").font(.footnote.weight(.semibold))
                    .labelStyle(.iconOnly)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.borderless)
            .disabled(model.busy || model.locked || model.day == nil)
            .accessibilityLabel("Pridėti žmogų")
        }
    }

    /// „Visiems: 6 7 8 9 10 0 [laikas]".
    private var allRow: some View {
        let canSetAll = model.crew.contains { !$0.isLocked }
        let off = model.busy || model.locked || !canSetAll
        let common = Rules.commonTime(model.crew)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text("Visiems:").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                ForEach([6, 7, 8, 9, 10, 0], id: \.self) { h in
                    Button("\(h)") { Task { await model.setAll(app, minutes: h * 60) } }
                        .buttonStyle(PillButtonStyle())
                        .frame(minWidth: 36)
                }
                Button {
                    router.sheet = .crewTime(model)
                } label: {
                    Label(common.map { "\($0.startTime!)–\($0.endTime!)" } ?? "Laikas", systemImage: "clock")
                }
                .buttonStyle(PillButtonStyle())
            }
        }
        .buttonStyle(.borderless)
        .disabled(off)
    }
}

/// Žmogaus eilutė („Natyvus"): avataras, vardas, pastabos, „8 val." ir valandos.
private struct PersonRow: View {
    @Environment(AppModel.self) private var app
    @Environment(PeopleRouter.self) private var router
    let person: FieldPerson
    let model: PeopleDayModel

    var body: some View {
        let p = person
        let oneSite = app.mode?.oneSitePerDay ?? false
        let off = model.isOff(p, oneSitePerDay: oneSite)
        let max = Swift.max(0, Rules.maxDayMinutes - p.elsewhereMinutes)
        HStack(spacing: 10) {
            Avatar(name: p.name, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    if p.isSelf {
                        Text("Jūs").font(.caption2.bold()).foregroundStyle(.white)
                            .padding(.horizontal, 5).background(Theme.primary, in: Capsule())
                    }
                    Text(p.name).font(.subheadline.weight(.medium)).lineLimit(1)
                }
                if let company = p.company {
                    Text(company).font(.caption2).foregroundStyle(Theme.muted)
                }
                ForEach(notes(p), id: \.self) { note in
                    Text(note).font(.caption2).foregroundStyle(Theme.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if p.minutes != 480 {
                Button("8 val.") { Task { await model.setHours(app, p.employeeId, 480) } }
                    .buttonStyle(PillButtonStyle())
                    .disabled(off || max < 480)
                    .accessibilityLabel("\(p.isSelf ? "Jūs" : p.name): įrašyti 8 valandas")
            }
            Button {
                router.sheet = .person(model, p)
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(p.minutes > 0 ? Format.hours(p.minutes) : "—").font(.title3.bold()).monospacedDigit()
                    Text("val.").font(.caption2)
                }
                .frame(minWidth: 60, minHeight: 40)
                .foregroundStyle(Theme.text)
                .background(Theme.highlight, in: RoundedRectangle(cornerRadius: 10))
            }
            .disabled(off)
            .accessibilityLabel("\(p.isSelf ? "Jūs" : p.name): \(Format.hours(p.minutes)) val., pasirinkti valandas")
        }
        .buttonStyle(.borderless)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !p.isSelf && !model.busy && !model.locked && !p.isLocked {
                Button("Pašalinti") { Task { await model.remove(app, p) } }
                    .tint(Theme.header)
            }
        }
    }

    private func notes(_ p: FieldPerson) -> [String] {
        var out: [String] = []
        if let s = p.startTime, let e = p.endTime { out.append("\(s)–\(e)") }
        if !p.elsewhere.isEmpty {
            out.append("kitur \(p.elsewhere.map(\.siteCode).joined(separator: ", ")) · \(Format.hours(p.elsewhereMinutes)) val.")
        }
        if p.isLocked {
            out.append(p.status == "APPROVED" ? "patvirtinta" : "pateikta tvirtinti")
        } else if p.previousMinutes > 0 {
            out.append("vakar \(Format.hours(p.previousMinutes)) val.")
        }
        if let moved = p.moved { out.append(moved.note) }
        return out
    }
}

/// Visi ekrano lapai.
private struct PeopleSheetView: View {
    @Environment(AppModel.self) private var app
    let sheet: PeopleSheet

    var body: some View {
        switch sheet {
        case let .person(model, p):
            let oneSite = app.mode?.oneSitePerDay ?? false
            HoursSheet(title: p.isSelf ? "Jūs" : p.name, minutes: p.minutes, elsewhereMinutes: p.elsewhereMinutes,
                       disabled: model.locked || p.isLocked || (!p.isSelf && oneSite && !p.elsewhere.isEmpty),
                       withTimes: true, startTime: p.startTime, endTime: p.endTime) { minutes, times in
                Task { await model.setHours(app, p.employeeId, minutes, times) }
            }
        case let .addPerson(model):
            AddPersonSheet(candidates: model.addable) { id in
                Task { await model.add(app, id) }
            }
        case let .crewTime(model):
            CrewTimeSheet(model: model)
        case let .machine(model, m):
            HoursSheet(title: m.title, minutes: m.minutes, elsewhereMinutes: m.elsewhereMinutes,
                       limit: Rules.maxMachineDayMinutes, disabled: model.locked) { minutes, _ in
                Task { await model.save(app, m.machineId, minutes: minutes) }
            }
        case let .machineOperator(model, m):
            OperatorSheet(model: model, machine: m)
        case let .addMachine(model):
            AddMachineSheet(model: model)
        case let .weekCell(model, person, index):
            let cell = person.cells[index]
            HoursSheet(title: "\(person.name) · \(LocalDate(cell.date)?.headerTitle ?? cell.date)",
                       minutes: cell.minutes, elsewhereMinutes: cell.elsewhereMinutes,
                       disabled: !model.canEdit(person, index, oneSitePerDay: app.mode?.oneSitePerDay ?? false)) { minutes, _ in
                Task { await model.setHours(app, person.employeeId, index, minutes) }
            }
        }
    }
}

/// „Darbo laikas visiems": tas pats laikas visai brigadai, valandos apskaičiuojamos.
private struct CrewTimeSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let model: PeopleDayModel

    var body: some View {
        let common = Rules.commonTime(model.crew)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Brigados valandos apskaičiuojamos iš darbo laiko. Pateikti įrašai lieka nepakeisti.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    TimeRangePicker(startTime: common?.startTime, endTime: common?.endTime,
                                    minutes: common?.minutes ?? 0, max: Rules.maxDayMinutes,
                                    disabled: model.busy,
                                    saveLabel: "Įrašyti visiems (\(model.setAllCount(app, minutes: common?.minutes ?? 480)))") { minutes, start, end in
                        Task { await model.setAll(app, minutes: minutes, times: .set(start: start, end: end)) }
                        dismiss()
                    }
                }
                .padding(16)
            }
            .navigationTitle("Darbo laikas visiems")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() } } }
        }
        .presentationDetents([.large])
    }
}

/// „Pridėti žmogų": kiti darbuotojai ir paslėpti; pasirinkus — 8 val.
struct AddPersonSheet: View {
    @Environment(\.dismiss) private var dismiss
    let candidates: [FieldPersonRef]
    let onPick: (String) -> Void
    @State private var search = ""

    var body: some View {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        let list = candidates.filter { q.isEmpty || $0.name.lowercased().contains(q) || ($0.company ?? "").lowercased().contains(q) }
        let own = list.filter { $0.company == nil }
        let others = list.filter { $0.company != nil }
        NavigationStack {
            List {
                if !own.isEmpty {
                    Section("Savi darbuotojai") { ForEach(own) { row($0) } }
                }
                if !others.isEmpty {
                    Section("Kitų įmonių žmonės") { ForEach(others) { row($0) } }
                }
                if list.isEmpty {
                    Text("Nerasta.").foregroundStyle(Theme.muted)
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ieškoti…")
            .navigationTitle("Pridėti žmogų")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() } } }
        }
    }

    private func row(_ p: FieldPersonRef) -> some View {
        Button {
            onPick(p.employeeId)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                Avatar(name: p.name, size: 30)
                VStack(alignment: .leading) {
                    Text(p.name).foregroundStyle(Theme.text)
                    if let company = p.company { Text(company).font(.caption).foregroundStyle(Theme.muted) }
                }
                Spacer()
                Text("8 val.").font(.caption.bold()).foregroundStyle(Theme.primary)
            }
        }
    }
}
