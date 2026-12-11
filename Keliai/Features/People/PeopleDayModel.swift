import KeliaiKit
import Observation
import SwiftUI

/// Vieno objekto dienos žmonės (`GET /api/field/day`) ir veiksmai su jais (`PUT /api/timesheet/cell`).
@MainActor
@Observable
final class PeopleDayModel {
    var day: FieldDay?
    var loadError: String?
    var actionError: String?
    var busy = false
    private(set) var siteId = ""
    private(set) var date = LocalDate.today()
    private(set) var hidden: Set<String> = []

    private var hiddenKey: String { "field.hidden.\(siteId).\(date)" }

    func load(_ app: AppModel, siteId: String, date: LocalDate) async {
        if self.siteId != siteId || self.date != date {
            self.siteId = siteId
            self.date = date
            day = nil
            actionError = nil
            hidden = Prefs.hidden("field.hidden.\(siteId).\(date)")
        }
        do {
            let next: FieldDay = try await app.api.get("/api/field/day",
                                                        query: ["siteId": siteId, "date": date.description])
            guard self.siteId == siteId, self.date == date else { return }
            day = next
            loadError = nil
        } catch {
            if Task.isCancelled { return }
            app.handle(error)
            loadError = Self.message(error)
        }
    }

    static func message(_ error: Error) -> String {
        (error as? APIError)?.message ?? error.localizedDescription
    }

    // MARK: - Sąrašas

    private func isHidden(_ p: FieldPerson) -> Bool { hidden.contains(p.employeeId) && p.minutes == 0 }

    /// Savo eilutė pirma, tada brigada (savos įmonės — pirma), be paslėptų.
    var visible: [FieldPerson] {
        guard let day else { return [] }
        let me = day.people.filter(\.isSelf)
        let crew = day.people.filter { !$0.isSelf && !isHidden($0) }
        let own = crew.filter { $0.company == nil }
        let others = crew.filter { $0.company != nil }
        return me + own + others
    }

    var crew: [FieldPerson] { visible.filter { !$0.isSelf } }

    /// „Pridėti žmogų": kiti darbuotojai ir šiandien paslėpti.
    var addable: [FieldPersonRef] {
        guard let day else { return [] }
        let hiddenPeople = day.people.filter { !$0.isSelf && isHidden($0) }
            .map { FieldPersonRef(employeeId: $0.employeeId, name: $0.name, company: $0.company) }
        return day.otherPeople + hiddenPeople
    }

    var locked: Bool { day?.locked ?? false }

    // MARK: - Įrašymas

    /// Vieno žmogaus valandos; grąžina klaidos tekstą arba `nil`. Rodoma iš karto, nepavykus — grąžinama.
    private func write(_ app: AppModel, _ employeeId: String, _ minutes: Int, _ times: TimePatch) async -> String? {
        let before = day
        if var d = day, let i = d.people.firstIndex(where: { $0.employeeId == employeeId }) {
            d.people[i].minutes = minutes
            switch times {
            case .keep: break
            case .clear:
                d.people[i].startTime = nil
                d.people[i].endTime = nil
            case let .set(start, end):
                d.people[i].startTime = start
                d.people[i].endTime = end
            }
            day = d
        }
        do {
            let _: CellResult = try await app.api.send(
                "PUT", "/api/timesheet/cell",
                body: CellInput(employeeId: employeeId, siteId: siteId, workDate: date.description,
                                durationMinutes: minutes, times: times))
            return nil
        } catch {
            day = before
            app.handle(error)
            return Self.message(error)
        }
    }

    @discardableResult
    func setHours(_ app: AppModel, _ employeeId: String, _ minutes: Int, _ times: TimePatch = .keep) async -> Bool {
        busy = true
        actionError = nil
        defer { busy = false }
        if let error = await write(app, employeeId, minutes, times) {
            actionError = error
            return false
        }
        app.changed()
        return true
    }

    /// Keli žmonės po vieną; nepavykusieji parodomi kartu („Neįrašyta 1 iš 3: …").
    private func setMany(_ app: AppModel, _ todo: [FieldPerson],
                         _ each: (FieldPerson) -> (Int, TimePatch)) async {
        guard !todo.isEmpty else { return }
        busy = true
        actionError = nil
        defer { busy = false }
        var failed: [String] = []
        for p in todo {
            let (minutes, times) = each(p)
            if let error = await write(app, p.employeeId, minutes, times) { failed.append("\(p.name) — \(error)") }
        }
        if !failed.isEmpty {
            actionError = "Neįrašyta \(failed.count) iš \(todo.count): \(failed.joined(separator: "; "))"
        }
        app.changed()
    }

    /// „Kaip vakar": vakarykštės valandos ir, jei buvo, darbo laikas.
    func copyPrevious(_ app: AppModel) async {
        let todo = Rules.copyCandidates(crew, oneSitePerDay: app.mode?.oneSitePerDay ?? false)
        await setMany(app, todo) { p in
            if let s = p.previousStartTime, let e = p.previousEndTime { return (p.previousMinutes, .set(start: s, end: e)) }
            return (p.previousMinutes, .keep)
        }
    }

    /// „Visiems": tos pačios valandos (ir darbo laikas, jei nurodytas) visai matomai brigadai.
    func setAll(_ app: AppModel, minutes: Int, times: TimePatch = .keep) async {
        let todo = Rules.setAllCandidates(crew, minutes: minutes, oneSitePerDay: app.mode?.oneSitePerDay ?? false)
        await setMany(app, todo) { _ in (minutes, times) }
    }

    func setAllCount(_ app: AppModel, minutes: Int) -> Int {
        Rules.setAllCandidates(crew, minutes: minutes, oneSitePerDay: app.mode?.oneSitePerDay ?? false).count
    }

    /// Pašalinimas iš dienos sąrašo: jei įrašyta valandų — pirma 0, ir tik pavykus slepiama.
    func remove(_ app: AppModel, _ p: FieldPerson) async {
        if p.minutes > 0, !(await setHours(app, p.employeeId, 0, .keep)) { return }
        hidden.insert(p.employeeId)
        Prefs.setHidden(hiddenKey, hidden)
    }

    /// Pridėtas žmogus rodomas ir jam įrašoma 8 val.
    func add(_ app: AppModel, _ employeeId: String) async {
        if hidden.remove(employeeId) != nil { Prefs.setHidden(hiddenKey, hidden) }
        await setHours(app, employeeId, 480, .keep)
    }

    /// Žmogaus eilutė neaktyvi: užimta, pateikta, užrakinta arba dirba kitur (vienas objektas per dieną).
    func isOff(_ p: FieldPerson, oneSitePerDay: Bool) -> Bool {
        busy || locked || p.isLocked || (!p.isSelf && oneSitePerDay && !p.elsewhere.isEmpty)
    }
}
