import Foundation
import Testing
@testable import KeliaiKit

private func json(_ value: some Encodable) throws -> [String: Any] {
    let data = try JSONEncoder().encode(value)
    return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
}

@Suite struct MachineryTests {
    @Test func daysLabel() {
        #expect(WeekMask.label(WeekMask.workWeek) == "Pr–Pn")
        #expect(WeekMask.label(0b0010111) == "Pr–Tr, Pn")
        #expect(WeekMask.label(0b0100000) == "Št")
        #expect(WeekMask.label(0) == "")
    }

    @Test func needInputSendsNullType() throws {
        let people = try json(NeedInput(siteId: "s", week: "2026-12-07", typeId: nil, quantity: 2))
        #expect(people["typeId"] is NSNull)
        #expect(people["noteOnly"] as? Bool == false)
        #expect(people["note"] == nil)
        #expect(people["days"] == nil)
        let note = try json(NeedInput(siteId: "s", week: "2026-12-07", typeId: "t", quantity: 1, note: "volas"))
        #expect(note["noteOnly"] as? Bool == true)
        #expect(note["note"] as? String == "volas")
    }

    @Test func coverCountsWorstDay() {
        let week = "2026-12-07"
        let a = [WeekAssignment(week: week, siteId: "s", days: WeekMask.workWeek)]
        let partial = [WeekAssignment(week: week, siteId: "s", days: 0b0000011)]
        let board = MachineryBoard(
            weeks: [week], types: [MachineryType(id: "t", name: "Ekskavatorius")],
            machines: [
                BoardMachine(id: "m1", typeId: "t", name: "A", assignments: a),
                BoardMachine(id: "m2", typeId: "t", name: "B", assignments: partial),
                BoardMachine(id: "m3", typeId: "t", name: "C", status: "REPAIR", assignments: a),
            ],
            sites: [MachinerySite(id: "s", code: "1", name: "Objektas")],
            needs: [ResourceNeed(siteId: "s", week: week, typeId: "t", quantity: 2)],
            employees: [BoardEmployee(id: "e", name: "Vardas", assignments: partial)])
        let cover = MachineryRules.cover(board, siteId: "s", week: week, today: "2026-12-08")
        #expect(cover.types.count == 1)
        #expect(cover.types[0].need == 2)
        // Blogiausia poreikio diena: trečiadienį dirba tik viena mašina.
        #expect(cover.types[0].assigned == 1)
        // Žmonių poreikio nėra — skaičiuojami visi paskirti tą savaitę.
        #expect(cover.peopleAssigned == 1)
    }

    @Test func repairMaskUsesEffectiveDates() {
        let r = MachineRepair(from: "2026-12-08", to: "2026-12-09", status: "ACTIVE")
        // Užsitęsęs remontas tęsiasi bent iki šiandien.
        #expect(MachineryRules.repairMask([r], week: "2026-12-07", today: "2026-12-10") == 0b0001110)
        #expect(MachineryRules.repairMask(nil, week: "2026-12-07", today: "2026-12-10") == 0)
    }
}

@Suite struct MyHoursTests {
    private func day(_ sites: [MyDay.SiteHours], locked: Bool = false) -> MyDay {
        MyDay(date: "2026-12-11", previousDate: "2026-12-10", employee: .init(id: "e", name: "Vardas"),
              locked: locked, sites: sites)
    }

    @Test func spreadKeepsFixedAndSplitsRest() {
        let out = MyHoursRules.spread(total: 480, sites: [
            (minutes: 120, editable: false, selected: false),
            (minutes: 0, editable: true, selected: true),
            (minutes: 60, editable: true, selected: true),
            (minutes: 30, editable: true, selected: false),
        ])
        #expect(out == [120, 180, 180, 0])
        // 7,5 val. dviem: 4 ir 3,5.
        #expect(MyHoursRules.spread(total: 450, sites: [
            (minutes: 0, editable: true, selected: true), (minutes: 0, editable: true, selected: true),
        ]) == [240, 210])
    }

    @Test func spreadRejectsImpossible() {
        let one = [(minutes: 0, editable: true, selected: true)]
        #expect(MyHoursRules.spread(total: 900, sites: one) == nil)
        #expect(MyHoursRules.spread(total: 100, sites: one) == nil)
        #expect(MyHoursRules.spread(total: 480, sites: [(minutes: 0, editable: true, selected: false)]) == nil)
        #expect(MyHoursRules.spread(total: 60, sites: [
            (minutes: 120, editable: false, selected: false), (minutes: 0, editable: true, selected: true),
        ]) == nil)
    }

    @Test func inputSendsOnlyChanged() throws {
        let d = day([
            .init(siteId: "a", siteCode: "1", siteName: "A", minutes: 240),
            .init(siteId: "b", siteCode: "2", siteName: "B", minutes: 0, previousMinutes: 120),
            .init(siteId: "c", siteCode: "3", siteName: "C", minutes: 60, status: "SUBMITTED"),
        ])
        #expect(MyHoursRules.copied(d) == [240, 120, 60])
        let input = try MyHoursRules.input(d, minutes: [240, 120, 60]).get()
        #expect(input?.sites == [.init(siteId: "b", minutes: 120)])
        #expect(try MyHoursRules.input(d, minutes: [240, 0, 60]).get() == nil)
        #expect(throws: APIError.self) { try MyHoursRules.input(d, minutes: [240, 0, 0]).get() }
        #expect(throws: APIError.self) { try MyHoursRules.input(d, minutes: [600, 300, 60]).get() }
    }
}

@Suite struct WorksWeekTests {
    @Test func spreadByWeightsIsNice() {
        #expect(WeekRules.spreadByWeights(317, [1, 1, 1]) == [106, 106, 105])
        #expect(WeekRules.spreadByWeights(1, [1, 1, 1, 1, 1]) == [0.2, 0.2, 0.2, 0.2, 0.2])
        #expect(WeekRules.spreadByWeights(0.77, [1, 1]) == [0.39, 0.38])
        #expect(WeekRules.spreadByWeights(10, [0, 0]) == [5, 5])
    }

    @Test func spreadWeekKeepsClosedDays() {
        let days: [(current: Double, plan: Double, open: Bool)] = [
            (current: 10, plan: 0, open: false),
            (current: 0, plan: 20, open: true),
            (current: 0, plan: 20, open: true),
        ]
        #expect(WeekRules.spreadWeek(total: 50, days: days) == [10, 20, 20])
        #expect(WeekRules.spreadWeek(total: 5, days: days) == nil)
        #expect(WeekRules.spreadWeek(total: 10, days: days) == [10, 0, 0])
    }

    @Test func decodesWeekFieldsAndChanges() throws {
        let data = Data("""
        {"estimateLineId":"l","description":"Asfaltas","unit":"m2","contractQty":100,"doneExceptWeekQty":40,
         "weekPlan":[10,10,0,0,0,0,0],"weekDone":[10,0,0,0,0,0,0],"lockedUntil":"2026-12-07"}
        """.utf8)
        let w = try JSONDecoder().decode(WeekWork.self, from: data)
        #expect(w.planTotal == 20)
        #expect(w.total == 50)
        #expect(w.rest == 60)
        #expect(w.inWeek)
        let days = (0..<7).map { WeekDayInfo(date: LocalDate("2026-12-07")!.adding(days: $0).description, locked: false) }
        #expect(WeekRules.closed(days[0], work: w, today: "2026-12-09") == "sulyginta")
        #expect(WeekRules.closed(days[1], work: w, today: "2026-12-09") == nil)
        #expect(WeekRules.closed(days[3], work: w, today: "2026-12-09") == "dar neatėjo")
        let changes = WeekRules.changes(work: w, days: days, next: [10, 5, 0, 0, 0, 0, 0])
        #expect(changes == [.init(date: "2026-12-08", quantity: 5, was: 0)])
    }
}

@Suite struct WaybillsTests {
    @Test func parsesNumbers() {
        #expect(WaybillRules.parse("", field: .fuel) == .empty)
        #expect(WaybillRules.parse("12,5", field: .fuel) == .value(12.5))
        #expect(WaybillRules.parse("12,555", field: .fuel) == .invalid)
        #expect(WaybillRules.parse("1 234,5", field: .odo) == .value(1234.5))
        #expect(WaybillRules.parse("12,55", field: .odo) == .invalid)
        #expect(WaybillRules.parse("-1", field: .odo) == .invalid)
        #expect(WaybillRules.parse("10000", field: .fuel) == .invalid)
    }

    @Test func dayInputSendsNulls() throws {
        let body = try json(WaybillDayInput(date: "2026-12-11", values: [.fuel: 40], driverId: nil, note: nil,
                                            expected: nil))
        #expect(body["fuel"] as? Double == 40)
        #expect(body["odo"] is NSNull)
        #expect(body["driverId"] is NSNull)
        #expect(body["expected"] is NSNull)
        #expect(body.count == 13)
    }
}

@Suite struct IvazTests {
    @Test func normalizesUid() {
        #expect(IvazRules.normalizeUid(" r02frj-20261116 ") == "R02FRJ-20261116")
        #expect(IvazRules.normalizeUid("R02-20261116") == nil)
        #expect(IvazRules.normalizeUid("R02FRJ20261116") == nil)
    }

    @Test func decodesCounts() throws {
        let data = Data("""
        {"configured":true,"running":false,"counts":{"NEW":3,"ASSIGNED":2,"IGNORED":1}}
        """.utf8)
        let s = try JSONDecoder().decode(IvazStatus.self, from: data)
        #expect(s.counts.of("NEW") == 3)
        #expect(s.counts.of("IGNORED") == 1)
    }
}

@Suite struct PostsAndTasksTests {
    @Test func relativeTime() {
        // 2026-12-10 22:30 UTC = 2026-12-11 00:30 Vilniuje.
        let now = Date(timeIntervalSince1970: 1_796_941_800)
        #expect(IsoStamp.relative("2026-12-10T22:10:00.000Z", now: now) == "šiandien 00:10")
        #expect(IsoStamp.relative("2026-12-10T10:00:00.000Z", now: now) == "vakar 12:00")
        #expect(IsoStamp.relative("2026-12-01T10:00:00Z", now: now) == "12-01 12:00")
    }

    @Test func postInputOmitsEmpty() throws {
        let body = try json(PostInput(siteId: "s", kind: "NOTE", text: "Tekstas", day: nil))
        #expect(body.count == 3)
    }

    @Test func dueShortcuts() {
        let list = WorkTaskRules.dueShortcuts(LocalDate("2026-12-12")!)
        #expect(list.map { $0.value } == ["2026-12-12", "2026-12-13", "2026-12-18", ""])
    }

    @Test func auditLabels() {
        #expect(AuditLabels.label("ENTRY_CREATED") == "Sukurtas darbo įrašas")
        #expect(AuditLabels.label("NEZINOMAS") == "NEZINOMAS")
    }

    @Test func materialMoney() {
        #expect(MaterialRules.eur(12.5) == "12,50")
        #expect(MaterialRules.eur(3) == "3,00")
    }
}
