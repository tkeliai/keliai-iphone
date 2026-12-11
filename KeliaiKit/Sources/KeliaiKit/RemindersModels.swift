import Foundation

// Priminimai, užduotys ir „Mano veiksmai" — openapi: Reminders, TaskList, Duties, AuditEventsPage.

public struct ReminderItem: Codable, Sendable, Equatable, Identifiable {
    public struct TaskRef: Codable, Sendable, Equatable {
        public let id: String
        public let overdue: Bool?
        public let note: String?
        public let mine: Bool?
    }

    public struct DutyRef: Codable, Sendable, Equatable {
        public let ruleId: String
        public let period: String
        public let overdue: Bool?
        public let note: String?
    }

    public let id: String
    /// `task` | `duty` | `fact` | `factTeam` | `approvals` | `hours`.
    public let kind: String
    public let site: SiteBrief?
    public let title: String
    public let detail: String
    public let dates: [String]
    public let dismissKeys: [String]
    public let href: String?
    public let task: TaskRef?
    public let duty: DutyRef?
}

public struct ReminderPrefs: Codable, Sendable, Equatable {
    public let kinds: [String]
    public let time: String
    public let frequency: String
    public let custom: Bool?
}

public struct Reminders: Codable, Sendable, Equatable {
    public struct Push: Codable, Sendable, Equatable {
        public let devices: Int?
    }

    public let items: [ReminderItem]
    public let prefs: ReminderPrefs
    public let available: [String]
    public let push: Push?
    public let readOnly: Bool?
}

public struct ReminderKeysInput: Encodable, Sendable {
    public let keys: [String]

    public init(keys: [String]) {
        self.keys = keys
    }
}

public struct ReminderPrefsInput: Encodable, Sendable {
    public let kinds: [String]
    public let time: String
    public let frequency: String

    public init(kinds: [String], time: String, frequency: String) {
        self.kinds = kinds
        self.time = time
        self.frequency = frequency
    }
}

public enum ReminderRules {
    /// Sąrašo įrašų rūšys rodymo tvarka (`reminderItemKinds`).
    public static let itemKinds = ["task", "duty", "fact", "factTeam", "approvals", "hours"]

    public static func title(_ kind: String) -> String {
        switch kind {
        case "task": "Užduotys"
        case "duty": "Pareigų užduotys"
        case "fact": "Nesuvestas faktas mano objektuose"
        case "factTeam": "Kas nesuvedė fakto"
        case "approvals": "Laukia mano sprendimo"
        case "hours": "Nesuvestos valandos"
        default: kind
        }
    }

    public static func hint(_ kind: String) -> String {
        switch kind {
        case "fact": "Praėjusios darbo dienos, kai pagal planą buvo darbų, o atliktų kiekių neįrašyta."
        case "factTeam": "Objektai, kurių darbų vadovas nesuvedė fakto (PV — savo objektai, kiti vadovai — visi)."
        case "approvals": "Fakto sulyginimo pasiūlymai ir pateikti darbo įrašai."
        case "hours": "Dienos, kai faktas įrašytas, o žmonių valandų objekte nėra."
        default: ""
        }
    }

    public static func frequencyLabel(_ value: String) -> String {
        value == "weekly" ? "Pirmadieniais" : "Darbo dienomis"
    }

    /// 06:00 … 19:30 kas pusvalandį (`reminderTimes`).
    public static let times: [String] = (0..<28).map { i in
        let m = 6 * 60 + i * 30
        return String(format: "%02d:%02d", m / 60, m % 60)
    }
}

// MARK: - Užduotys

public struct WorkTask: Codable, Sendable, Equatable, Identifiable {
    public struct Assignee: Codable, Sendable, Equatable {
        public let id: String
        public let name: String
    }

    public struct Can: Codable, Sendable, Equatable {
        public let done: Bool
        public let reopen: Bool
        public let edit: Bool
        public let cancel: Bool
    }

    public let id: String
    public let no: Int?
    public let title: String
    public let note: String?
    /// `OPEN` | `DONE` | `CANCELLED`.
    public let status: String
    public let site: SiteBrief?
    public let assignee: Assignee
    public let due: String?
    public let overdue: Bool?
    public let createdBy: String?
    public let forSelf: Bool?
    public let closedAt: String?
    public let closedBy: String?
    public let doneNote: String?
    public let can: Can?
}

public struct WorkTaskList: Codable, Sendable, Equatable {
    public let items: [WorkTask]
    public let more: Bool?
    public let canCreate: Bool?
    public let canSeeAll: Bool?
    public let selfId: String?
}

public struct WorkTaskOptions: Codable, Sendable, Equatable {
    public struct Person: Codable, Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let position: Position?
        public let hasLogin: Bool?
    }

    public let people: [Person]
    public let sites: [SiteBrief]
}

/// `POST /api/tasks` — tuščias `assigneeIds` — sau.
public struct WorkTaskInput: Encodable, Sendable {
    public let title: String
    public let note: String?
    public let siteId: String?
    public let assigneeIds: [String]
    public let due: String?

    public init(title: String, note: String? = nil, siteId: String? = nil, assigneeIds: [String] = [],
                due: String? = nil) {
        self.title = title
        self.note = note
        self.siteId = siteId
        self.assigneeIds = assigneeIds
        self.due = due
    }
}

public struct WorkTaskDoneInput: Encodable, Sendable {
    public let note: String?

    public init(note: String?) {
        self.note = note
    }
}

public struct DutyRule: Codable, Sendable, Equatable, Identifiable {
    public struct Done: Codable, Sendable, Equatable {
        public let at: String
        public let note: String?
        public let by: String?
    }

    public struct Current: Codable, Sendable, Equatable {
        public let period: String
        public let from: String?
        public let due: String
        public let visible: Bool?
    }

    public struct Mine: Codable, Sendable, Equatable {
        public let done: Done?
    }

    public let id: String
    public let title: String
    public let note: String?
    public let active: Bool?
    public let schedule: String?
    public let current: Current
    public let mine: Mine?
}

public struct Duties: Codable, Sendable, Equatable {
    public let items: [DutyRule]
}

public struct DutyDoneInput: Encodable, Sendable {
    public let ruleId: String
    public let period: String

    public init(ruleId: String, period: String) {
        self.ruleId = ruleId
        self.period = period
    }
}

public enum WorkTaskRules {
    public static let titleMax = 200

    public static func statusLabel(_ status: String) -> String {
        switch status {
        case "OPEN": "Neatlikta"
        case "DONE": "Atlikta"
        case "CANCELLED": "Atšaukta"
        default: status
        }
    }

    public static func scopeLabel(_ scope: String) -> String {
        switch scope {
        case "created": "Mano paskirtos"
        case "all": "Visos"
        default: "Man"
        }
    }

    public static func emptyText(_ scope: String) -> String {
        switch scope {
        case "created":
            "Čia — jūsų sukurtos užduotys, sau ir kitiems. Praėjus terminui priminimuose matysite, kas vėluoja."
        case "all": "Visų žmonių užduotys."
        default:
            "Čia — jums paskirtos ir sau užsirašytos užduotys. Jos rodomos ir priminimuose, kol pažymėsite „Atlikta\"."
        }
    }

    /// Eilutė po pavadinimu: objektas · terminas · kam / kas paskyrė (`TaskRow`).
    public static func meta(_ t: WorkTask, scope: String) -> String {
        var parts: [String] = []
        if let s = t.site { parts.append("\(s.code) \(s.name)") }
        parts.append(t.due.map { "Terminas \(IsoStamp.md($0))" } ?? "Be termino")
        if t.forSelf ?? false {
            parts.append(scope == "all" ? "Priminimas sau (\(t.assignee.name))" : "Priminimas sau")
        } else {
            if scope != "mine" { parts.append("Kam: \(t.assignee.name)") }
            if scope != "created", let by = t.createdBy { parts.append("Paskyrė \(by)") }
        }
        return parts.joined(separator: " · ")
    }

    /// Greiti termino mygtukai: šiandien, rytoj, artimiausias penktadienis, be termino.
    public static func dueShortcuts(_ day: LocalDate) -> [(label: String, value: String)] {
        let friday = day.weekStart.adding(days: 4)
        return [
            ("Šiandien", day.description),
            ("Rytoj", day.adding(days: 1).description),
            ("Penktadienį", (friday < day ? friday.adding(days: 7) : friday).description),
            ("Be termino", ""),
        ]
    }
}

// MARK: - Mano veiksmai

public struct AuditEntry: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let action: String
    public let reason: String?
    public let hidden: Bool?
    public let createdAt: String
    public let entity: String?
    public let via: String?
}

public struct AuditEntriesPage: Codable, Sendable, Equatable {
    public let items: [AuditEntry]
    public let nextCursor: String?
}

/// `PUT /api/tasks/{id}` — tušti laukai siunčiami kaip `null` (nuimti).
public struct WorkTaskUpdateInput: Encodable, Sendable {
    public let title: String
    public let note: String?
    public let siteId: String?
    public let assigneeId: String
    public let due: String?

    public init(title: String, note: String?, siteId: String?, assigneeId: String, due: String?) {
        self.title = title
        self.note = note
        self.siteId = siteId
        self.assigneeId = assigneeId
        self.due = due
    }

    enum CodingKeys: String, CodingKey { case title, note, siteId, assigneeId, due }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(title, forKey: .title)
        if let note { try c.encode(note, forKey: .note) } else { try c.encodeNil(forKey: .note) }
        if let siteId { try c.encode(siteId, forKey: .siteId) } else { try c.encodeNil(forKey: .siteId) }
        try c.encode(assigneeId, forKey: .assigneeId)
        if let due { try c.encode(due, forKey: .due) } else { try c.encodeNil(forKey: .due) }
    }
}
