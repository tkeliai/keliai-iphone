import KeliaiKit
import Observation
import SwiftUI

/// Technikos valandos objekte dienai (`GET/PUT /api/machinery/hours`, modulis `machinery`).
@MainActor
@Observable
final class MachineModel {
    var day: MachineHoursDay?
    var loadError: String?
    var actionError: String?
    var notice: String?
    var busy = false
    /// Modulis išjungtas arba nėra teisės — sekcija nerodoma.
    var unavailable = false
    private(set) var siteId = ""
    private(set) var date = LocalDate.today()
    private(set) var hidden: Set<String> = []
    /// Operatorius, pasirinktas mašinai be įrašo — siunčiamas kartu su valandomis.
    private(set) var pending: [String: OperatorPatch] = [:]

    var operatorHours = Prefs.bool("machine.operatorHours", default: true) {
        didSet { Prefs.set("machine.operatorHours", operatorHours) }
    }

    private var hiddenKey: String { "machine.hidden.\(siteId).\(date)" }

    func load(_ app: AppModel, siteId: String, date: LocalDate) async {
        if self.siteId != siteId || self.date != date {
            self.siteId = siteId
            self.date = date
            day = nil
            notice = nil
            actionError = nil
            pending = [:]
            hidden = Prefs.hidden("machine.hidden.\(siteId).\(date)")
        }
        do {
            let next: MachineHoursDay = try await app.api.get("/api/machinery/hours",
                                                               query: ["siteId": siteId, "date": date.description])
            guard self.siteId == siteId, self.date == date else { return }
            day = next
            loadError = nil
            unavailable = false
        } catch let error as APIError where error.status == 404 || error.status == 403 {
            unavailable = true
        } catch {
            if Task.isCancelled { return }
            app.handle(error)
            loadError = PeopleDayModel.message(error)
        }
    }

    var visible: [MachineHoursRow] {
        (day?.machines ?? []).filter { !(hidden.contains($0.machineId) && $0.minutes == 0) }
    }

    var total: Int { visible.reduce(0) { $0 + $1.minutes } }

    var locked: Bool { day?.locked ?? false }

    func operatorLabel(_ m: MachineHoursRow) -> String {
        if m.withOperator { return "nuomotojo operatorius" }
        if m.minutes > 0 { return m.operator?.name ?? "be operatoriaus" }
        switch pending[m.machineId] {
        case let .person(id)?: return day?.people.first { $0.id == id }?.name ?? "be operatoriaus"
        case .none?: return "be operatoriaus"
        default: return m.defaultOperator?.name ?? "pasirinkti operatorių"
        }
    }

    @discardableResult
    func save(_ app: AppModel, _ machineId: String, minutes: Int, operator op: OperatorPatch? = nil) async -> Bool {
        busy = true
        actionError = nil
        notice = nil
        defer { busy = false }
        let patch = op ?? pending[machineId] ?? .keep
        do {
            let result: MachineHoursResult = try await app.api.send(
                "PUT", "/api/machinery/hours",
                body: MachineHoursInput(machineId: machineId, siteId: siteId, date: date.description, minutes: minutes,
                                        operator: patch, operatorHours: operatorHours))
            day = result.day
            pending[machineId] = nil
            switch result.operatorEntry {
            case "created": notice = "Operatoriaus valandos įrašytos ir žiniaraštyje."
            case "none", "exists", "": break
            default: notice = "Operatoriaus valandos neįrašytos: \(result.operatorEntry)"
            }
            app.changed()
            return true
        } catch {
            app.handle(error)
            actionError = PeopleDayModel.message(error)
            return false
        }
    }

    /// Operatoriaus pasirinkimas: įrašytai mašinai — iš karto, kitai — kartu su valandomis.
    func chooseOperator(_ app: AppModel, _ m: MachineHoursRow, _ patch: OperatorPatch) async {
        if m.minutes > 0 {
            await save(app, m.machineId, minutes: m.minutes, operator: patch)
        } else {
            pending[m.machineId] = patch
        }
    }

    func remove(_ app: AppModel, _ m: MachineHoursRow) async {
        if m.minutes > 0, !(await save(app, m.machineId, minutes: 0)) { return }
        hidden.insert(m.machineId)
        Prefs.setHidden(hiddenKey, hidden)
    }

    /// „+ Kita mašina": rodoma ir įrašoma 8 val. (jei dar neįrašyta).
    func add(_ app: AppModel, _ machineId: String) async {
        let has = day?.machines.first { $0.machineId == machineId }?.minutes ?? 0
        if has == 0, !(await save(app, machineId, minutes: 480)) { return }
        if hidden.remove(machineId) != nil { Prefs.setHidden(hiddenKey, hidden) }
    }

    /// Mašinos, kurias galima pridėti: kitos ir šiandien paslėptos (naujausios — pirma).
    var addable: [MachineOther] {
        guard let day else { return [] }
        let hiddenRows = day.machines.filter { hidden.contains($0.machineId) && $0.minutes == 0 }
            .map { MachineOther(machineId: $0.machineId, code: $0.code, name: $0.name, plate: nil, typeName: $0.typeName,
                                recent: true) }
        let others = day.others.sorted { ($0.recent ?? false) && !($1.recent ?? false) }
        return hiddenRows + others
    }
}
