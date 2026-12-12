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
            public let materialId: String?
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

/// Vietinis važtaraštis redagavimui (`GET /api/ivaz/local/{id}`, v81).
public struct IvazLocalDoc: Codable, Sendable, Equatable, Identifiable {
    public struct Supplier: Codable, Sendable, Equatable {
        public let id: String
        public let name: String
        public let code: String?
    }

    public struct Line: Codable, Sendable, Equatable {
        public let materialId: String
        public let materialName: String
        public let unit: String
        public let quantity: Double
    }

    public struct Photo: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let width: Int?
        public let height: Int?
    }

    public let id: String
    public let version: Int
    public let status: String
    public let date: String
    public let time: String?
    public let docNo: String
    public let supplier: Supplier
    public let site: SiteBrief?
    public let unloadAddress: String?
    public let loadAddress: String?
    public let carrierName: String?
    public let vehicle: String?
    public let driver: String?
    public let note: String?
    public let lines: [Line]
    public let photos: [Photo]
    public let canEdit: Bool
    public let locked: Bool
    public let twin: String?
}

/// `POST /api/ivaz/local`, `PUT /api/ivaz/local/{id}` — vietinis važtaraštis. Tiekėjas — `supplierId`
/// arba naujas (`supplierName` ir, jei žinomas, `supplierCode`).
public struct IvazLocalInput: Encodable, Sendable {
    public struct Line: Encodable, Sendable {
        public let materialId: String
        public let quantity: Double
        /// Vienetas, kurį matė forma (pasikeitęs kataloge → 409).
        public let unit: String

        public init(materialId: String, quantity: Double, unit: String) {
            self.materialId = materialId
            self.quantity = quantity
            self.unit = unit
        }
    }

    public let date: String
    public let time: String?
    public let docNo: String
    public let supplier: IvazSupplierChoice
    public let siteId: String?
    public let unloadAddress: String?
    public let loadAddress: String?
    public let carrierName: String?
    public let vehicle: String?
    public let driver: String?
    public let note: String?
    public let lines: [Line]
    public let version: Int?

    public init(date: String, time: String?, docNo: String, supplier: IvazSupplierChoice, siteId: String?,
                unloadAddress: String?, loadAddress: String?, carrierName: String?, vehicle: String?, driver: String?,
                note: String?, lines: [Line], version: Int?) {
        self.date = date
        self.time = time
        self.docNo = docNo
        self.supplier = supplier
        self.siteId = siteId
        self.unloadAddress = unloadAddress
        self.loadAddress = loadAddress
        self.carrierName = carrierName
        self.vehicle = vehicle
        self.driver = driver
        self.note = note
        self.lines = lines
        self.version = version
    }

    enum CodingKeys: String, CodingKey {
        case date, time, docNo, supplierId, supplierName, supplierCode, siteId, unloadAddress, loadAddress, carrierName,
             vehicle, driver, note, lines, enteredVia, version
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(date, forKey: .date)
        try c.encodeOrNull(time, forKey: .time)
        try c.encode(docNo, forKey: .docNo)
        switch supplier {
        case let .existing(id):
            try c.encode(id, forKey: .supplierId)
        case let .new(name, code):
            try c.encode(name, forKey: .supplierName)
            try c.encodeOrNull(code, forKey: .supplierCode)
        }
        try c.encodeOrNull(siteId, forKey: .siteId)
        try c.encodeOrNull(unloadAddress, forKey: .unloadAddress)
        try c.encodeOrNull(loadAddress, forKey: .loadAddress)
        try c.encodeOrNull(carrierName, forKey: .carrierName)
        try c.encodeOrNull(vehicle, forKey: .vehicle)
        try c.encodeOrNull(driver, forKey: .driver)
        try c.encodeOrNull(note, forKey: .note)
        try c.encode(lines, forKey: .lines)
        try c.encode("MOBILE", forKey: .enteredVia)
        try c.encodeIfPresent(version, forKey: .version)
    }
}

/// Tiekėjas vietiniam važtaraščiui: iš katalogo arba naujas.
public enum IvazSupplierChoice: Sendable, Equatable {
    case existing(String)
    case new(name: String, code: String?)
}

/// Įvesto tiekėjo teksto ir kodo reikšmė (`LocalForm`): ką siųsti ir kokią užuominą rodyti.
public struct IvazSupplierMatch: Sendable, Equatable {
    public let choice: IvazSupplierChoice
    /// Užuomina po lauku; `nil` — nerodoma (ir įmonės kodo laukas nerodomas).
    public let hint: String?
    public let warn: Bool
    /// Keli tiekėjai tuo pačiu pavadinimu ir kodas neįrašytas — išsaugoti negalima.
    public let ambiguous: Bool
}

/// `POST /api/ivaz/material-map` — tiekėjo prekė → mūsų medžiaga.
public struct IvazMaterialMapInput: Encodable, Sendable {
    public let consignorCode: String
    public let productKey: String
    public let materialId: String?
    public let skip: Bool
    public let factor: Double
    /// Medžiagos vienetas, kuriam skaičiuotas daugiklis; nenurodytas — nesiunčiamas.
    public let materialUnit: String?

    public init(consignorCode: String, productKey: String, materialId: String?, skip: Bool, factor: Double,
                materialUnit: String? = nil) {
        self.consignorCode = consignorCode
        self.productKey = productKey
        self.materialId = materialId
        self.skip = skip
        self.factor = factor
        self.materialUnit = materialUnit
    }

    enum CodingKeys: String, CodingKey { case consignorCode, productKey, materialId, skip, factor, materialUnit }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(consignorCode, forKey: .consignorCode)
        try c.encode(productKey, forKey: .productKey)
        try c.encodeOrNull(materialId, forKey: .materialId)
        try c.encode(skip, forKey: .skip)
        try c.encode(factor, forKey: .factor)
        try c.encodeIfPresent(materialUnit, forKey: .materialUnit)
    }
}

public enum IvazLocalRules {
    /// Nuotraukų riba vienam važtaraščiui (kaip serveryje).
    public static let photosMax = 6
    /// Eilučių riba vienam važtaraščiui (`ivazLocalLinesMax`).
    public static let linesMax = 30

    /// Tiekėjas sąraše su įmonės kodu (`supplierLabel`).
    public static func supplierLabel(name: String, code: String?) -> String {
        guard let code, !code.isEmpty, !name.contains("(\(code))") else { return name }
        return "\(name) (\(code))"
    }

    private static func low(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// Tiekėjas pagal įvestą tekstą ir kodą: tikslus sąrašo įrašas — jo id; kitaip — pagal pavadinimą ir kodą.
    public static func supplier(text: String, code rawCode: String, suppliers: [MaterialSupplier],
                                current: String? = nil) -> IvazSupplierMatch {
        let name = text.trimmingCharacters(in: .whitespaces)
        let code = rawCode.trimmingCharacters(in: .whitespaces)
        let byLabel = suppliers.filter { low(supplierLabel(name: $0.name, code: $0.code)) == low(text) }
        if let s = byLabel.first(where: { $0.id == current }) ?? byLabel.first, !name.isEmpty {
            return IvazSupplierMatch(choice: .existing(s.id), hint: nil, warn: false, ambiguous: false)
        }
        let fresh = IvazSupplierChoice.new(name: name, code: code.isEmpty ? nil : code)
        if name.isEmpty { return IvazSupplierMatch(choice: fresh, hint: nil, warn: false, ambiguous: false) }
        let byName = suppliers.filter { low($0.name) == low(text) }
        let missing = "Tokio tiekėjo kataloge nėra — bus naujas tiekėjas."
        if !code.isEmpty {
            if let s = suppliers.first(where: { $0.code == code }) {
                let label = supplierLabel(name: s.name, code: s.code)
                return IvazSupplierMatch(choice: fresh, hint: "Šiuo kodu kataloge yra „\(label)“ — bus naudojamas jis.",
                                         warn: false, ambiguous: false)
            }
            if byName.count == 1, (byName[0].code ?? "").isEmpty {
                return IvazSupplierMatch(choice: fresh,
                                         hint: "Tiekėjui „\(byName[0].name)“ bus įrašytas šis įmonės kodas.",
                                         warn: false, ambiguous: false)
            }
            return IvazSupplierMatch(
                choice: fresh,
                hint: byName.isEmpty ? missing : "Šiuo pavadinimu kataloge yra kitas kodas — bus naujas tiekėjas.",
                warn: true, ambiguous: false)
        }
        if byName.count == 1 {
            let label = supplierLabel(name: byName[0].name, code: byName[0].code)
            return IvazSupplierMatch(
                choice: .existing(byName[0].id),
                hint: "Kataloge: „\(label)“ — bus naudojamas jis. Kita įmonė? Įrašykite jos kodą.",
                warn: false, ambiguous: false)
        }
        if byName.count > 1 {
            return IvazSupplierMatch(
                choice: fresh,
                hint: "Kataloge keli tiekėjai tokiu pavadinimu — pasirinkite iš sąrašo arba įrašykite kodą.",
                warn: true, ambiguous: true)
        }
        return IvazSupplierMatch(choice: fresh, hint: missing, warn: true, ambiguous: false)
    }

    /// Kiekio patikra kaip serveryje: teigiamas, ne daugiau kaip 3 skaitmenys po kablelio; `nil` — tinka.
    public static func quantityError(_ value: Double) -> String? {
        if value <= 0 { return "kiekis turi būti didesnis už nulį" }
        if value > 1e9 || abs((value * 1000).rounded() / 1000 - value) > 1e-9 {
            return "ne daugiau kaip 3 skaitmenys po kablelio"
        }
        return nil
    }

    private static let unitAliases: [String: String] = [
        "t": "t", "tonos": "t", "tona": "t", "tne": "t", "kg": "kg", "kgm": "kg", "g": "g", "gramas": "g",
        "m3": "m3", "m*3": "m3", "m³": "m3", "mtq": "m3", "m2": "m2", "m*2": "m2", "m²": "m2", "mtk": "m2",
        "m": "m", "mtr": "m", "vnt": "vnt", "pcs": "vnt", "vnt.": "vnt", "km": "km", "kilometrai": "km",
    ]
    private static let mass: [String: Double] = ["t": 1, "kg": 0.001, "g": 0.000001]

    /// Tiekėjų mato vienetai rašomi įvairiai („T", „Tonos", „M*3") — suvedami į vieną (`ivazUnit`).
    public static func unit(_ unit: String) -> String {
        let u = unit.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\u{00a0}" })
            .joined(separator: " ").lowercased()
        return unitAliases[u] ?? u
    }

    /// Daugiklis iš važtaraščio vieneto į medžiagos vienetą (kg → t = 0,001); `nil` — vienetai nesuderinami.
    public static func factor(from: String, to: String) -> Double? {
        let a = unit(from)
        let b = unit(to)
        if a == b { return 1 }
        if let x = mass[a], let y = mass[b] { return x / y }
        return nil
    }

    /// Daugiklis tekstu su kableliu („0,001") — `factorText`.
    public static func factorText(_ value: Double) -> String {
        Format.number(value, maxFraction: 6).replacingOccurrences(of: "\u{00a0}", with: "")
    }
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
