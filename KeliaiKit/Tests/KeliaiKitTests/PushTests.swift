import Foundation
import Testing
@testable import KeliaiKit

@Suite struct PushTests {
    @Test func tokenHex() {
        let data = Data([0x00, 0x0f, 0xa1, 0xff])
        #expect(ApnsToken.hex(data) == "000fa1ff")
        #expect(ApnsToken.hex(Data()) == "")
        let token = ApnsToken.hex(Data(repeating: 0xab, count: 32))
        #expect(token.count == 64)
        #expect(ApnsToken.isValid(token))
        #expect(!ApnsToken.isValid(String(token.dropLast())))
        #expect(!ApnsToken.isValid(String(repeating: "z", count: 64)))
        #expect(!ApnsToken.isValid(String(repeating: "a", count: 201)))
    }

    @Test func registerInputMatchesServerSchema() throws {
        let data = try JSONEncoder().encode(ApnsRegisterInput(token: "ab", environment: "production"))
        let body = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        #expect(body.count == 2)
        #expect(body["token"] as? String == "ab")
        #expect(body["environment"] as? String == "production")
        let remove = try JSONEncoder().encode(ApnsRemoveInput(token: "ab"))
        let removeBody = try JSONSerialization.jsonObject(with: remove) as? [String: Any] ?? [:]
        #expect(removeBody.count == 1)
        #expect(removeBody["token"] as? String == "ab")
    }

    @Test func remindersDecodeApnsFlag() throws {
        let prefs = #""prefs":{"kinds":[],"time":"08:00","frequency":"daily","custom":false}"#
        let new = #"{"items":[],"available":[],\#(prefs),"push":{"publicKey":null,"devices":2,"apns":true},"readOnly":false}"#
        let r = try JSONDecoder().decode(Reminders.self, from: Data(new.utf8))
        #expect(r.push?.apns == true)
        #expect(r.push?.devices == 2)
        // Senesnis serveris lauko `apns` neturi.
        let old = #"{"items":[],"available":[],\#(prefs),"push":{"publicKey":"B","devices":0},"readOnly":false}"#
        #expect(try JSONDecoder().decode(Reminders.self, from: Data(old.utf8)).push?.apns == nil)
    }

    @Test func testResultDecodes() throws {
        let r = try JSONDecoder().decode(PushTestResult.self, from: Data(#"{"sent":1,"failed":0,"devices":1}"#.utf8))
        #expect(r.sent == 1)
        #expect(try JSONDecoder().decode(PushDevices.self, from: Data(#"{"devices":3}"#.utf8)).devices == 3)
    }

    @Test func routes() {
        #expect(PushRoute.parse("/priminimai") == .reminders)
        #expect(PushRoute.parse("/m/priminimai") == .reminders)
        #expect(PushRoute.parse("/m/keliones-lapai?tvirtinti=1") == .waybills)
        #expect(PushRoute.parse("/technika?machineId=3f2b8a54") == .machine(id: "3f2b8a54"))
        #expect(PushRoute.parse("/technika") == .home)
        #expect(PushRoute.parse("/kazkas-naujo") == .home)
        #expect(PushRoute.parse(nil) == .home)
        #expect(PushRoute.parse("") == .home)
    }
}
