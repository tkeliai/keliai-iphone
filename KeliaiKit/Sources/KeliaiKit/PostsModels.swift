import Foundation

// Objekto žurnalas („Įrašai") — `keliai-app/docs/openapi.json`: Post, PostList, PostInput ir kt.

/// Trumpa nuoroda į objektą (`{id, code, name}`) — bendra keliems moduliams.
public struct SiteBrief: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: String
    public let code: String
    public let name: String

    public init(id: String, code: String, name: String) {
        self.id = id
        self.code = code
        self.name = name
    }

    /// „2603 · Gimnazijos g." (`siteLabel`).
    public var label: String { "\(code) · \(name)" }
}

public struct PostAuthor: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
}

public struct PostPhoto: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: String
    public let width: Double?
    public let height: Double?
}

public struct PostComment: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let author: PostAuthor
    public let text: String
    public let createdAt: String
    public let canDelete: Bool?
}

public struct SitePost: Codable, Sendable, Equatable, Identifiable {
    public struct Work: Codable, Sendable, Equatable {
        public let id: String
        public let no: String?
        public let description: String
    }

    public struct Resolved: Codable, Sendable, Equatable {
        public let at: String
        public let by: PostAuthor?
        public let note: String?
    }

    public let id: String
    public let siteId: String
    public let siteCode: String?
    public let kind: String
    public let text: String
    public let day: String
    public let work: Work?
    public let lat: Double?
    public let lng: Double?
    public let createdAt: String
    public let author: PostAuthor
    public let photos: [PostPhoto]
    public let commentCount: Int
    public let comments: [PostComment]
    public let canDelete: Bool?
    public let resolved: Resolved?
    public let canResolve: Bool?
}

public struct PostList: Codable, Sendable {
    public let posts: [SitePost]
    public let cursor: String?
}

/// `POST /api/posts` — `.strict()`: neprivalomi laukai siunčiami tik kai yra.
public struct PostInput: Encodable, Sendable {
    public let siteId: String
    public let kind: String
    public let text: String
    public let day: String?
    public let estimateLineId: String?
    public let lat: Double?
    public let lng: Double?

    public init(siteId: String, kind: String, text: String, day: String?, estimateLineId: String? = nil,
                lat: Double? = nil, lng: Double? = nil) {
        self.siteId = siteId
        self.kind = kind
        self.text = text
        self.day = day
        self.estimateLineId = estimateLineId
        self.lat = lat
        self.lng = lng
    }
}

public struct PostCommentInput: Encodable, Sendable {
    public let text: String

    public init(text: String) {
        self.text = text
    }
}

public struct PostResolveInput: Encodable, Sendable {
    public let note: String?

    public init(note: String?) {
        self.note = note
    }
}

/// Tuščias JSON kūnas `{}` (pvz. `POST /api/tasks/{id}/reopen`).
public struct EmptyBody: Codable, Sendable {
    public init() {}
}

public enum PostRules {
    public static let textMax = 2000
    public static let commentTextMax = 1000
    public static let photosPerUpload = 5
    public static let kinds = ["NOTE", "DEFECT", "DONE", "SAFETY"]

    /// Įrašo rūšis lietuviškai (`kindLabel`).
    public static func kindLabel(_ kind: String) -> String {
        switch kind {
        case "NOTE": "Pastaba"
        case "DEFECT": "Trūkumas"
        case "DONE": "Atlikta"
        case "SAFETY": "Sauga"
        default: kind
        }
    }

    /// Nuotraukos adresas: `t` — miniatiūra (320 px), `full` — iki 1600 px.
    public static func photoPath(_ photoId: String) -> String { "/api/posts/photos/\(photoId)" }

    /// OpenStreetMap nuoroda su smeigtuku (`osmUrl`).
    public static func mapURL(lat: Double, lng: Double) -> URL? {
        URL(string: "https://www.openstreetmap.org/?mlat=\(lat)&mlon=\(lng)#map=17/\(lat)/\(lng)")
    }
}

/// ISO laiko žymos rodymas Vilniaus laiku (`postTime`, `dateTime`).
public enum IsoStamp {
    public static func date(_ iso: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: iso)
    }

    private static func parts(_ date: Date) -> DateComponents {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = LocalDate.vilnius
        return cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    }

    /// Kalendorinė diena Vilniuje (`dayIn`); neatpažinta žyma — pirmi 10 ženklų.
    public static func day(_ iso: String) -> String {
        guard let d = date(iso) else { return String(iso.prefix(10)) }
        return LocalDate.today(now: d).description
    }

    /// „14:32".
    public static func time(_ iso: String) -> String {
        guard let d = date(iso) else { return "" }
        let c = parts(d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// „2026-12-11 14:32".
    public static func dateTime(_ iso: String) -> String {
        guard date(iso) != nil else { return String(iso.prefix(16)).replacingOccurrences(of: "T", with: " ") }
        return "\(day(iso)) \(time(iso))"
    }

    /// „šiandien 14:32", „vakar 08:10" arba „09-18 14:32" (`postTime`).
    public static func relative(_ iso: String, now: Date = Date()) -> String {
        let today = LocalDate.today(now: now)
        let d = Self.day(iso)
        let t = time(iso)
        if d == today.description { return "šiandien \(t)" }
        if d == today.adding(days: -1).description { return "vakar \(t)" }
        return "\(String(d.dropFirst(5))) \(t)"
    }

    /// „09-18" iš `YYYY-MM-DD…` (`md`).
    public static func md(_ day: String) -> String { String(day.prefix(10).dropFirst(5)) }
}
