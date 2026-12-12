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
    public let code: String?
    public let active: Bool?

    public init(id: String, name: String, code: String? = nil, active: Bool? = true) {
        self.id = id
        self.name = name
        self.code = code
        self.active = active
    }
}

public struct MaterialsCatalog: Codable, Sendable, Equatable {
    public let materials: [MaterialItem]
    public let suppliers: [MaterialSupplier]

    public init(materials: [MaterialItem], suppliers: [MaterialSupplier]) {
        self.materials = materials
        self.suppliers = suppliers
    }

    /// Katalogas su nauja (ką tik sukurta) medžiaga.
    public func adding(_ material: MaterialItem) -> MaterialsCatalog {
        MaterialsCatalog(materials: materials.filter { $0.id != material.id } + [material], suppliers: suppliers)
    }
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
    public let estimateLineId: String?
    public let work: String?
    public let note: String?
    public let imported: Bool?
    public let updatedBy: String?
    public let updatedVia: String?
    public let version: Int?

    public init(id: String, materialId: String, materialName: String, unit: String, quantity: Double,
                estimateLineId: String? = nil, work: String? = nil, note: String? = nil, version: Int? = nil) {
        self.id = id
        self.materialId = materialId
        self.materialName = materialName
        self.unit = unit
        self.quantity = quantity
        self.estimateLineId = estimateLineId
        self.work = work
        self.note = note
        imported = nil
        updatedBy = nil
        updatedVia = nil
        self.version = version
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
        public let estimateLineId: String?
        public let work: String?
        public let note: String?
        public let deliveredQty: Double?

        /// Kiek dar negauta pagal šią eilutę.
        public var remaining: Double { max(0, Rules.round4(quantity - (deliveredQty ?? 0))) }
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
    public let supplierId: String?
    public let supplierName: String?
    public let deliverTo: String?
    public let address: String?
    public let contact: String?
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
        public let orderLineId: String?
        public let note: String?
    }

    public let id: String
    public let siteId: String
    public let date: String
    public let source: String
    public let supplierId: String?
    public let supplierName: String?
    public let orderId: String?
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
    public struct Line: Codable, Sendable, Equatable, Identifiable {
        public let materialId: String
        public let name: String
        public let unit: String
        public let code: String?
        public let quantity: Double
        public let scrapped: Double?
        public let avgPrice: Double?
        public let value: Double?
        public let works: [String]?

        public var id: String { materialId }
    }

    public let id: String
    public let no: Int
    public let siteCode: String?
    public let siteName: String?
    public let month: String
    public let status: String
    public let actId: String?
    public let actNumber: Int?
    public let basis: String?
    public let note: String?
    public let dvConfirmed: MaterialSignature?
    public let pvConfirmed: MaterialSignature?
    public let booked: MaterialSignature?
    public let version: Int?
    public let lines: [Line]?
    public let total: Double?
    public let usages: Int?
    public let pricesFixed: Bool?
    public let pending: Int?
}

/// Nurašymo kortelė (`GET /api/materials/writeoffs/{id}`): dokumentas, aktai pagrindui, įrašai.
public struct MaterialWriteOffCard: Codable, Sendable, Equatable {
    public struct Act: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let number: Int
        public let month: String
        public let status: String
    }

    public let writeOff: MaterialWriteOff
    public let acts: [Act]
    public let usages: [MaterialUsage]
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

/// `POST /api/materials/deliveries`, `PUT …/{id}` — pristatymas („Gauta"). Kaip vebe: neprivalomi laukai — `null`.
public struct MaterialDeliveryInput: Encodable, Sendable {
    public struct Line: Encodable, Sendable {
        public let materialId: String
        public let quantity: Double
        public let unitPrice: Double?
        public let orderLineId: String?
        public let note: String?

        public init(materialId: String, quantity: Double, unitPrice: Double? = nil, orderLineId: String? = nil,
                    note: String? = nil) {
            self.materialId = materialId
            self.quantity = quantity
            self.unitPrice = unitPrice
            self.orderLineId = orderLineId
            self.note = note
        }

        enum CodingKeys: String, CodingKey { case materialId, quantity, unitPrice, orderLineId, note }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(materialId, forKey: .materialId)
            try c.encode(quantity, forKey: .quantity)
            try c.encodeOrNull(unitPrice, forKey: .unitPrice)
            try c.encodeOrNull(orderLineId, forKey: .orderLineId)
            try c.encodeOrNull(note, forKey: .note)
        }
    }

    public let siteId: String
    public let date: String
    public let source: String
    public let supplierId: String?
    public let orderId: String?
    public let docNo: String?
    public let invoiceNo: String?
    public let note: String?
    public let lines: [Line]
    /// Redaguojant — privaloma.
    public let version: Int?

    public init(siteId: String, date: String, source: String, supplierId: String?, orderId: String? = nil,
                docNo: String?, invoiceNo: String? = nil, note: String?, lines: [Line], version: Int? = nil) {
        self.siteId = siteId
        self.date = date
        self.source = source
        self.supplierId = supplierId
        self.orderId = orderId
        self.docNo = docNo
        self.invoiceNo = invoiceNo
        self.note = note
        self.lines = lines
        self.version = version
    }

    enum CodingKeys: String, CodingKey {
        case siteId, date, source, supplierId, orderId, docNo, invoiceNo, note, lines, version
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(siteId, forKey: .siteId)
        try c.encode(date, forKey: .date)
        try c.encode(source, forKey: .source)
        try c.encodeOrNull(supplierId, forKey: .supplierId)
        try c.encodeOrNull(orderId, forKey: .orderId)
        try c.encodeOrNull(docNo, forKey: .docNo)
        try c.encodeOrNull(invoiceNo, forKey: .invoiceNo)
        try c.encodeOrNull(note, forKey: .note)
        try c.encode(lines, forKey: .lines)
        try c.encodeIfPresent(version, forKey: .version)
    }
}

/// `POST /api/materials/orders`, `PUT …/{id}` — medžiagų poreikis / užsakymas.
public struct MaterialOrderInput: Encodable, Sendable {
    public struct Line: Encodable, Sendable {
        /// Esamos eilutės id (redaguojant); be jo — nauja.
        public let id: String?
        public let materialId: String
        public let quantity: Double
        public let spec: String?
        public let unitPrice: Double?
        public let estimateLineId: String?
        public let note: String?

        public init(id: String? = nil, materialId: String, quantity: Double, spec: String? = nil,
                    unitPrice: Double? = nil, estimateLineId: String? = nil, note: String? = nil) {
            self.id = id
            self.materialId = materialId
            self.quantity = quantity
            self.spec = spec
            self.unitPrice = unitPrice
            self.estimateLineId = estimateLineId
            self.note = note
        }

        enum CodingKeys: String, CodingKey { case id, materialId, quantity, spec, unitPrice, estimateLineId, note }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encodeIfPresent(id, forKey: .id)
            try c.encode(materialId, forKey: .materialId)
            try c.encode(quantity, forKey: .quantity)
            try c.encodeOrNull(spec, forKey: .spec)
            try c.encodeOrNull(unitPrice, forKey: .unitPrice)
            try c.encodeOrNull(estimateLineId, forKey: .estimateLineId)
            try c.encodeOrNull(note, forKey: .note)
        }
    }

    public let siteId: String
    public let lines: [Line]
    public let neededBy: String?
    public let deliverTo: String
    public let address: String?
    public let contact: String?
    public let note: String?
    /// Redaguojant — privaloma; kuriant — nenurodoma.
    public let version: Int?

    public init(siteId: String, lines: [Line], neededBy: String?, deliverTo: String = "SITE", address: String? = nil,
                contact: String? = nil, note: String?, version: Int? = nil) {
        self.siteId = siteId
        self.lines = lines
        self.neededBy = neededBy
        self.deliverTo = deliverTo
        self.address = address
        self.contact = contact
        self.note = note
        self.version = version
    }

    enum CodingKeys: String, CodingKey { case siteId, lines, neededBy, deliverTo, address, contact, note, version }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(siteId, forKey: .siteId)
        try c.encode(lines, forKey: .lines)
        try c.encodeOrNull(neededBy, forKey: .neededBy)
        try c.encode(deliverTo, forKey: .deliverTo)
        try c.encodeOrNull(address, forKey: .address)
        try c.encodeOrNull(contact, forKey: .contact)
        try c.encodeOrNull(note, forKey: .note)
        try c.encodeIfPresent(version, forKey: .version)
    }
}

/// `POST /api/materials/orders/{id}/place` — PV užsako: tiekėjas, žadėta data, kainos.
public struct MaterialOrderPlaceInput: Encodable, Sendable {
    public struct Price: Encodable, Sendable {
        public let lineId: String
        public let unitPrice: Double?

        public init(lineId: String, unitPrice: Double?) {
            self.lineId = lineId
            self.unitPrice = unitPrice
        }

        enum CodingKeys: String, CodingKey { case lineId, unitPrice }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(lineId, forKey: .lineId)
            try c.encodeOrNull(unitPrice, forKey: .unitPrice)
        }
    }

    public let supplierId: String
    public let expectedDate: String?
    public let deliverTo: String
    public let note: String?
    public let prices: [Price]
    public let version: Int

    public init(supplierId: String, expectedDate: String?, deliverTo: String, note: String?, prices: [Price],
                version: Int) {
        self.supplierId = supplierId
        self.expectedDate = expectedDate
        self.deliverTo = deliverTo
        self.note = note
        self.prices = prices
        self.version = version
    }

    enum CodingKeys: String, CodingKey { case supplierId, expectedDate, deliverTo, note, prices, version }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(supplierId, forKey: .supplierId)
        try c.encodeOrNull(expectedDate, forKey: .expectedDate)
        try c.encode(deliverTo, forKey: .deliverTo)
        try c.encodeOrNull(note, forKey: .note)
        try c.encode(prices, forKey: .prices)
        try c.encode(version, forKey: .version)
    }
}

/// `POST /api/materials/orders/{id}/quotes` — tiekėjo pasiūlymas užsakymo eilutėms.
public struct MaterialQuoteInput: Encodable, Sendable {
    public struct Line: Encodable, Sendable {
        public let orderLineId: String
        public let unitPrice: Double?

        public init(orderLineId: String, unitPrice: Double?) {
            self.orderLineId = orderLineId
            self.unitPrice = unitPrice
        }

        enum CodingKeys: String, CodingKey { case orderLineId, unitPrice }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(orderLineId, forKey: .orderLineId)
            try c.encodeOrNull(unitPrice, forKey: .unitPrice)
        }
    }

    public let supplierId: String
    public let receivedAt: String?
    public let validUntil: String?
    public let deliveryTerms: String?
    public let paymentTerms: String?
    public let lines: [Line]

    public init(supplierId: String, receivedAt: String?, validUntil: String?, deliveryTerms: String?,
                paymentTerms: String?, lines: [Line]) {
        self.supplierId = supplierId
        self.receivedAt = receivedAt
        self.validUntil = validUntil
        self.deliveryTerms = deliveryTerms
        self.paymentTerms = paymentTerms
        self.lines = lines
    }

    enum CodingKeys: String, CodingKey { case supplierId, receivedAt, validUntil, deliveryTerms, paymentTerms, lines }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(supplierId, forKey: .supplierId)
        try c.encodeOrNull(receivedAt, forKey: .receivedAt)
        try c.encodeOrNull(validUntil, forKey: .validUntil)
        try c.encodeOrNull(deliveryTerms, forKey: .deliveryTerms)
        try c.encodeOrNull(paymentTerms, forKey: .paymentTerms)
        try c.encode(lines, forKey: .lines)
    }
}

/// `PUT /api/materials/plan` — kiekis pagal sąmatą (vadovas); `quantity = 0` — pašalinti.
public struct MaterialPlanLineInput: Encodable, Sendable {
    public let id: String?
    public let version: Int?
    public let siteId: String
    public let materialId: String
    public let quantity: Double
    public let estimateLineId: String?
    public let note: String?
    /// Formoje rodytas vienetas; tuščias — nesiunčiamas.
    public let unit: String?

    public init(id: String? = nil, version: Int? = nil, siteId: String, materialId: String, quantity: Double,
                estimateLineId: String?, note: String?, unit: String?) {
        self.id = id
        self.version = version
        self.siteId = siteId
        self.materialId = materialId
        self.quantity = quantity
        self.estimateLineId = estimateLineId
        self.note = note
        self.unit = (unit ?? "").isEmpty ? nil : unit
    }

    enum CodingKeys: String, CodingKey { case id, version, siteId, materialId, quantity, estimateLineId, note, unit }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(id, forKey: .id)
        try c.encodeIfPresent(version, forKey: .version)
        try c.encode(siteId, forKey: .siteId)
        try c.encode(materialId, forKey: .materialId)
        try c.encode(quantity, forKey: .quantity)
        try c.encodeOrNull(estimateLineId, forKey: .estimateLineId)
        try c.encodeOrNull(note, forKey: .note)
        try c.encodeIfPresent(unit, forKey: .unit)
    }
}

/// `POST /api/materials/catalog/materials` — nauja medžiaga iš formos („+ Nauja medžiaga…").
public struct MaterialCreateInput: Encodable, Sendable {
    public let name: String
    public let unit: String

    public init(name: String, unit: String) {
        self.name = name
        self.unit = unit
    }
}

/// `POST /api/materials/writeoffs` — nurašymo juodraštis mėnesiui.
public struct MaterialWriteOffCreateInput: Encodable, Sendable {
    public let siteId: String
    public let month: String

    public init(siteId: String, month: String) {
        self.siteId = siteId
        self.month = month
    }
}

/// `POST /api/materials/writeoffs/{id}/transition` — SUBMIT / APPROVE / BOOK / RETURN.
public struct MaterialWriteOffTransitionInput: Encodable, Sendable {
    public let action: String
    public let version: Int
    public let note: String?
    public let actId: String?
    public let basis: String?
    /// Pagrindas (aktas, etapas) siunčiamas tik tvirtinant (APPROVE).
    public let withBasis: Bool

    public init(action: String, version: Int, note: String?) {
        self.action = action
        self.version = version
        self.note = note
        actId = nil
        basis = nil
        withBasis = false
    }

    public init(approveVersion version: Int, note: String?, actId: String?, basis: String?) {
        action = "APPROVE"
        self.version = version
        self.note = note
        self.actId = actId
        self.basis = basis
        withBasis = true
    }

    enum CodingKeys: String, CodingKey { case action, version, note, actId, basis }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(action, forKey: .action)
        try c.encode(version, forKey: .version)
        try c.encodeOrNull(note, forKey: .note)
        if withBasis {
            try c.encodeOrNull(actId, forKey: .actId)
            try c.encodeOrNull(basis, forKey: .basis)
        }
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

    /// Medžiaga sąraše: „Smėlis (t) · KODAS" (`materialLabel`).
    public static func materialLabel(_ m: MaterialItem) -> String {
        "\(m.name) (\(m.unit))" + ((m.code ?? "").isEmpty ? "" : " · \(m.code ?? "")")
    }

    /// Sąmatos darbas pasirinkime: „1.3 Aprašymas · m2" (`WorkSelect`).
    public static func workLabel(_ w: SiteMaterials.Work) -> String {
        let no = (w.no ?? "").isEmpty ? "" : "\(w.no ?? "") "
        let unit = (w.unit ?? "").isEmpty ? "" : " · \(w.unit ?? "")"
        return no + String(w.description.prefix(70)) + unit
    }

    /// Eilutės iš užsakymo naujam pristatymui: likęs kiekis; pilnai gautos — praleidžiamos.
    public static func openLines(_ order: MaterialOrder) -> [MaterialOrder.Line] {
        order.lines.filter { $0.quantity - ($0.deliveredQty ?? 0) > 0 }
    }

    /// Mėnesio įrašai, dar neįtraukti į nurašymą (sunaudota ir brokas).
    public static func pendingWriteOff(_ usages: [MaterialUsage]) -> Int {
        usages.filter { $0.writeOffId == nil && ($0.kind == "USED" || $0.kind == "SCRAPPED") }.count
    }

    /// Parašas „Vardas, 2026-12-01" arba „—".
    public static func signature(_ s: MaterialSignature?) -> String {
        guard let s else { return "—" }
        return "\(s.name), \(String(s.at.prefix(10)))"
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
