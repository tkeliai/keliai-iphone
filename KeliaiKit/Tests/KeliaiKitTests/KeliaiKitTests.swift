import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import KeliaiKit

@Suite struct LocalDateTests {
    @Test func parsesAndPrints() {
        #expect(LocalDate("2026-12-11")?.description == "2026-12-11")
        #expect(LocalDate("2026-13-01") == nil)
        #expect(LocalDate("bla") == nil)
    }

    @Test func todayIsVilnius() {
        // 2026-12-10 22:30 UTC = 2026-12-11 00:30 Vilniuje (žiema, UTC+2).
        let now = Date(timeIntervalSince1970: 1_796_941_800)
        #expect(LocalDate.today(now: now).description == "2026-12-11")
        // 2026-07-10 21:30 UTC = 2026-07-11 00:30 Vilniuje (vasara, UTC+3).
        let summer = Date(timeIntervalSince1970: 1_783_719_000)
        #expect(LocalDate.today(now: summer).description == "2026-07-11")
    }

    @Test func weekStartsOnMonday() {
        let friday = LocalDate("2026-12-11")!
        #expect(friday.weekdayIndex == 4)
        #expect(friday.weekStart.description == "2026-12-07")
        #expect(LocalDate("2026-12-13")!.weekStart.description == "2026-12-07")
        #expect(LocalDate("2026-12-14")!.weekStart.description == "2026-12-14")
    }

    @Test func addsDaysAcrossMonthsAndDST() {
        #expect(LocalDate("2026-03-28")!.adding(days: 2).description == "2026-03-30")
        #expect(LocalDate("2026-12-31")!.adding(days: 1).description == "2027-01-01")
        #expect(LocalDate("2026-03-01")!.adding(days: -1).description == "2026-02-28")
    }

    @Test func ranges() {
        #expect(LocalDate.range(LocalDate("2026-09-28")!, LocalDate("2026-10-04")!) == "09-28/10-04")
        #expect(LocalDate.range(LocalDate("2026-10-05")!, LocalDate("2026-10-11")!) == "10-05/11")
        #expect(LocalDate.range(LocalDate("2026-12-28")!, LocalDate("2027-01-03")!) == "2026-12-28/2027-01-03")
    }
}

@Suite struct PKCETests {
    @Test func rfc7636Vector() {
        let p = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        #expect(p.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func softSHA256MatchesKnownVectors() {
        #expect(PKCE.base64url(SoftSHA256.hash(Array("abc".utf8))) == "ungWv48Bz-pBQUDeXa4iI7ADYaOWF3qctBD_YfIAFa0")
        #expect(PKCE.base64url(SoftSHA256.hash([])) == "47DEQpj8HBSa-_TImW-5JCeuQeRkm5NMpJWZG3hSuFU")
        let long = Array(String(repeating: "a", count: 1000).utf8)
        #expect(SoftSHA256.hash(long) == PKCE.sha256(long))
    }

    @Test func randomVerifierMatchesServerPattern() {
        let v = PKCE.random().verifier
        #expect(v.count >= 43 && v.count <= 128)
        #expect(v.allSatisfy { $0.isLetter || $0.isNumber || "-._~".contains($0) })
    }
}

@Suite struct RulesTests {
    @Test func locked() {
        #expect(!Rules.isLocked(nil))
        #expect(!Rules.isLocked("DRAFT"))
        #expect(!Rules.isLocked("RETURNED"))
        #expect(Rules.isLocked("SUBMITTED"))
        #expect(Rules.isLocked("APPROVED"))
    }

    @Test func spanCrossesMidnight() {
        #expect(Rules.spanMinutes(Rules.toMinute("07:00"), Rules.toMinute("15:30")) == 510)
        #expect(Rules.spanMinutes(Rules.toMinute("22:00"), Rules.toMinute("06:00")) == 480)
        #expect(Rules.spanMinutes(480, 480) == 1440)
        #expect(Rules.fromMinute(450) == "07:30")
        #expect(Rules.round5(453) == 455)
        #expect(Rules.round5(1438) == 0)
    }

    @Test func defaultSitePrefersMineWithEstimate() {
        let sites = [
            Site(id: "a", code: "1", name: "A", entries: 50),
            Site(id: "b", code: "2", name: "B", entries: 1, mine: true),
            Site(id: "c", code: "3", name: "C", entries: 2, mine: true, hasEstimate: true),
        ]
        #expect(Rules.defaultSite(sites)?.id == "c")
        #expect(Rules.defaultSite(Array(sites.prefix(2)))?.id == "b")
        #expect(Rules.defaultSite([]) == nil)
    }

    @Test func copyAndSetAllSkipLockedSelfAndOverLimit() {
        let people = [
            FieldPerson(employeeId: "me", name: "Aš", previousMinutes: 480, isSelf: true),
            FieldPerson(employeeId: "a", name: "A", previousMinutes: 480),
            FieldPerson(employeeId: "b", name: "B", minutes: 480, status: "SUBMITTED", previousMinutes: 480),
            FieldPerson(employeeId: "c", name: "C", previousMinutes: 600,
                        elsewhere: [Elsewhere(siteCode: "2605", minutes: 300)]),
        ]
        #expect(Rules.copyCandidates(people, oneSitePerDay: false).map(\.employeeId) == ["a"])
        #expect(Rules.setAllCandidates(people, minutes: 480, oneSitePerDay: false).map(\.employeeId) == ["a", "c"])
        #expect(Rules.setAllCandidates(people, minutes: 480, oneSitePerDay: true).map(\.employeeId) == ["a"])
    }

    @Test func worksTargets() {
        let w = FieldWork(estimateLineId: "x", no: "1.1", description: "Asfaltas", unit: "m2", contractQty: 100,
                          plannedQty: 0, doneQty: 5, doneTotalQty: 40, plannedToDateQty: 50, doneToDateQty: 40,
                          lastQty: 7)
        #expect(Rules.missing(w) == 10)
        #expect(Rules.rest(w) == 65)
        #expect(Rules.doneTarget(w, behindTarget: nil) == 7)
        #expect(Rules.doneTarget(w, behindTarget: 10) == 10)
        #expect(Rules.parseNumber("1 234,5") == 1234.5)
        #expect(Rules.parseNumber("abc") == nil)
    }
}

@Suite struct FormatTests {
    @Test func hoursAndQuantities() {
        #expect(Format.hours(480) == "8")
        #expect(Format.hours(450) == "7,5")
        #expect(Format.hours(0) == "0")
        #expect(Format.qty(1234.5) == "1\u{00a0}234,5")
        #expect(Format.qty(0.12345) == "0,1235")
        #expect(Format.qty(12) == "12")
        #expect(Format.editable(1234.5) == "1234,5")
        #expect(Format.initials("Jonas Jonaitis") == "JJ")
    }
}

@Suite struct EncodingTests {
    private func json(_ value: some Encodable) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as! [String: Any]
    }

    @Test func cellKeepsTimeWhenNotChanged() throws {
        let body = try json(CellInput(employeeId: "e", siteId: "s", workDate: "2026-12-11", durationMinutes: 480,
                                      clientOperationId: "op"))
        #expect(Set(body.keys) == ["employeeId", "siteId", "workDate", "durationMinutes", "clientOperationId"])
    }

    @Test func cellClearsTimeWithNull() throws {
        let body = try json(CellInput(employeeId: "e", siteId: "s", workDate: "2026-12-11", durationMinutes: 480,
                                      times: .clear, clientOperationId: "op"))
        #expect(body["startTime"] is NSNull)
        #expect(body["endTime"] is NSNull)
    }

    @Test func cellSetsTime() throws {
        let body = try json(CellInput(employeeId: "e", siteId: "s", workDate: "2026-12-11", durationMinutes: 480,
                                      times: .set(start: "07:00", end: "15:30"), clientOperationId: "op"))
        #expect(body["startTime"] as? String == "07:00")
        #expect(body["endTime"] as? String == "15:30")
    }

    @Test func machineHoursSendsNullOperator() throws {
        let body = try json(MachineHoursInput(machineId: "m", siteId: "s", date: "2026-12-11", minutes: 480,
                                              operator: .none, operatorHours: true))
        #expect(body["operatorId"] is NSNull)
        #expect(Set(body.keys) == ["machineId", "siteId", "date", "minutes", "operatorId", "operatorHours"])
        let keep = try json(MachineHoursInput(machineId: "m", siteId: "s", date: "2026-12-11", minutes: 480,
                                              operatorHours: false))
        #expect(keep["operatorId"] == nil)
    }

    @Test func decodesFieldDayFromServerShape() throws {
        let data = Data("""
        {"siteId":"s","siteCode":"2603","siteName":"Kelias","date":"2026-12-11","previousDate":"2026-12-10",
         "locked":false,"estimateId":null,"unknownField":1,
         "people":[{"employeeId":"e","name":"Jonas","crew":"A","company":null,"entryId":null,"minutes":0,
           "startTime":null,"endTime":null,"status":null,"version":null,"who":null,"previousMinutes":480,
           "previousStartTime":"07:00","previousEndTime":"15:30","elsewhereMinutes":0,"elsewhere":[],"self":true,
           "moved":null}],
         "otherPeople":[{"employeeId":"x","name":"Petras","company":"UAB"}],
         "works":[],"behindWorks":[],"otherWorks":[],"weekDays":[{"date":"2026-12-07","locked":false}],
         "progress":null,"movedOut":[]}
        """.utf8)
        let day = try JSONDecoder().decode(FieldDay.self, from: data)
        #expect(day.people.first?.isSelf == true)
        #expect(day.people.first?.previousMinutes == 480)
        #expect(day.otherPeople.first?.company == "UAB")
    }

    @Test func modeToleratesUnknownFeatures() throws {
        let data = Data("""
        {"demo":false,"prototype":true,"notice":{"kind":"pilot","text":"x"},"preview":null,
         "features":["field","something-new"],"rules":{"oneSitePerDay":false},
         "clients":{"ios":{"minVersion":null,"latestVersion":null,"updateUrl":null}}}
        """.utf8)
        let mode = try JSONDecoder().decode(Mode.self, from: data)
        #expect(mode.has("field"))
        #expect(mode.notice?.kind == "pilot")
    }

    @Test func errorMessages() {
        #expect(APIError.from(status: 409, data: Data(#"{"statusCode":409,"message":"Laikotarpis užrakintas."}"#.utf8)).message
            == "Laikotarpis užrakintas.")
        #expect(APIError.from(status: 400, data: Data(#"{"message":["a","b"]}"#.utf8)).message == "a; b")
        #expect(APIError.from(status: 500, data: Data()).message == "Vidinė klaida. Bandykite vėliau.")
        #expect(APIError.from(status: 404, data: Data(#"{"message":"Modulis išjungtas."}"#.utf8)).isModuleOff)
    }

    @Test func errorCode() {
        let body = Data(#"{"statusCode":409,"code":"LAPAS_UPDATE_REQUIRED","message":"Atnaujinkite puslapį"}"#.utf8)
        let e = APIError.from(status: 409, data: body)
        #expect(e.code == "LAPAS_UPDATE_REQUIRED")
        #expect(e.message == "Atnaujinkite puslapį")
        #expect(APIError.from(status: 409, data: Data(#"{"message":"Laikotarpis užrakintas."}"#.utf8)).code == nil)
        #expect(APIError.from(status: 500, data: Data()).code == nil)
        #expect(APIError(status: 0, message: "x") == APIError(status: 0, message: "x", code: nil))
        #expect(DriverRules.isUpdateRequired(e))
        #expect(!DriverRules.isUpdateRequired(APIError(status: 409, message: "Atnaujinkite puslapį")))
        #expect(!DriverRules.isUpdateRequired(APIError(status: 401, message: "x", code: "LAPAS_UPDATE_REQUIRED")))
    }

    @Test func buildsURLWithQuery() {
        let api = APIClient(baseURL: URL(string: "https://app-dev.tkeliai.lt")!, token: "t", client: "ios/1.0.0 (1)")
        let r = api.request("GET", "/api/field/day", query: ["siteId": "s", "date": "2026-12-11"])
        #expect(r.url?.absoluteString == "https://app-dev.tkeliai.lt/api/field/day?date=2026-12-11&siteId=s")
        #expect(r.value(forHTTPHeaderField: "X-Keliai-Session") == "t")
        #expect(r.value(forHTTPHeaderField: "X-Keliai-Client") == "ios/1.0.0 (1)")
        #expect(r.value(forHTTPHeaderField: "Origin") == nil)
        #expect(api.request("PUT", "/api/timesheet/cell").value(forHTTPHeaderField: "Origin") == nil)
    }

    @Test func cookieSessionSendsCookieAndOrigin() {
        let api = APIClient(baseURL: URL(string: "https://app-dev.tkeliai.lt")!, credential: .cookie(name: "dsid", value: "abc"),
                            headers: ["X-Keliai-Lapas": "2"], client: "ios/1.0.0 (1)")
            .adding(headers: ["X-Keliai-Staff": "0"])
        let get = api.request("GET", "/api/driver/day")
        #expect(get.value(forHTTPHeaderField: "Cookie") == "dsid=abc")
        #expect(get.value(forHTTPHeaderField: "X-Keliai-Session") == nil)
        #expect(get.value(forHTTPHeaderField: "Origin") == nil)
        #expect(get.value(forHTTPHeaderField: "X-Keliai-Lapas") == "2")
        #expect(get.value(forHTTPHeaderField: "X-Keliai-Staff") == "0")
        #expect(get.httpShouldHandleCookies == false)
        let post = api.request("POST", "/api/driver/events")
        #expect(post.value(forHTTPHeaderField: "Origin") == "https://app-dev.tkeliai.lt")
        let login = APIClient(baseURL: URL(string: "https://app-dev.tkeliai.lt")!, token: nil, client: "x")
            .request("POST", "/api/self/auth/code")
        #expect(login.value(forHTTPHeaderField: "Origin") == "https://app-dev.tkeliai.lt")
        #expect(login.value(forHTTPHeaderField: "Cookie") == nil)
    }

    @Test func readsSetCookie() {
        let url = URL(string: "https://app-dev.tkeliai.lt/api/driver/auth/verify")!
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
            "Set-Cookie": "dsid=tok123; Path=/; HttpOnly; Secure; SameSite=Lax; Max-Age=31536000",
        ])!
        #expect(APIClient.cookie("dsid", in: response) == "tok123")
        #expect(APIClient.cookie("msid", in: response) == nil)
    }

    /// Keli slapukai vienoje antraštėje; `Expires` datoje — kablelis.
    @Test func readsCombinedSetCookie() {
        let header = "lapas_out=; Path=/; Expires=Thu, 01 Jan 1970 00:00:00 GMT; HttpOnly, "
            + "dsid=tok123; Path=/; Expires=Wed, 21 Oct 2026 07:28:00 GMT; HttpOnly; Secure; SameSite=Lax, "
            + "pbid=b-1; Max-Age=31536000; Path=/"
        let url = URL(string: "https://app-dev.tkeliai.lt/api/driver/auth/verify")!
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                       headerFields: ["Set-Cookie": header])!
        #expect(APIClient.cookie("dsid", in: response) == "tok123")
        #expect(APIClient.cookie("pbid", in: response) == "b-1")
        #expect(APIClient.cookie("lapas_out", in: response) == nil)
        #expect(APIClient.cookie("Path", in: response) == nil)
        #expect(APIClient.cookie("dsid", inHeader: "dsid=old; Path=/,dsid=new; Path=/") == "new")
        #expect(APIClient.cookie("dsid", inHeader: "a=1; Expires=Wed, 21 Oct 2026 07:28:00 GMT") == nil)
        #expect(APIClient.cookie("dsid", inHeader: "dsid=\"q\"; Path=/") == "q")
    }
}
