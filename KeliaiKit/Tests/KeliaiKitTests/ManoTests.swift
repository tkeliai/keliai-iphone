import Foundation
import Testing
@testable import KeliaiKit

@Suite struct ManoTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    @Test func decodesMe() throws {
        let me = try decode(ManoMe.self, """
        {"name":"Vardas Pavardė","company":{"name":"Įmonė, UAB","shortName":"Įmonė","color":"#26478b"},
         "sections":{"balance":true,"documents":true,"familiarizations":false,"timesheet":true},
         "expiresAt":"2026-12-12T08:00:00.000Z","idleMinutes":30,"via":"KITAS"}
        """)
        #expect(me.sections.timesheet)
        // Trūkstamas laukas (senesnis serveris) — `false`, nežinoma `via` reikšmė — nelūžta.
        #expect(!me.sections.acks)
        #expect(me.via == "KITAS")
        #expect(ManoFormat.hexColor(me.company.color) == 0x26478B)
        #expect(ManoFormat.hexColor("mėlyna") == nil)
    }

    @Test func decodesHomeWithNulls() throws {
        let home = try decode(ManoHome.self, """
        {"balance":null,"nextLeave":{"type":"Kasmetinės","from":"2026-12-28","to":"2027-01-03","pending":true},
         "familiarizationsRequired":2,"familiarizationsOverdue":1,"documentsEnding":0,"documentsExpired":1,
         "acksWaiting":3,"acksOverdue":0,"monthMinutes":null}
        """)
        #expect(home.balance == nil)
        #expect(home.monthMinutes == nil)
        #expect(home.waiting == 5)
        #expect(home.overdue == 1)
        #expect(home.ending == 1)
        #expect(ManoFormat.dayRange(home.nextLeave!.from, home.nextLeave!.to) == "2026-12-28/2027-01-03")
    }

    @Test func leaveRequestStates() throws {
        let leave = try decode(ManoLeave.self, """
        {"balance":[{"type":"Kasmetinės","code":null,"fromYear":2026,"carry":1,"accrued":20,"used":5,
                     "planned":2,"pending":1,"balance":16.25,"after":13.25}],
         "asOf":"2026-12-11","syncedAt":null,
         "requests":[
           {"type":"A","from":"2026-10-05","to":"2026-10-11","days":5,"status":"Patvirtinta","state":"approved","cancelled":null,"regNo":"P-1"},
           {"type":"B","from":null,"to":null,"days":null,"status":"Atmesta","state":"other","cancelled":null,"regNo":null},
           {"type":"C","from":"2026-11-02","to":"2026-11-03","days":2,"status":"x","state":"approved","cancelled":"part","regNo":null},
           {"type":"D","from":null,"to":null,"days":null,"status":"Nauja","state":"nezinoma","cancelled":null,"regNo":null}],
         "sick":null}
        """)
        #expect(leave.sick == nil)
        #expect(ManoFormat.days(leave.balance![0].balance) == "16,25")
        #expect(leave.requests.map(\.stateText) == ["patvirtinta", "Atmesta", "iš dalies atšaukta", "Nauja"])
        #expect(ManoFormat.dayRange("2026-10-05", "2026-10-11") == "10-05/11")
    }

    @Test func hoursAndDocuments() throws {
        let hours = try decode(ManoHours.self, """
        {"month":"2026-12","linked":true,"totalMinutes":930,
         "days":[{"date":"2026-12-01","minutes":480,"entries":[{"site":"2463","minutes":480,"status":"APPROVED"}]},
                 {"date":"2026-12-02","minutes":450,"entries":[{"site":"2631","minutes":450,"status":"NAUJA"}]}]}
        """)
        #expect(hours.days[0].entries[0].statusText == "patvirtinta")
        #expect(hours.days[1].entries[0].statusText == "NAUJA")
        #expect(Format.hours(hours.totalMinutes) == "15,5")

        let docs = try decode(ManoDocuments.self, """
        {"documents":[{"type":"Vairuotojo pažymėjimas","category":"professional","issued":"2020-01-02",
                       "expires":"2030-01-02","ending":"active"}],
         "education":[{"institution":"Kolegija","degree":"Bakalauras","field":null,"date":null}]}
        """)
        #expect(docs.documents[0].categoryText == "Profesinis")
        #expect(docs.documents[0].datesText == "išduotas 2020-01-02 · galioja iki 2030-01-02")
        #expect(docs.education[0].text == "Kolegija · Bakalauras")
    }

    @Test func profileAndFamiliarizations() throws {
        let profile = try decode(ManoProfile.self, """
        {"name":"V P","employeeNo":null,"jobTitle":"Mechanizatorius","unit":null,"company":"Įmonė",
         "hireDate":"2019-04-01","workPhone":null,"loginPhone":"+370 6** **123",
         "jobs":[{"from":"2019-04-01","jobTitle":null,"unit":"Baras"}],"education":[],
         "manager":{"name":"A B","jobTitle":null,"unit":null,"phone":"+37060000000","email":null,"away":true},
         "managerSubstitute":null,"chain":[]}
        """)
        #expect(profile.manager?.away == true)
        #expect(profile.managerSubstitute == nil)
        #expect(profile.jobs[0].text == "2019-04-01 · — · Baras")

        let list = try decode(ManoFamiliarizations.self, """
        {"items":[{"title":"Tvarka","type":null,"effectiveDate":null,"state":"required","deadline":"2026-12-01",
                   "doneAt":null,"overdue":true},
                  {"title":"Kita","type":null,"effectiveDate":null,"state":"done","deadline":null,
                   "doneAt":"2026-11-02","overdue":false}],"syncedAt":null}
        """)
        #expect(list.items[0].stateText == "Reikia susipažinti · iki 2026-12-01 · vėluoja")
        #expect(list.items[1].stateText == "Susipažinta 2026-11-02")
    }

    @Test func acksSelection() throws {
        let acks = try decode(ManoAcks.self, """
        {"enabled":true,"items":[
          {"id":"a","title":"Taisyklės","category":"RULES","number":"12","description":"","versionNo":2,
           "fileName":"Darbo/tvarka","bytes":2000000,"sha256":"x","sentAt":"2026-12-01T08:00:00.000Z",
           "dueDate":"2026-12-15","openedAt":"2026-12-02T08:00:00.000Z","ackAt":null,"state":"opened"},
          {"id":"b","title":"Įsakymas","category":"NAUJA","number":null,"description":"","versionNo":1,
           "fileName":"isakymas.PDF","bytes":300,"sha256":"y","sentAt":"2026-12-01T08:00:00.000Z",
           "dueDate":"2026-12-05","openedAt":null,"ackAt":null,"state":"overdue"},
          {"id":"c","title":"Sauga","category":"SAFETY","number":null,"description":"","versionNo":1,
           "fileName":"sauga.pdf","bytes":1024,"sha256":"z","sentAt":"2026-11-01T08:00:00.000Z",
           "dueDate":"2026-11-15","openedAt":"2026-11-02T08:00:00.000Z","ackAt":"2026-11-03T09:10:11.000Z","state":"done"}]}
        """)
        #expect(acks.waiting.map(\.id) == ["a", "b"])
        #expect(acks.done.map(\.id) == ["c"])
        #expect(acks.ready.map(\.id) == ["a"])
        // Neatidarytas, patvirtintas ir nebesantis sąraše — nepatvirtinami.
        #expect(acks.selected(["b", "a", "c", "nėra"]) == ["a"])
        #expect(acks.items[0].metaText == "Darbo tvarkos taisyklės · Nr. 12 · 2 versija")
        #expect(acks.items[1].categoryText == "NAUJA")
        #expect(acks.items[1].stateText == "Terminas praėjo")
        #expect(acks.items[0].safeFileName == "Darbo_tvarka.pdf")
        #expect(acks.items[1].safeFileName == "isakymas.PDF")
        #expect(ManoFormat.fileSize(2_000_000) == "1.9 MB")
        #expect(ManoFormat.fileSize(300) == "1 KB")
        #expect(ManoFormat.dateTime("2026-11-03T09:10:11.000Z") == "2026-11-03 11:10:11")
        #expect(ManoFormat.dateTime("ne data") == "ne data")
    }

    @Test func inputsEncodeOnlySchemaFields() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        func json(_ value: some Encodable) throws -> String {
            String(decoding: try encoder.encode(value), as: UTF8.self)
        }
        #expect(try json(ManoCodeInput(phone: "+37060000000")) == #"{"phone":"+37060000000"}"#)
        #expect(try json(ManoVerifyInput(phone: "860000000", code: "123456")) == #"{"code":"123456","phone":"860000000"}"#)
        #expect(try json(ManoAckCodeInput(ids: ["a"])) == #"{"ids":["a"]}"#)
        #expect(try json(ManoAckConfirmInput(ids: ["a", "b"], code: "000111")) == #"{"code":"000111","ids":["a","b"]}"#)
    }

    @Test func formatRules() {
        #expect(ManoFormat.codeDigits("12a 34-5678") == "123456")
        #expect(ManoFormat.phoneReady("+370 600 00000"))
        #expect(!ManoFormat.phoneReady("8600"))
        #expect(ManoFormat.shiftMonth("2026-12", by: 1) == "2027-01")
        #expect(ManoFormat.shiftMonth("2026-01", by: -1) == "2025-12")
        #expect(ManoFormat.shiftMonth("2026-06", by: -18) == "2024-12")
        #expect(ManoFormat.shiftMonth("blogas", by: 1) == "blogas")
        #expect(ManoFormat.plural(1, "dokumentas", "dokumentai", "dokumentų") == "dokumentas")
        #expect(ManoFormat.plural(3, "dokumentas", "dokumentai", "dokumentų") == "dokumentai")
        #expect(ManoFormat.plural(11, "dokumentas", "dokumentai", "dokumentų") == "dokumentų")
        #expect(ManoFormat.plural(20, "dokumentas", "dokumentai", "dokumentų") == "dokumentų")
        #expect(ManoFormat.plural(21, "dokumentas", "dokumentai", "dokumentų") == "dokumentas")
    }

    @Test func idleClock() {
        var clock = ManoIdleClock()
        let start = Date(timeIntervalSince1970: 1_000_000)
        #expect(!clock.over(now: start))
        clock.start(minutes: 30, now: start)
        #expect(!clock.over(now: start.addingTimeInterval(29 * 60)))
        #expect(clock.over(now: start.addingTimeInterval(30 * 60)))
        clock.touch(now: start.addingTimeInterval(29 * 60))
        #expect(!clock.over(now: start.addingTimeInterval(40 * 60)))
        clock.stop()
        #expect(!clock.over(now: start.addingTimeInterval(100 * 60)))
    }
}
