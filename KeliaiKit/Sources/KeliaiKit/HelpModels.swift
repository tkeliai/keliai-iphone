import Foundation

// Pagalbos ir piloto instrukcijos turinys (veb `features/help`, `features/pilot`) — struktūra be UI.
// Tekstai statiniai, kaip vebe; ženklinimas tekste: `**pusjuodis**`, `[[mygtuko pavadinimas]]`,
// `` `kodas` ``, `''kursyvas''`. `{url}` ir `{host}` pakeičiami tikru serverio adresu.

/// Teksto atkarpa su stiliumi.
public struct HelpSpan: Sendable, Equatable {
    public enum Style: Sendable, Equatable {
        case plain, bold, ui, code, italic
    }

    public let style: Style
    public let text: String

    public init(style: Style, text: String) {
        self.style = style
        self.text = text
    }
}

public enum HelpMarkup {
    private static let markers: [(open: String, close: String, style: HelpSpan.Style)] = [
        ("**", "**", .bold),
        ("[[", "]]", .ui),
        ("`", "`", .code),
        ("''", "''", .italic),
    ]

    /// Suskaido tekstą į atkarpas; neuždarytas žymeklis lieka paprastu tekstu.
    public static func parse(_ source: String) -> [HelpSpan] {
        var spans: [HelpSpan] = []
        var plain = ""
        var rest = Substring(source)
        while !rest.isEmpty {
            var matched = false
            for marker in markers where rest.hasPrefix(marker.open) {
                let after = rest.dropFirst(marker.open.count)
                if let end = after.range(of: marker.close) {
                    if !plain.isEmpty {
                        spans.append(HelpSpan(style: .plain, text: plain))
                        plain = ""
                    }
                    spans.append(HelpSpan(style: marker.style, text: String(after[after.startIndex..<end.lowerBound])))
                    rest = after[end.upperBound...]
                    matched = true
                }
                break
            }
            if !matched {
                plain.append(rest.removeFirst())
            }
        }
        if !plain.isEmpty {
            spans.append(HelpSpan(style: .plain, text: plain))
        }
        return spans
    }

    /// Tekstas be žymeklių (pvz. ekrano skaitytuvui ar paieškai).
    public static func plain(_ source: String) -> String {
        parse(source).map(\.text).joined()
    }
}

/// Kortelė „Ką tikriname": pavadinimas, kas, kodėl.
public struct HelpCard: Sendable, Equatable {
    public let title: String
    public let text: String
    public let why: String

    public init(_ title: String, _ text: String, why: String) {
        self.title = title
        self.text = text
        self.why = why
    }
}

/// Laiko juostos eilutė; `key` — paryškinta.
public struct HelpTimelineItem: Sendable, Equatable {
    public let when: String
    public let text: String
    public let key: Bool

    public init(_ when: String, _ text: String, key: Bool = false) {
        self.when = when
        self.text = text
        self.key = key
    }
}

/// Išskleidžiamas klausimas.
public struct HelpFaq: Sendable, Equatable {
    public let question: String
    public let answer: String

    public init(_ question: String, _ answer: String) {
        self.question = question
        self.answer = answer
    }
}

/// Turinio blokas. Lentelė telefone rodoma eilučių kortelėmis.
public enum HelpBlock: Sendable, Equatable {
    case subheading(String)
    case paragraph(String)
    case muted(String)
    case bullets([String])
    case numbers([String])
    /// Paryškintas blokas („Trumpai, kaip tai veikia").
    case box([HelpBlock])
    /// Geltona pastaba.
    case note(String)
    /// Mėlyna informacija.
    case info(String)
    case table(head: [String], rows: [[String]])
    /// Kodo ar adreso eilutė su „Kopijuoti".
    case code(String)
    case cards([HelpCard])
    case timeline([HelpTimelineItem])
    /// Rolės antraštė: kas, pavadinimas, žymos (antra — gintarinė).
    case role(who: String, title: String, tags: [String])
    /// Sunumeruotas žingsnis su vidiniais blokais; `title` gali būti tuščias.
    case step(n: Int, title: String, blocks: [HelpBlock])
    case faq([HelpFaq])
    /// Mygtukas „Pranešti" (programėlėje jau yra — čia tik nuoroda į jį).
    case feedback

    /// Pakeičia `{raktas}` reikšmėmis visuose tekstuose.
    public func replacing(_ vars: [String: String]) -> HelpBlock {
        func r(_ s: String) -> String { HelpContent.fill(s, vars) }
        switch self {
        case .subheading(let s): return .subheading(r(s))
        case .paragraph(let s): return .paragraph(r(s))
        case .muted(let s): return .muted(r(s))
        case .bullets(let items): return .bullets(items.map(r))
        case .numbers(let items): return .numbers(items.map(r))
        case .box(let blocks): return .box(blocks.map { $0.replacing(vars) })
        case .note(let s): return .note(r(s))
        case .info(let s): return .info(r(s))
        case .table(let head, let rows): return .table(head: head, rows: rows.map { $0.map(r) })
        case .code(let s): return .code(r(s))
        case .cards, .timeline, .role, .faq, .feedback: return self
        case .step(let n, let title, let blocks):
            return .step(n: n, title: r(title), blocks: blocks.map { $0.replacing(vars) })
        }
    }

    /// Visi bloko tekstai (testams ir paieškai).
    public var texts: [String] {
        switch self {
        case .subheading(let s), .paragraph(let s), .muted(let s), .note(let s), .info(let s), .code(let s):
            return [s]
        case .bullets(let items), .numbers(let items): return items
        case .box(let blocks): return blocks.flatMap(\.texts)
        case .table(let head, let rows): return head + rows.flatMap { $0 }
        case .cards(let cards): return cards.flatMap { [$0.title, $0.text, $0.why] }
        case .timeline(let items): return items.flatMap { [$0.when, $0.text] }
        case .role(let who, let title, let tags): return [who, title] + tags
        case .step(_, let title, let blocks): return [title] + blocks.flatMap(\.texts)
        case .faq(let items): return items.flatMap { [$0.question, $0.answer] }
        case .feedback: return []
        }
    }
}

/// Skyrius; `title` tuščias — be antraštės.
public struct HelpSection: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let blocks: [HelpBlock]

    public init(_ id: String, _ title: String, _ blocks: [HelpBlock]) {
        self.id = id
        self.title = title
        self.blocks = blocks
    }

    public func replacing(_ vars: [String: String]) -> HelpSection {
        HelpSection(id, title, blocks.map { $0.replacing(vars) })
    }
}

/// Pagalbos tema (veb `helpTopics`).
public struct HelpTopic: Sendable, Equatable, Identifiable {
    /// Veb adreso dalis: `/pagalba/<id>`.
    public let id: String
    public let title: String
    /// Vienas sakinys temų sąraše.
    public let description: String
    /// SF Symbols pavadinimas.
    public let symbol: String
    /// Tema rodoma tik kai šis modulis veikia (`mode.features`); `nil` — visada.
    public let feature: String?
    public let sections: [HelpSection]

    public init(id: String, title: String, description: String, symbol: String, feature: String?,
                sections: [HelpSection]) {
        self.id = id
        self.title = title
        self.description = description
        self.symbol = symbol
        self.feature = feature
        self.sections = sections
    }
}

public enum HelpContent {
    public static let pilotTitle = "Piloto instrukcija"
    public static let pilotDescription = "Ką pilote tikriname ir ką kiekvienas dalyvis daro."
    public static let empty = "Šioje aplinkoje įjungtiems moduliams instrukcijų dar nėra."

    /// Temos tokia tvarka, kaip vebe.
    public static let topics: [HelpTopic] = [
        HelpArticles.ziniarastis,
        HelpArticles.kelionesLapai,
        HelpArticles.lapasTelefone,
        HelpArticles.ivaz,
        HelpArticles.kitosImones,
        HelpArticles.manoValandos,
        HelpArticles.mcp,
    ]

    /// Temos, kurias mato naudotojas: be modulio sąlygos arba su veikiančiu moduliu (`visibleTopics`).
    public static func visibleTopics(features: [String]) -> [HelpTopic] {
        topics.filter { topic in
            guard let feature = topic.feature else { return true }
            return features.contains(feature)
        }
    }

    static func fill(_ text: String, _ vars: [String: String]) -> String {
        var out = text
        for (key, value) in vars {
            out = out.replacingOccurrences(of: "{\(key)}", with: value)
        }
        return out
    }
}
