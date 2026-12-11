import Foundation
import Testing
@testable import KeliaiKit

@Suite struct DriverTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    private func json(_ value: some Encodable) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    // MARK: - Dekodavimas

    @Test func decodesMe() throws {
        let me = try decode(DriverMe.self, """
        {"kind":"driver","sessionSource":"sms","actorId":"a1","name":"Vardas Pavardė","phone":"+37060000000",
         "canConfirm":false}
        """)
        #expect(me.isSms)
        #expect(!me.isStaff)
        #expect(me.pending == nil)
    }

    @Test func decodesDayWithMissingOptionalFields() throws {
        let day = try decode(DriverDay.self, """
        {"date":"2026-12-11","today":"2026-12-11",
         "machine":{"id":"m1","code":"T-1","name":"Ekskavatorius","plate":null,"typeName":null,"meter":"NAUJAS",
                    "operator":null},
         "waybillId":null,"version":null,"status":null,"editable":true,"reason":null,"driver":null,"day":null,
         "lastOdo":null,"lastHours":120.5,"distance":null,"motoHours":null,
         "trips":[{"id":"t1","date":"2026-12-11","site":{"id":"s1","code":"2641","name":"Kelias","shortName":" "},
                   "text":"","minutes":120,"distance":null,"labourMinutes":null,"startedAt":null,"endedAt":null,
                   "open":false,"confirmed":false,"manager":null}],
         "open":null,"events":[],"suggested":[],"startPlace":null,"workday":null,"lastSite":null,"sites":[],
         "recent":[]}
        """)
        #expect(day.machine.hasKm)
        #expect(!day.machine.hasMoto)
        #expect(day.trips[0].place == "2641 · Kelias")
        #expect(DriverRules.tripKind(day.trips[0]) == "site")
        #expect(day.locations == nil)
    }

    @Test func decodesHaul() throws {
        let haul = try decode(DriverHaul.self, """
        {"phase":"NAUJA_FAZE","phaseAt":"2026-12-11T06:00:00.000Z","lastMarkId":null,
         "metrics":{"deliveries":1,"seconds":{"WAIT_LOAD":600}},"intervals":[],"tripId":"t1","tripStamp":"x",
         "returnNote":null,"revision":3,"plant":"Gamykla","site":null,"marks":[]}
        """)
        #expect(haul.totals.deliveries == 1)
        #expect(DriverRules.haulPhaseLabel(haul.phase) == "NAUJA_FAZE")
    }

    // MARK: - Užklausos

    @Test func dayInputWritesExplicitNulls() throws {
        let input = DriverDayInput(
            machineId: "m1", version: nil, day: DriverDayFields(date: "2026-12-11"),
            trips: [DriverTripInput(siteId: "s1", minutes: 60)],
            workday: DriverWorkdayInput(minutes: nil, expected: nil, startTime: nil, endTime: nil, breakMinutes: nil))
        let body = try json(input)
        #expect(body["version"] is NSNull)
        let day = body["day"] as? [String: Any] ?? [:]
        #expect(day["fuel"] is NSNull)
        #expect(day["fuelOdo"] is NSNull)
        let trip = (body["trips"] as? [[String: Any]])?.first ?? [:]
        #expect(trip["id"] is NSNull)
        #expect(trip["activityDetail"] == nil)
        #expect(trip["minutes"] as? Int == 60)
        let workday = body["workday"] as? [String: Any] ?? [:]
        #expect(workday["minutes"] is NSNull)
        #expect(body["deletedTripIds"] as? [String] == [])
    }

    @Test func eventInputOmitsEmptyFields() throws {
        let body = try json(DriverEventInput(machineId: "m1", kind: "START", siteId: "s1", clientOperationId: "op"))
        #expect(Set(body.keys) == ["machineId", "kind", "siteId", "clientOperationId"])
        let start = try json(DriverHaulStartInput(machineId: "m1", siteId: "s1", plant: "Gamykla", at: "x",
                                                  atPlant: false, techOk: false, clientOperationId: "op", odo: nil,
                                                  hours: nil))
        #expect(start["techOk"] == nil)
    }

    // MARK: - Skaičiai ir laikas

    @Test func parsesNumbers() {
        #expect(DriverRules.parseNum("") == .empty)
        #expect(DriverRules.parseNum("12,5") == .value(12.5))
        #expect(DriverRules.parseNum("1 200") == .value(1200))
        #expect(DriverRules.parseNum("abc") == .invalid)
        #expect(DriverRules.parseNum("-1") == .invalid)
        #expect(DriverRules.reading("10,25") == .invalid)
        #expect(DriverRules.litres("10000") == .invalid)
        #expect(DriverRules.parseHours("7,5") == .value(450))
        #expect(DriverRules.parseHours("25") == .invalid)
        #expect(DriverRules.hoursText(450) == "7,5")
        #expect(DriverRules.durationLabel(465) == "7 val. 45 min")
        #expect(DriverRules.durationLabel(480) == "8 val.")
        #expect(DriverRules.durationLabel(0) == "0 min")
    }

    @Test func parsesClock() {
        #expect(DriverRules.parseClock("7") == .time("07:00"))
        #expect(DriverRules.parseClock("730") == .time("07:30"))
        #expect(DriverRules.parseClock("7.30") == .time("07:30"))
        #expect(DriverRules.parseClock("17:05") == .time("17:05"))
        #expect(DriverRules.parseClock("25") == .invalid)
        #expect(DriverRules.parseClock("") == .empty)
    }

    @Test func instantsRoundTrip() {
        let date = DriverRules.instant("2026-12-11T06:30:00.000Z")
        #expect(date != nil)
        #expect(DriverRules.iso(date!) == "2026-12-11T06:30:00.000Z")
        // Žiemą Vilnius — UTC+2.
        #expect(DriverRules.clock(date!) == "08:30")
        #expect(DriverRules.instant("2026-12-11T08:30:00+02:00") == date)
        #expect(DriverRules.zonedInstant(day: "2026-12-11", clock: "08:30") == date)
        #expect(DriverRules.instant("bla") == nil)
    }

    /// Laiko persukimas kaip veb `zonedInstant`: rudenį — antroji 03:30, pavasarį — pirmyn.
    @Test func zonedInstantOnClockChange() {
        let autumn = DriverRules.zonedInstant(day: "2026-10-25", clock: "03:30")
        #expect(autumn.map { DriverRules.iso($0) } == "2026-10-25T01:30:00.000Z")
        let spring = DriverRules.zonedInstant(day: "2026-03-29", clock: "03:30")
        #expect(spring.map { DriverRules.iso($0) } == "2026-03-29T01:30:00.000Z")
        let summer = DriverRules.zonedInstant(day: "2026-07-01", clock: "07:30")
        #expect(summer.map { DriverRules.iso($0) } == "2026-07-01T04:30:00.000Z")
        #expect(DriverRules.zonedInstant(day: "2026-07-01", clock: "bla") == nil)
    }

    @Test func documentFitsTrip() {
        let any = DriverHaulDocument(id: "d", docNo: "1", dispatchLocal: "2026-12-11T08:00")
        #expect(any.fits(trip: "t1"))
        let some = DriverHaulDocument(id: "d", docNo: "1", dispatchLocal: "2026-12-11T08:00", tripIds: ["t2"])
        #expect(!some.fits(trip: "t1"))
        #expect(some.fits(trip: "t2"))
    }

    @Test func roundsWorkedMinutes() {
        let from = DriverRules.instant("2026-12-11T06:00:00.000Z")!
        let to = DriverRules.instant("2026-12-11T14:07:00.000Z")!
        #expect(DriverRules.workedMinutes(from: from, to: to) == 480)
        #expect(DriverRules.workedMinutes(from: from, to: to, breakMinutes: 60) == 420)
        #expect(DriverRules.autoLunch(since: from, end: to) == 60)
    }

    // MARK: - Kalendorius

    @Test func knowsHolidays() {
        #expect(DriverRules.easterSunday(2026).description == "2026-04-05")
        #expect(DriverRules.dayKind("2026-04-06") == "holiday")
        #expect(DriverRules.dayKind("2026-12-12") == "rest")
        #expect(DriverRules.dayKind("2026-12-11") == "work")
        #expect(DriverRules.daysOf(month: "2026-02").count == 28)
        #expect(DriverRules.shiftMonth("2026-01", -1) == "2025-12")
        #expect(DriverRules.dayShort("2026-12-11") == "Pn · 12-11")
    }

    // MARK: - Forma

    @Test func chainsReadings() {
        let rows = [
            DriverRow(key: "a", place: DriverPlace.free("Bazė"), hours: "2", end: "110"),
            DriverRow(key: "b", place: DriverPlace.free("Karjeras"), hours: "3", end: "105"),
            DriverRow(key: "c", place: nil, hours: "", end: ""),
        ]
        let chain = DriverRules.chain(rows, first: 100)
        #expect(chain.links[0].diff == 10)
        #expect(chain.links[1].low)
        #expect(chain.dayEnd == 110)
        #expect(!DriverRules.rowBad(rows[0], chain.links[0]))
        #expect(DriverRules.rowBad(rows[1], chain.links[1]))
        #expect(DriverRules.rowBad(rows[2], chain.links[2]))
    }

    @Test func workdayDraftFollowsHours() {
        var draft = DriverWorkdayDraft(nil)
        #expect(draft.blank)
        #expect(draft.request(expected: nil) == nil)
        draft.setHours("8")
        #expect(draft.values.start == "08:00")
        #expect(draft.values.end == "17:00")
        #expect(draft.minutes == .value(480))
        draft.setPause(30)
        #expect(draft.values.hours == "8,5")
        let request = draft.request(expected: nil)
        #expect(request?.minutes == 510)
        #expect(request?.breakMinutes == 30)
        draft.setEnd("7")
        #expect(draft.bad)
    }

    // MARK: - Reisai

    @Test func countsMarkedBreak() {
        let marks = [
            DriverHaulMark(id: "1", action: "START_TO_PLANT", at: "2026-12-11T06:00:00.000Z"),
            DriverHaulMark(id: "2", action: "PAUSE", at: "2026-12-11T09:00:00.000Z"),
            DriverHaulMark(id: "3", action: "RESUME", at: "2026-12-11T09:30:00.000Z"),
        ]
        let until = DriverRules.instant("2026-12-11T12:00:00.000Z")!
        #expect(DriverRules.haulMarkedBreakMinutes(marks, until: until) == 30)
        #expect(DriverRules.haulMarkedBreakMinutes([marks[0]], until: until) == nil)
    }

    @Test func picksPlants() {
        let locations = [
            DriverLocation(id: "1", kind: "PLANT", name: "Tolima gamykla", lat: 55.0, lng: 24.0),
            DriverLocation(id: "2", kind: "QUARRY", name: "Artimas karjeras", lat: 54.7, lng: 25.3, radius: 500),
            DriverLocation(id: "3", kind: "FUEL", name: "Degalinė", lat: 54.7, lng: 25.3),
        ]
        let list = DriverRules.plantChoices(locations: locations, haulPlants: ["tolima  gamykla"], lat: 54.7, lng: 25.3)
        #expect(list.map(\.name) == ["Artimas karjeras", "tolima  gamykla"])
        #expect(list[0].here)
    }

    // MARK: - Spausdinimas

    @Test func printsWaybill() throws {
        let waybill = try decode(DriverWaybill.self, """
        {"id":"w1","month":"2026-12","dates":["2026-12-11","2026-12-12"],
         "machine":{"name":"Ekskavatorius <1>","code":"T-1","plate":"ABC 123"},"company":null,"no":"12",
         "driver":{"name":"Vardas Pavardė"},"driverText":null,"odoStart":null,"hoursStart":100,"fuelStart":null,
         "fuelEnd":null,"normKm":null,"normHours":8.5,"normNote":null,"note":null,
         "days":[{"date":"2026-12-11","fuel":40,"fuelOther":null,"odo":null,"hours":108,"oilEngine":null,
                  "oilHydraulic":null,"oilTransmission":null,"grease":null,"adblue":null,"driver":null,"note":null}],
         "trips":[{"id":"t1","date":"2026-12-11","site":{"id":"s1","code":"2641","name":"Kelias","shortName":null},
                   "text":"","minutes":480,"distance":8,"labourMinutes":null,"manager":null,"confirmed":false,
                   "distanceUnit":"MOTO"}],
         "totals":{"odoEnd":null,"distance":null,"hoursEnd":108,"motoHours":8,"fuelOwn":40,"fuelOther":0,
                   "fuelIn":40,"normFuel":68,"fuelUsed":null,"diff":null,"fluids":{}}}
        """)
        let html = DriverPrint.html(waybill)
        #expect(html.contains("Forma MS-2"))
        #expect(html.contains("Ekskavatorius &lt;1&gt;"))
        #expect(html.contains("2641 · Kelias"))
        #expect(html.contains("Laukia patvirtinimo"))
        #expect(html.contains("Motoval."))
    }
}
