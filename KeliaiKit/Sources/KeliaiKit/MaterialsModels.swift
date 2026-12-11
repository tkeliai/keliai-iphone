import Foundation

// Medžiagos — openapi: SiteMaterials, MaterialsCatalog, Material*Row, Material*Input.

public struct MaterialItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let unit: String
    public let category: String?
    public let code: String?
    public let active: Bool?

    public init(id: String, name: String, unit: String, category: String? = nil, code: String? = nil) {
        self.id = id
        self.name = name
        self.unit = unit
        self.category = category
        self.code = code
        active = true
    }
}

public struct MaterialSupplier: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let active: Bool?
}

public struct MaterialsCatalog: Codable, Sendable, Equatable {
    public let materials: [MaterialItem]
    public let suppliers: [MaterialSupplier]
}

public struct MaterialBalance: Codable, Sendable, Equatable, Identifiable {
    public let materialId: String
    public let name: String
    public let unit: String
    public let code: String?
    public let received: Double
    public let transferredIn: Double?
    public let used: Double
    public let returned: Double?
    public let transferred: Double?
    public let scrapped: Double?
    public let balance: Double
    public let avgPrice: Double?
    public let receivedValue: Double?
    public let usedValue: Double?

    public var id: String { materialId }

    public init(materialId: String, name: String, unit: String, received: Double = 0, used: Double = 0,
                scrapped: Double = 0, balance: Double = 0) {
        self.materialId = materialId
        self.name = name
        self.unit = unit
        code = nil
        self.received = received
        transferredIn = nil
        self.used = used
        returned = nil
        transferred = nil
        self.scrapped = scrapped
        self.balance = balance
        avgPrice = nil
        receivedValue = nil
        usedValue = nil
    }
}

public struct MaterialPlanRow: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let materialId: String
    public let materialName: String
    public let unit: String
    public let quantity: Double

    public init(id: String, materialId: String, materialName: String, unit: String, quantity: Double) {
        self.id = id
        self.materialId = materialId
        self.materialName = materialName
        self.unit = unit
        self.quantity = quantity
    }
}

public struct MaterialOrder: Codable, Sendable, Equatable, Identifiable {
    public struct Line: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let materialId: String
        public let materialName: String
        public let unit: String
        public let spec: String?
        public let quantity: Double
        public let unitPrice: Double?
        public let work: String?
        public let deliveredQty: Double?
    }

    public struct Quote: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let supplierName: String
        public let receivedAt: String?
        public let deliveryTerms: String?
        public let paymentTerms: String?
        public let chosen: Bool?
        public let total: Double?
        public let complete: Bool?
    }

    public let id: String
    public let no: Int
    public let siteId: String
    public let status: String
    public let supplierName: String?
    public let deliverTo: String?
    public let neededBy: String?
    public let expectedDate: String?
    public let orderedAt: String?
    public let note: String?
    public let requestedById: String?
    public let requestedBy: String?
    public let orderedBy: String?
    public let version: Int
    public let createdAt: String
    public let lines: [Line]
    public let total: Double?
    public let quotes: [Quote]?
}

public struct MaterialDelivery: Codable, Sendable, Equatable, Identifiable {
    public struct Line: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let materialId: String
        public let materialName: String
        public let unit: String
        public let quantity: Double
        public let unitPrice: Double?
    }

    public let id: String
    public let siteId: String
    public let date: String
    public let source: String
    public let supplierName: String?
    public let orderNo: Int?
    public let docNo: String?
    public let invoiceNo: String?
    public let note: String?
    public let receivedBy: String?
    public let version: Int?
    public let lines: [Line]
    public let total: Double?
    public let ivaz: Bool?
    public let locked: Bool?
}

public struct MaterialUsage: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let siteId: String
    public let date: String
    public let materialId: String
    public let materialName: String
    public let unit: String
    public let quantity: Double
    public let kind: String
    public let estimateLineId: String?
    public let work: String?
    public let toSiteId: String?
    public let toSiteCode: String?
    public let note: String?
    public let writeOffId: String?
    public let writeOffNo: Int?
    public let writeOffStatus: String?
    public let locked: Bool?
    public let recordedBy: String?
    public let version: Int
}

public struct MaterialSignature: Codable, Sendable, Equatable {
    public let name: String
    public let at: String
}

public struct MaterialWriteOff: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let no: Int
    public let month: String
    public let status: String
    public let dvConfirmed: MaterialSignature?
    public let pvConfirmed: MaterialSignature?
    public let booked: MaterialSignature?
    public let total: Double?
    public let usages: Int?
}

public struct SiteMaterials: Codable, Sendable, Equatable {
    public struct Work: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let no: String?
        public let description: String
        public let unit: String?
        public let section: String?
    }

    public let siteId: String
    public let month: String
    public let locked: Bool
    public let balances: [MaterialBalance]
    public let plan: [MaterialPlanRow]
    public let orders: [MaterialOrder]
    public let deliveries: [MaterialDelivery]
    public let usages: [MaterialUsage]
    public let writeOffs: [MaterialWriteOff]
    public let works: [Work]
    public let sites: [SiteBrief]
}

// MARK: - Įrašymas

/// `PUT /api/materials/usage` — sunaudojimo įrašas; `quantity = 0` — pašalinti.
public struct MaterialUsageInput: Encodable, Sendable {
    public let id: String?
    public let siteId: String
    public let date: String
    public let materialId: String
    public let quantity: Double
    public let kind: String
    public let estimateLineId: String?
    public let toSiteId: String?
    public let note: String?
    public let version: Int?

    public init(id: String? = nil, siteId: String, date: String, materialId: String, quantity: Double, kind: String,
                estimateLineId: String? = nil, toSiteId: String? = nil, note: String? = nil, version: Int? = nil) {
        self.id = id
        self.siteId = siteId
        self.date = date
        self.materialId = materialId
        self.quantity = quantity
        self.kind = kind
        self.estimateLineId = estimateLineId
        self.toSiteId = toSiteId
        self.note = note
        self.version = version
    }

    enum CodingKeys: String, CodingKey {
        case id, siteId, date, materialId, quantity, kind, estimateLineId, toSiteId, note, version
    }

    /// Kaip vebe: darbas, objektas ir pastaba siunčiami visada (`null` — nuimti).
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(id, forKey: .id)
        try c.encodeIfPresent(version, forKey: .version)
        try c.encode(siteId, forKey: .siteId)
        try c.encode(date, forKey: .date)
        try c.encode(materialId, forKey: .materialId)
        try c.encode(quantity, forKey: .quantity)
        try c.encode(kind, forKey: .kind)
        if let estimateLineId { try c.encode(estimateLineId, forKey: .estimateLineId) } else { try c.encodeNil(forKey: .estimateLineId) }
        if let toSiteId { try c.encode(toSiteId, forKey: .toSiteId) } else { try c.encodeNil(forKey: .toSiteId) }
        if let note { try c.encode(note, forKey: .note) } else { try c.encodeNil(forKey: .note) }
    }
}

/// `POST /api/materials/deliveries` — pristatymas („Gauta").
public struct MaterialDeliveryInput: Encodable, Sendable {
    public struct Line: Encodable, Sendable {
        public let materialId: String
        public let quantity: Double

        public init(materialId: String, quantity: Double) {
            self.materialId = materialId
            self.quantity = quantity
        }
    }

    public let siteId: String
    public let date: String
    public let source: String
    public let supplierId: String?
    public let docNo: String?
    public let note: String?
    public let lines: [Line]

    public init(siteId: String, date: String, source: String, supplierId: String?, docNo: String?, note: String?,
                lines: [Line]) {
        self.siteId = siteId
        self.date = date
        self.source = source
        self.supplierId = supplierId
        self.docNo = docNo
        self.note = note
        self.lines = lines
    }
}

/// `POST /api/materials/orders` — medžiagų poreikis.
public struct MaterialOrderInput: Encodable, Sendable {
    public struct Line: Encodable, Sendable {
        public let materialId: String
        public let quantity: Double
        public let spec: String?

        public init(materialId: String, quantity: Double, spec: String? = nil) {
            self.materialId = materialId
            self.quantity = quantity
            self.spec = spec
        }
    }

    public let siteId: String
    public let lines: [Line]
    public let neededBy: String?
    public let deliverTo: String
    public let note: String?

    public init(siteId: String, lines: [Line], neededBy: String?, deliverTo: String = "SITE", note: String?) {
        self.siteId = siteId
        self.lines = lines
        self.neededBy = neededBy
        self.deliverTo = deliverTo
        self.note = note
    }
}

public struct VersionInput: Encodable, Sendable {
    public let version: Int

    public init(version: Int) {
        self.version = version
    }
}

/// Likučių eilutė su kiekiu pagal sąmatą (`withPlan`).
public struct PlannedBalance: Sendable, Equatable, Identifiable {
    public let materialId: String
    public let name: String
    public let unit: String
    public let code: String?
    public let category: String?
    public let planned: Double?
    public let balance: MaterialBalance?

    public var id: String { materialId }
}

public enum MaterialRules {
    public static let usageKinds = ["USED", "RETURNED", "TRANSFERRED", "SCRAPPED"]

    public static func usageKindLabel(_ kind: String) -> String {
        switch kind {
        case "USED": "Sunaudota darbams"
        case "RETURNED": "Grąžinta į sandėlį"
        case "TRANSFERRED": "Perkelta kitam objektui"
        case "SCRAPPED": "Nurašyta (brokas, nuostolis)"
        default: kind
        }
    }

    public static func orderStatusLabel(_ status: String) -> String {
        switch status {
        case "REQUESTED": "Poreikis"
        case "ORDERED": "Užsakyta"
        case "DELIVERED": "Pristatyta"
        case "CANCELLED": "Atšaukta"
        default: status
        }
    }

    public static func writeOffStatusLabel(_ status: String) -> String {
        switch status {
        case "DRAFT": "Juodraštis"
        case "SUBMITTED": "DV patvirtino"
        case "APPROVED": "PV patvirtino"
        case "BOOKED": "Apskaita nurašė"
        default: status
        }
    }

    public static func deliverToLabel(_ value: String) -> String {
        value == "WAREHOUSE" ? "Į sandėlį" : "Į objektą"
    }

    public static func sourceLabel(_ value: String) -> String {
        value == "WAREHOUSE" ? "Iš sandėlio" : "Iš tiekėjo"
    }

    /// Likučiai + medžiagos, kurios yra tik sąmatoje; grupuojama pagal kategoriją, tada pavadinimą.
    public static func withPlan(balances: [MaterialBalance], plan: [MaterialPlanRow],
                                catalog: [MaterialItem]) -> [PlannedBalance] {
        var meta: [String: MaterialItem] = [:]
        for m in catalog { meta[m.id] = m }
        var planned: [String: Double] = [:]
        var planInfo: [String: MaterialPlanRow] = [:]
        for p in plan {
            planned[p.materialId, default: 0] += p.quantity
            if planInfo[p.materialId] == nil { planInfo[p.materialId] = p }
        }
        var rows: [PlannedBalance] = []
        var seen = Set<String>()
        for b in balances {
            seen.insert(b.materialId)
            rows.append(PlannedBalance(
                materialId: b.materialId, name: b.name, unit: b.unit, code: b.code ?? meta[b.materialId]?.code,
                category: meta[b.materialId]?.category,
                planned: planned[b.materialId].map { Rules.round4($0) }, balance: b))
        }
        for (id, p) in planInfo where !seen.contains(id) {
            rows.append(PlannedBalance(
                materialId: id, name: p.materialName, unit: p.unit, code: meta[id]?.code,
                category: meta[id]?.category, planned: planned[id].map { Rules.round4($0) }, balance: nil))
        }
        return rows.sorted { a, b in
            let ca = a.category ?? "\u{FFFF}"
            let cb = b.category ?? "\u{FFFF}"
            if ca != cb { return ca < cb }
            return a.name.lowercased() < b.name.lowercased()
        }
    }

    /// Pinigai „1 234,50".
    public static func eur(_ value: Double) -> String {
        let s = Format.number(value, maxFraction: 2)
        guard let comma = s.firstIndex(of: ",") else { return s + ",00" }
        let fraction = s[s.index(after: comma)...]
        return fraction.count == 1 ? s + "0" : s
    }
}
