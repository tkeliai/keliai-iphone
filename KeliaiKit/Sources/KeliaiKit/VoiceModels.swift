import Foundation

/// `POST /api/voice/works` atsakymas (v28): pasiūlyti šios dienos darbų kiekiai — serveris nieko neįrašo.
public struct VoiceWorks: Decodable, Sendable, Equatable {
    public struct Item: Decodable, Sendable, Equatable, Identifiable {
        public let estimateLineId: String
        public let no: String?
        public let description: String
        public let unit: String
        /// Pasiūlytas šios dienos kiekis (eilutės vienetais).
        public let quantity: Double
        /// Šiandien jau įrašyta (pasiūlymas jį pakeistų).
        public let currentQty: Double
        public let plannedQty: Double
        /// Ištrauka iš pasakyto teksto.
        public let quote: String

        public var id: String { estimateLineId }
    }

    public let siteId: String
    public let date: String
    /// `audio` arba `text`.
    public let source: String
    public let transcript: String
    public let items: [Item]
    /// Paminėta, bet nesusieta su sąmatos eilute.
    public let unmatched: [String]
    public let model: String
    public let ms: Double

    public init(siteId: String, date: String, source: String, transcript: String, items: [Item],
                unmatched: [String], model: String, ms: Double) {
        self.siteId = siteId
        self.date = date
        self.source = source
        self.transcript = transcript
        self.items = items
        self.unmatched = unmatched
        self.model = model
        self.ms = ms
    }

    /// Tas pats rezultatas tik su nurodytomis eilutėmis (neįrašytos lieka pakartoti).
    public static func keeping(_ r: VoiceWorks, ids: Set<String>) -> VoiceWorks {
        VoiceWorks(siteId: r.siteId, date: r.date, source: r.source, transcript: r.transcript,
                   items: r.items.filter { ids.contains($0.estimateLineId) },
                   unmatched: r.unmatched, model: r.model, ms: r.ms)
    }
}

/// Patvirtintas balso pasiūlymas: eilutė ir šios dienos kiekis.
public struct VoicePick: Sendable, Equatable {
    public let id: String
    public let quantity: Double

    public init(id: String, quantity: Double) {
        self.id = id
        self.quantity = quantity
    }
}

public enum VoiceRules {
    /// Įrašo riba (s) ir dydis (MB) — kaip `@keliai/shared` `voiceMaxSeconds` / `voiceAudioMaxMb`.
    public static let maxSeconds = 90
    public static let maxMegabytes = 4
    public static let textMax = 2000

    /// „1:05".
    public static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)"
    }

    /// Pažymėtų eilučių kiekiai: `nil`, jei kuris nors neteisingas ar ne didesnis už 0.
    public static func chosen(_ items: [VoiceWorks.Item], picked: Set<String>,
                              values: [String: String]) -> [VoicePick]? {
        var out: [VoicePick] = []
        for i in items where picked.contains(i.estimateLineId) {
            guard let n = Rules.parseNumber(values[i.estimateLineId] ?? ""), n > 0 else { return nil }
            out.append(VoicePick(id: i.estimateLineId, quantity: Rules.round4(n)))
        }
        return out.isEmpty ? nil : out
    }
}
