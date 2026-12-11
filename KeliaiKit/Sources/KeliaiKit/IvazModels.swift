import Foundation

// Važtaraščiai (i.VAZ ir vietiniai) — openapi: IvazStatus, IvazGroups, IvazAssignInput ir kt.

public struct IvazStatus: Codable, Sendable, Equatable {
    public struct Run: Codable, Sendable, Equatable {
        public let startedAt: String
        public let finishedAt: String?
        public let fetched: Int?
        public let created: Int?
        public let skipped: Int?
        public let skippedUids: String?
        public let error: String?
        public let by: String?
    }

    public struct Counts: Codable, Sendable, Equatable {
        public let new: Int
        public let assigned: Int
        public let ignored: Int

        enum CodingKeys: String, CodingKey {
            case new = "NEW"
            case assigned = "ASSIGNED"
            case ignored = "IGNORED"
        }

        public func of(_ tab: String) -> Int {
            switch tab {
            case "NEW": new
            case "ASSIGNED": assigned
            default: ignored
            }
        }
    }

    public let configured: Bool
    public let syncMinutes: Int?
    public let certExpires: String?
    public let running: Bool
    public let syncedTo: String?
    public let lastRun: Run?
    public let counts: Counts
    public let canSync: Bool?
}

public struct IvazGroup: Codable, Sendable, Equatable, Identifiable {
    public struct Product: Codable, Sendable, Equatable, Identifiable {
        public struct Map: Codable, Sendable, Equatable {
            public let materialName: String?
            public let materialUnit: String?
            public let skip: Bool
            public let factor: Double?
        }

        public let productKey: String
        public let productCode: String?
        public let description: String
        public let unit: String
        public let quantity: Double
        public let map: Map?
        public let local: Bool?

        public var id: String { "\(productKey)|\(unit)" }
    }

    public struct Doc: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let uid: String?
        public let docNo: String
        public let time: String
        public let carrierName: String?
        public let vehicle: String?
        public let driver: String?
        public let summary: String?
        public let source: String
        public let canEdit: Bool?
        public let photos: Int?
        public let twin: String?

        public var isLocal: Bool { source == "LOCAL" }
    }

    public struct Suggestion: Codable, Sendable, Equatable {
        public let site: SiteBrief
        public let reason: String?
    }

    public struct AI: Codable, Sendable, Equatable {
        public let site: SiteBrief?
        public let ignore: Bool
        public let confidence: String
        public let reason: String?
    }

    public let key: String
    public let day: String
    public let unloadAddress: String
    public let loadAddress: String?
    public let consignorCode: String?
    public let consignorName: String
    public let count: Int
    public let products: [Product]
    public let docs: [Doc]
    public let site: SiteBrief?
    public let suggestion: Suggestion?
    public let suggestIgnore: Bool?
    public let locked: Bool?
    public let ai: AI?
    public let decidedVia: String?

    public var id: String { key }
}

public struct IvazGroups: Codable, Sendable, Equatable {
    public let groups: [IvazGroup]
    public let more: Bool?
}

/// `GET /api/sites?open=1` — objektai pasirinkimui.
public struct IvazSiteList: Codable, Sendable {
    public struct Row: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let code: String
        public let name: String
        public let status: String?
        public let mine: Bool?
    }

    public let sites: [Row]
}

/// Objektas pasirinkimų sąraše (`SiteOption`).
public struct IvazSiteOption: Sendable, Equatable, Identifiable, Hashable {
    public let id: String
    public let code: String
    public let name: String
    public let mine: Bool

    public init(id: String, code: String, name: String, mine: Bool) {
        self.id = id
        self.code = code
        self.name = name
        self.mine = mine
    }

    public var label: String { "\(code) · \(name)" }
}

public struct IvazAssignInput: Encodable, Sendable {
    public let ids: [String]
    public let siteId: String
    public let remember: Bool

    public init(ids: [String], siteId: String, remember: Bool) {
        self.ids = ids
        self.siteId = siteId
        self.remember = remember
    }
}

public struct IvazIgnoreInput: Encodable, Sendable {
    public let ids: [String]
    public let remember: Bool

    public init(ids: [String], remember: Bool) {
        self.ids = ids
        self.remember = remember
    }
}

public struct IvazResetInput: Encodable, Sendable {
    public let ids: [String]

    public init(ids: [String]) {
        self.ids = ids
    }
}

public struct IvazFetchInput: Encodable, Sendable {
    public let uid: String

    public init(uid: String) {
        self.uid = uid
    }
}

public struct IvazActionResult: Codable, Sendable {
    public let count: Int
    public let withoutMaterials: Int?
}

public struct IvazSyncResult: Codable, Sendable {
    public let started: Bool
    public let fetched: Int?
    public let created: Int?
}

public enum IvazRules {
    public static let tabs: [(id: String, title: String)] = [
        ("NEW", "Nauji"), ("ASSIGNED", "Priskirti"), ("IGNORED", "Ne objektui"),
    ]
    /// API vienu kvietimu priima iki 500 važtaraščių.
    public static let chunk = 500

    public static func confidenceLabel(_ value: String) -> String {
        switch value {
        case "HIGH": "tikras"
        case "MEDIUM": "gana tikras"
        case "LOW": "nelabai tikras"
        default: value
        }
    }

    /// Siūlomas objektas: įsiminta vieta ar kodas adrese, kitaip — DI, kai bent „gana tikras".
    public static func suggestedSite(_ g: IvazGroup) -> SiteBrief? {
        if let s = g.suggestion { return s.site }
        if let ai = g.ai, !ai.ignore, ai.confidence != "LOW" { return ai.site }
        return nil
    }

    /// Objektai pasirinkimui: mano — pirmi, po jų vedami sistemoje, tada kiti (`useSiteOptions`).
    public static func options(_ rows: [IvazSiteList.Row]) -> [IvazSiteOption] {
        rows.sorted { a, b in
            let ma = a.mine ?? false
            let mb = b.mine ?? false
            if ma != mb { return ma }
            let aa = a.status == "ACTIVE"
            let ab = b.status == "ACTIVE"
            if aa != ab { return aa }
            return a.code < b.code
        }
        .map { IvazSiteOption(id: $0.id, code: $0.code, name: $0.name, mine: $0.mine ?? false) }
    }

    /// Siūlomas objektas gali būti ir užbaigtas — tada jis pridedamas prie pasirinkimų.
    public static func withSuggested(_ sites: [IvazSiteOption], _ g: IvazGroup) -> [IvazSiteOption] {
        guard let s = suggestedSite(g), !sites.contains(where: { $0.id == s.id }) else { return sites }
        return [IvazSiteOption(id: s.id, code: s.code, name: s.name, mine: false)] + sites
    }

    /// Paieška grupėse: tiekėjas, adresai, objektas, prekės, numeriai, automobilis (`groupMatches`).
    public static func matches(_ g: IvazGroup, search: String) -> Bool {
        let s = search.trimmingCharacters(in: .whitespaces).lowercased()
        if s.isEmpty { return true }
        var parts: [String] = [g.consignorName, g.consignorCode ?? "", g.unloadAddress, g.loadAddress ?? "",
                               g.site?.label ?? "", g.suggestion?.site.label ?? ""]
        for p in g.products { parts.append("\(p.description) \(p.map?.materialName ?? "")") }
        for d in g.docs { parts.append("\(d.uid ?? "") \(d.docNo) \(d.vehicle ?? "") \(d.carrierName ?? "")") }
        return parts.joined(separator: " ").lowercased().contains(s)
    }

    /// Nesusietos prekės ir ar visos prekės — „ne medžiaga" (`mappingState`).
    public static func mapping(_ g: IvazGroup) -> (unmapped: Int, noMaterials: Bool) {
        let unmapped = g.products.filter { $0.map == nil && !($0.local ?? false) }.count
        let noMaterials = !g.products.isEmpty && g.products.allSatisfy { $0.map?.skip ?? false }
        return (unmapped, noMaterials)
    }

    /// i.VAZ numeris nuo popieriaus: `R02FRJ-20261116`; netinkamas — `nil`.
    public static func normalizeUid(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespaces).uppercased()
        let parts = t.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, (4...12).contains(parts[0].count), parts[1].count == 8,
              parts[0].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
              parts[1].allSatisfy({ $0.isASCII && $0.isNumber })
        else { return nil }
        return t
    }

    /// Įspėjimas likus ≤ 30 d. iki sertifikato pabaigos (ir jam pasibaigus) — `certWarning`.
    public static func certWarning(_ iso: String?, now: Date = Date()) -> String? {
        guard let iso, let end = IsoStamp.date(iso) else { return nil }
        let days = Int((end.timeIntervalSince(now) / 86400).rounded(.up))
        if days > 30 { return nil }
        let date = IsoStamp.day(iso)
        return days < 0
            ? "Sertifikatas nebegalioja nuo \(date) — važtaraščiai neskaitomi, jį reikia atnaujinti i.MAS."
            : "Sertifikatas baigia galioti \(date) (liko \(days) d.), jį reikia atnaujinti i.MAS."
    }

    /// „2026-12-11 14:32" iš ISO be juostos keitimo (`localTime`).
    public static func localTime(_ s: String) -> String {
        String(s.prefix(16)).replacingOccurrences(of: "T", with: " ")
    }
}
