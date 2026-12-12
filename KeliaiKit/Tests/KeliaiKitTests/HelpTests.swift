import Foundation
import Testing
@testable import KeliaiKit

@Suite struct HelpTests {
    @Test func markupSplitsStyles() {
        let spans = HelpMarkup.parse("Spauskite [[Įrašyti]] — **iš karto**, `kel_` ir ''Add''.")
        #expect(spans == [
            HelpSpan(style: .plain, text: "Spauskite "),
            HelpSpan(style: .ui, text: "Įrašyti"),
            HelpSpan(style: .plain, text: " — "),
            HelpSpan(style: .bold, text: "iš karto"),
            HelpSpan(style: .plain, text: ", "),
            HelpSpan(style: .code, text: "kel_"),
            HelpSpan(style: .plain, text: " ir "),
            HelpSpan(style: .italic, text: "Add"),
            HelpSpan(style: .plain, text: "."),
        ])
        #expect(HelpMarkup.plain("**a** [[b]] c") == "a b c")
    }

    @Test func markupKeepsUnclosedMarker() {
        #expect(HelpMarkup.parse("kaina * 2 ir [[be galo") == [HelpSpan(style: .plain, text: "kaina * 2 ir [[be galo")])
        #expect(HelpMarkup.parse("") == [])
    }

    @Test func topicsFollowFeatures() {
        #expect(HelpContent.topics.map(\.id) == [
            "ziniarastis", "keliones-lapai", "lapas-telefone", "ivaz", "kitu-imoniu-zmones",
            "mano-valandos-ir-technika", "di-asistentas",
        ])
        #expect(HelpContent.visibleTopics(features: []).isEmpty)
        #expect(HelpContent.visibleTopics(features: ["field", "mcp"]).map(\.id) == [
            "kitu-imoniu-zmones", "mano-valandos-ir-technika", "di-asistentas",
        ])
    }

    /// Visuose tekstuose žymekliai uždaryti (kitaip ekrane liktų `**` ar `[[`).
    @Test func markupIsBalancedEverywhere() {
        let sections = HelpContent.topics.flatMap(\.sections) + PilotGuideContent.sections
        let texts = sections.flatMap { $0.blocks.flatMap(\.texts) }
            + PilotGuideContent.facts + [PilotGuideContent.lead, PilotGuideContent.feedbackNote]
        #expect(texts.count > 150)
        for text in texts {
            let plain = HelpMarkup.parse(text).filter { $0.style == .plain }.map(\.text).joined()
            #expect(!plain.contains("**") && !plain.contains("[[") && !plain.contains("]]") && !plain.contains("`"),
                    "\(text)")
        }
    }

    @Test func sectionIdsAreUnique() {
        for topic in HelpContent.topics {
            #expect(Set(topic.sections.map(\.id)).count == topic.sections.count, "\(topic.id)")
        }
        #expect(PilotGuideContent.toc.map(\.id) == PilotGuideContent.sections.map(\.id))
    }

    @Test func placeholdersAreReplaced() {
        let vars = ["url": "https://app.example/api/mcp", "host": "app.example"]
        let mcp = HelpContent.topics.first { $0.id == "di-asistentas" }
        let filled = (mcp?.sections ?? []).map { $0.replacing(vars) }.flatMap { $0.blocks.flatMap(\.texts) }
        #expect(filled.contains("https://app.example/api/mcp"))
        #expect(filled.contains { $0.contains("`claude mcp add --transport http keliai https://app.example/api/mcp`") })
        let pilot = PilotGuideContent.sections.map { $0.replacing(vars) }.flatMap { $0.blocks.flatMap(\.texts) }
        #expect(pilot.contains { $0.contains("**app.example**") })
        #expect(!(filled + pilot).contains { $0.contains("{url}") || $0.contains("{host}") })
    }

    @Test func mcpToolsMarkWriting() {
        let mcp = HelpContent.topics.first { $0.id == "di-asistentas" }
        let rows = (mcp?.sections ?? []).flatMap(\.blocks).compactMap { block -> [[String]]? in
            if case .table(let head, let rows) = block, head.first == "Įrankis" { return rows }
            return nil
        }.first ?? []
        #expect(rows.count == 38)
        #expect(rows.first { $0[0] == "`planuoti`" }?[1].hasSuffix("su „Leisti ir rašyti“).") == true)
        #expect(rows.first { $0[0] == "`planas`" }?[1] == "Objekto planas pasirinktam laikotarpiui iki 92 dienų.")
    }
}

@Suite struct ReminderGuideTests {
    @Test func defaultsByPosition() {
        #expect(ReminderRules.defaultKinds(position: "DV", roles: ["FOREMAN"]) == ["fact"])
        #expect(ReminderRules.defaultKinds(position: "PV", roles: ["MANAGER"]) == ["factTeam", "approvals"])
        #expect(ReminderRules.defaultKinds(position: "TD", roles: ["EXECUTIVE"]) == ["approvals"])
        #expect(ReminderRules.defaultKinds(position: "DIR", roles: ["EXECUTIVE"]) == ["factTeam"])
        #expect(ReminderRules.defaultKinds(position: "SK", roles: ["MANAGER"]).isEmpty)
        #expect(ReminderRules.defaultKinds(position: nil, roles: ["FOREMAN"]) == ["fact"])
        #expect(ReminderRules.defaultKinds(position: nil, roles: ["FOREMAN", "MANAGER"]).isEmpty)
    }

    @Test func optionalByPosition() {
        #expect(ReminderRules.optionalKinds(position: "DV") == ["hours"])
        #expect(ReminderRules.optionalKinds(position: "PV") == ["fact", "hours"])
        #expect(ReminderRules.optionalKinds(position: "TD") == ["fact", "factTeam", "hours"])
        #expect(ReminderRules.optionalKinds(position: "SK") == ["fact", "factTeam", "approvals", "hours"])
        #expect(ReminderRules.availableKinds(inManagers: false, manager: false).isEmpty)
    }

    @Test func dutyRuleDecodesPositions() throws {
        let json = """
        {"id":"r","title":"Ataskaita","note":null,"positions":["PV","DV"],"every":"WEEK","active":true,
         "schedule":"Kas savaitę","current":{"period":"2026-12-07","from":"2026-12-07","due":"2026-12-11","visible":true}}
        """
        let rule = try JSONDecoder().decode(DutyRule.self, from: Data(json.utf8))
        #expect(rule.positions == ["PV", "DV"])
    }
}
