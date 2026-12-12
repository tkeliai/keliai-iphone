import Foundation
import Testing
@testable import KeliaiKit

@Suite struct VoiceTests {
    static let json = """
    {"siteId":"s1","date":"2026-12-12","source":"audio","transcript":"frezavom 300 kvadratų",
     "items":[{"estimateLineId":"l1","no":null,"description":"Frezavimas","unit":"m2","quantity":300,
       "currentQty":0,"plannedQty":250,"quote":"frezavom 300"}],
     "unmatched":["šulinys"],"model":"gemini","ms":1834}
    """

    @Test func decodes() throws {
        let v = try JSONDecoder().decode(VoiceWorks.self, from: Data(Self.json.utf8))
        #expect(v.items.first?.quantity == 300)
        #expect(v.items.first?.no == nil)
        #expect(v.unmatched == ["šulinys"])
    }

    @Test func clock() {
        #expect(VoiceRules.clock(65) == "1:05")
        #expect(VoiceRules.clock(90) == "1:30")
    }

    @Test func chosenValidates() throws {
        let v = try JSONDecoder().decode(VoiceWorks.self, from: Data(Self.json.utf8))
        let ok = VoiceRules.chosen(v.items, picked: ["l1"], values: ["l1": "12,5"])
        #expect(ok?.first?.quantity == 12.5)
        #expect(VoiceRules.chosen(v.items, picked: ["l1"], values: ["l1": "0"]) == nil)
        #expect(VoiceRules.chosen(v.items, picked: [], values: [:]) == nil)
        #expect(VoiceWorks.keeping(v, ids: []).items.isEmpty)
        #expect(VoiceWorks.keeping(v, ids: ["l1"]).items.count == 1)
    }
}
