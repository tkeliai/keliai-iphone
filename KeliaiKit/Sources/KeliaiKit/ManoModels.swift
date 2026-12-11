import Foundation

// Darbuotojo savitarna „Mano“ (`/api/self`): modeliai pagal OpenAPI schemas `Self*`.
// Išvardijimai — eilutės (nežinoma reikšmė neturi sugriauti ekrano), `null` laukai — neprivalomi.

// MARK: - Prisijungimas

/// `POST /api/self/auth/code`.
public struct ManoCodeInput: Codable, Sendable, Equatable {
    public var phone: String

    public init(phone: String) {
        self.phone = phone
    }
}

/// `POST /api/self/auth/verify`.
public struct ManoVerifyInput: Codable, Sendable, Equatable {
    public var phone: String
    public var code: String

    public init(phone: String, code: String) {
        self.phone = phone
        self.code = code
    }
}

/// Atsakymas į kodo prašymą (`SelfCodeSent`, `SelfAckCodeSent`): užmaskuotas numeris ir po kiek sekundžių galima kartoti.
public struct ManoCodeSent: Codable, Sendable, Equatable {
    public let phone: String
    public let retryAfter: Int?
    public let minutes: Int?
    /// Tik demonstracinėje aplinkoje be SMS paslaugos.
    public let demoCode: String?
}

/// Prisijungęs žmogus (`SelfMe`).
public struct ManoMe: Codable, Sendable, Equatable {
    public struct Company: Codable, Sendable, Equatable {
        public let name: String
        public let shortName: String
        public let color: String?
    }

    /// Kurios skiltys žmogui rodomos (moduliai jo įmonėje).
    public struct Sections: Codable, Sendable, Equatable {
        public let balance: Bool
        public let documents: Bool
        public let familiarizations: Bool
        public let timesheet: Bool
        public let acks: Bool

        public init(balance: Bool = false, documents: Bool = false, familiarizations: Bool = false,
                    timesheet: Bool = false, acks: Bool = false) {
            self.balance = balance
            self.documents = documents
            self.familiarizations = familiarizations
            self.timesheet = timesheet
            self.acks = acks
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            balance = try c.decodeIfPresent(Bool.self, forKey: .balance) ?? false
            documents = try c.decodeIfPresent(Bool.self, forKey: .documents) ?? false
            familiarizations = try c.decodeIfPresent(Bool.self, forKey: .familiarizations) ?? false
            timesheet = try c.decodeIfPresent(Bool.self, forKey: .timesheet) ?? false
            acks = try c.decodeIfPresent(Bool.self, forKey: .acks) ?? false
        }
    }

    public let name: String
    public let company: Company
    public let sections: Sections
    /// Sesija baigsis vėliausiai (ISO laikas).
    public let expiresAt: String?
    /// Po kiek minučių be veiksmų sesija baigiasi.
    public let idleMinutes: Int?
    /// `SMS` arba `STAFF`.
    public let via: String?
}

// MARK: - Pradžia

/// `GET /api/self/home`.
public struct ManoHome: Codable, Sendable, Equatable {
    public struct Balance: Codable, Sendable, Equatable {
        public let type: String
        public let balance: Double
        public let after: Double
    }

    public struct NextLeave: Codable, Sendable, Equatable {
        public let type: String
        public let from: String
        public let to: String
        public let pending: Bool?
    }

    public let balance: Balance?
    public let nextLeave: NextLeave?
    public let familiarizationsRequired: Int
    public let familiarizationsOverdue: Int
    public let documentsEnding: Int
    public let documentsExpired: Int
    public let acksWaiting: Int
    public let acksOverdue: Int
    /// Šio mėnesio valandos minutėmis; `nil` — žiniaraščio kortelės nėra.
    public let monthMinutes: Int?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        balance = try c.decodeIfPresent(Balance.self, forKey: .balance)
        nextLeave = try c.decodeIfPresent(NextLeave.self, forKey: .nextLeave)
        familiarizationsRequired = try c.decodeIfPresent(Int.self, forKey: .familiarizationsRequired) ?? 0
        familiarizationsOverdue = try c.decodeIfPresent(Int.self, forKey: .familiarizationsOverdue) ?? 0
        documentsEnding = try c.decodeIfPresent(Int.self, forKey: .documentsEnding) ?? 0
        documentsExpired = try c.decodeIfPresent(Int.self, forKey: .documentsExpired) ?? 0
        acksWaiting = try c.decodeIfPresent(Int.self, forKey: .acksWaiting) ?? 0
        acksOverdue = try c.decodeIfPresent(Int.self, forKey: .acksOverdue) ?? 0
        monthMinutes = try c.decodeIfPresent(Int.self, forKey: .monthMinutes)
    }

    /// Reikia susipažinti: įmonės dokumentai + Vecticum.
    public var waiting: Int { acksWaiting + familiarizationsRequired }
    public var overdue: Int { acksOverdue + familiarizationsOverdue }
    /// Dokumentų terminų įspėjimai.
    public var ending: Int { documentsExpired + documentsEnding }
}

// MARK: - Atostogos

/// `GET /api/self/leave`.
public struct ManoLeave: Codable, Sendable, Equatable {
    public struct Row: Codable, Sendable, Equatable {
        public let type: String
        public let planned: Double?
        public let pending: Double?
        public let balance: Double
        public let after: Double?
    }

    public struct Request: Codable, Sendable, Equatable {
        public let type: String
        public let from: String?
        public let to: String?
        public let days: Double?
        /// Vecticum būsena, kaip įrašyta.
        public let status: String?
        /// `approved`, `pending`, `other`.
        public let state: String?
        /// `all`, `part` arba `nil`.
        public let cancelled: String?
        public let regNo: String?

        /// Būsena darbuotojui, kaip vebe.
        public var stateText: String {
            switch cancelled {
            case "all": return "atšaukta"
            case "part": return "iš dalies atšaukta"
            default: break
            }
            switch state {
            case "approved": return "patvirtinta"
            case "pending": return "laukia patvirtinimo"
            default: return status ?? ""
            }
        }
    }

    public struct Period: Codable, Sendable, Equatable {
        public let from: String
        public let to: String
    }

    /// `nil` — likutis darbuotojui nerodomas.
    public let balance: [Row]?
    public let asOf: String?
    public let requests: [Request]
    /// `nil` — žiniaraščio kortelės nėra.
    public let sick: [Period]?
}

// MARK: - Dokumentai

/// `GET /api/self/documents`.
public struct ManoDocuments: Codable, Sendable, Equatable {
    public struct Document: Codable, Sendable, Equatable {
        public let type: String
        /// `professional`, `diploma`, `identity`, `other`.
        public let category: String?
        public let issued: String?
        public let expires: String?
        /// `expired`, `soon`, `active` arba `nil`.
        public let ending: String?

        public var categoryText: String {
            switch category {
            case "professional": return "Profesinis"
            case "diploma": return "Diplomas"
            case "identity": return "Asmens dokumentas"
            case "other": return "Kita"
            default: return category ?? ""
            }
        }

        /// „išduotas … · galioja iki …“ (kaip vebe).
        public var datesText: String {
            (issued.map { "išduotas \($0)" } ?? "") + (expires.map { " · galioja iki \($0)" } ?? "")
        }
    }

    public struct Education: Codable, Sendable, Equatable {
        public let institution: String
        public let degree: String?
        public let date: String?

        public var text: String {
            institution + (degree.map { " · \($0)" } ?? "") + (date.map { " · \($0)" } ?? "")
        }
    }

    public let documents: [Document]
    public let education: [Education]
}

// MARK: - Susipažinimai (Vecticum)

/// `GET /api/self/familiarizations`.
public struct ManoFamiliarizations: Codable, Sendable, Equatable {
    public struct Item: Codable, Sendable, Equatable {
        public let title: String
        /// `done`, `required`, `archived`.
        public let state: String?
        public let deadline: String?
        public let doneAt: String?
        public let overdue: Bool?

        /// „Susipažinta 2026-11-02“, „Reikia susipažinti · iki … · vėluoja“.
        public var stateText: String {
            let label: String
            switch state {
            case "done": label = "Susipažinta"
            case "required": label = "Reikia susipažinti"
            case "archived": label = "Archyvas"
            default: label = state ?? ""
            }
            var text = label
            if let doneAt, !doneAt.isEmpty { text += " \(doneAt)" }
            if state == "required", let deadline, !deadline.isEmpty { text += " · iki \(deadline)" }
            if overdue == true { text += " · vėluoja" }
            return text
        }
    }

    public let items: [Item]
}

// MARK: - Valandos

/// `GET /api/self/hours?month=YYYY-MM`.
public struct ManoHours: Codable, Sendable, Equatable {
    public struct Entry: Codable, Sendable, Equatable {
        public let site: String
        public let minutes: Int
        /// `DRAFT`, `SUBMITTED`, `APPROVED`, `RETURNED`.
        public let status: String?

        public var statusText: String {
            switch status {
            case "DRAFT": return "juodraštis"
            case "SUBMITTED": return "laukia"
            case "APPROVED": return "patvirtinta"
            case "RETURNED": return "grąžinta"
            default: return status ?? ""
            }
        }
    }

    public struct Day: Codable, Sendable, Equatable {
        public let date: String
        public let entries: [Entry]
        public let minutes: Int
    }

    public let month: String?
    /// `false` — žiniaraščio kortelės nėra.
    public let linked: Bool
    public let days: [Day]
    public let totalMinutes: Int
}

// MARK: - Profilis

/// Vadovo kontaktai (tik darbo telefonas ir el. paštas).
public struct ManoContact: Codable, Sendable, Equatable {
    public let name: String
    public let jobTitle: String?
    public let unit: String?
    public let phone: String?
    public let email: String?
    public let away: Bool?
}

/// `GET /api/self/profile`.
public struct ManoProfile: Codable, Sendable, Equatable {
    public struct Job: Codable, Sendable, Equatable {
        public let from: String
        public let jobTitle: String?
        public let unit: String?

        public var text: String {
            "\(from) · \(jobTitle ?? "—")" + (unit.map { " · \($0)" } ?? "")
        }
    }

    public let name: String?
    public let employeeNo: String?
    public let jobTitle: String?
    public let unit: String?
    public let company: String?
    public let hireDate: String?
    public let workPhone: String?
    /// Prisijungimo (asmeninis) numeris — užmaskuotas.
    public let loginPhone: String?
    public let jobs: [Job]
    public let manager: ManoContact?
    public let managerSubstitute: ManoContact?
    public let chain: [ManoContact]

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        employeeNo = try c.decodeIfPresent(String.self, forKey: .employeeNo)
        jobTitle = try c.decodeIfPresent(String.self, forKey: .jobTitle)
        unit = try c.decodeIfPresent(String.self, forKey: .unit)
        company = try c.decodeIfPresent(String.self, forKey: .company)
        hireDate = try c.decodeIfPresent(String.self, forKey: .hireDate)
        workPhone = try c.decodeIfPresent(String.self, forKey: .workPhone)
        loginPhone = try c.decodeIfPresent(String.self, forKey: .loginPhone)
        jobs = try c.decodeIfPresent([Job].self, forKey: .jobs) ?? []
        manager = try c.decodeIfPresent(ManoContact.self, forKey: .manager)
        managerSubstitute = try c.decodeIfPresent(ManoContact.self, forKey: .managerSubstitute)
        chain = try c.decodeIfPresent([ManoContact].self, forKey: .chain) ?? []
    }
}

// MARK: - Saugumas

/// `GET /api/self/sessions`.
public struct ManoSessions: Codable, Sendable, Equatable {
    public struct Session: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let current: Bool?
        public let createdAt: String
    }

    public let sessions: [Session]
}

// MARK: - Įmonės dokumentai susipažinti (v109)

/// Vienas dokumentas susipažinti (`SelfAcks.items`).
public struct ManoAck: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let category: String?
    public let number: String?
    public let description: String?
    public let versionNo: Int?
    public let fileName: String?
    public let bytes: Int?
    public let dueDate: String?
    public let openedAt: String?
    public let ackAt: String?
    /// `pending`, `opened`, `overdue`, `done`, `cancelled`.
    public let state: String?

    public init(id: String, title: String, category: String? = nil, number: String? = nil, description: String? = nil,
                versionNo: Int? = nil, fileName: String? = nil, bytes: Int? = nil, dueDate: String? = nil,
                openedAt: String? = nil, ackAt: String? = nil, state: String? = nil) {
        self.id = id
        self.title = title
        self.category = category
        self.number = number
        self.description = description
        self.versionNo = versionNo
        self.fileName = fileName
        self.bytes = bytes
        self.dueDate = dueDate
        self.openedAt = openedAt
        self.ackAt = ackAt
        self.state = state
    }

    public var isDone: Bool { state == "done" }
    public var isOverdue: Bool { state == "overdue" }
    /// Patvirtinti galima tik atidarytą.
    public var isOpened: Bool { openedAt?.isEmpty == false }

    /// Darbuotojui — antruoju asmeniu.
    public var stateText: String {
        switch state {
        case "pending": return "Dar neatidarėte"
        case "opened": return "Atidarėte, bet nepatvirtinote"
        case "overdue": return "Terminas praėjo"
        case "done": return "Susipažinote"
        case "cancelled": return "Atšaukta"
        default: return state ?? ""
        }
    }

    public var categoryText: String {
        switch category {
        case "RULES": return "Darbo tvarkos taisyklės"
        case "JOB": return "Pareigybės aprašymas"
        case "SAFETY": return "Darbuotojų sauga ir sveikata"
        case "FIRE": return "Priešgaisrinė sauga"
        case "POLICY": return "Politikos (lygios galimybės, smurto ir priekabiavimo prevencija, darbo apmokėjimas)"
        case "PRIVACY": return "Asmens duomenų apsauga, stebėjimas darbe"
        case "ORDER": return "Įsakymai"
        case "OTHER": return "Kita"
        case "TERMS": return "Darbo sąlygos ir jų pakeitimai"
        case "TRAINING": return "Mokymai"
        default: return category ?? ""
        }
    }

    /// „Įsakymai · Nr. 12 · 2 versija“.
    public var metaText: String {
        var text = categoryText
        if let number, !number.isEmpty { text += " · Nr. \(number)" }
        if let versionNo { text += " · \(versionNo) versija" }
        return text
    }

    /// Laikino failo vardas peržiūrai: be kelio skyriklių, su `.pdf`.
    public var safeFileName: String {
        let raw = (fileName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var name = String(raw.map { (c: Character) -> Character in "/\\:".contains(c) ? "_" : c })
        if name.isEmpty || name.hasPrefix(".") { name = "dokumentas.pdf" }
        if !name.lowercased().hasSuffix(".pdf") { name += ".pdf" }
        return name
    }
}

/// `GET /api/self/acks`.
public struct ManoAcks: Codable, Sendable, Equatable {
    public let enabled: Bool?
    public let items: [ManoAck]

    public init(enabled: Bool? = nil, items: [ManoAck]) {
        self.enabled = enabled
        self.items = items
    }

    /// Vienu kodu patvirtinama iki tiek dokumentų (`staffAckBatchMax`).
    public static let batchMax = 50

    public var waiting: [ManoAck] { items.filter { !$0.isDone } }
    public var done: [ManoAck] { items.filter(\.isDone) }
    /// Laukiantys ir jau atidaryti — juos galima pažymėti „Perskaičiau“.
    public var ready: [ManoAck] { waiting.filter(\.isOpened) }

    /// Pažymėti id, kurie vis dar gali būti patvirtinti (sąrašas galėjo pasikeisti).
    public func selected(_ picked: [String]) -> [String] {
        let ok = Set(ready.map(\.id))
        return picked.filter { ok.contains($0) }
    }
}

/// `POST /api/self/acks/code`.
public struct ManoAckCodeInput: Codable, Sendable, Equatable {
    public var ids: [String]

    public init(ids: [String]) {
        self.ids = ids
    }
}

/// `POST /api/self/acks/confirm`.
public struct ManoAckConfirmInput: Codable, Sendable, Equatable {
    public var ids: [String]
    public var code: String

    public init(ids: [String], code: String) {
        self.ids = ids
        self.code = code
    }
}

/// Atsakymas į patvirtinimą (`SelfAckConfirmed`).
public struct ManoAckConfirmed: Codable, Sendable, Equatable {
    public let confirmed: Int
    public let ackAt: String?
}
