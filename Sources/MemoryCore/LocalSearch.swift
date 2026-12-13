import Foundation
import NaturalLanguage

/// Candidate selection is a permission boundary, before either ranking pass.
public struct SearchRecord: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let text: String
    public let source: String
    public let time: String
    public let references: [Int64]

    public static func records(in library: Library, project: String, timeline: Bool) -> [Self] {
        if timeline {
            return library.sessions.filter { $0.project == project }.map {
                Self(id: "s:\($0.id)", title: $0.title, text: $0.excerpt,
                     source: $0.app, time: $0.time, references: [$0.id])
            }
        }
        return library.recall(project: project, query: "").map {
            Self(id: "m:\($0.id)", title: $0.kind.rawValue, text: $0.content,
                 source: $0.author, time: "", references: $0.sourceIDs)
        }
    }
}

public struct SearchHit: Identifiable, Sendable {
    public var id: String { record.id }
    public let record: SearchRecord
    public let literal: Bool
    public let related: Bool
}

public struct SearchReport: Sendable {
    public let hits: [SearchHit]
    public let model: String?
    public let indexed: Int
}

public actor LocalSearch {
    private struct Entry {
        let input: String
        let vector: [Double]
    }

    private var cache: [String: Entry] = [:]
    private var model: NLEmbedding?
    private var language: NLLanguage?
    private var expiry: Task<Void, Never>?
    private var generation: UInt64 = 0
    private let idle: Duration

    public init(idle: Duration = .seconds(300)) { self.idle = idle }

    public func unload() {
        expiry?.cancel()
        expiry = nil
        generation &+= 1
        cache.removeAll()
        model = nil
        language = nil
    }

    private func scheduleRelease() {
        expiry?.cancel()
        generation &+= 1
        expiry = Task { [weak self, idle, generation] in
            do { try await Task.sleep(for: idle) } catch { return }
            await self?.releaseIfCurrent(generation)
        }
    }

    private func releaseIfCurrent(_ token: UInt64) {
        if token == generation { unload() }
    }

    public var isLoaded: Bool { model != nil }

    private static func languageOf(_ text: String) -> NLLanguage? {
        if text.unicodeScalars.contains(where: { $0.properties.isIdeographic }) {
            return .simplifiedChinese
        }
        return text.contains(where: { $0.isASCII && $0.isLetter }) ? .english : nil
    }

    private static func vector(_ text: String, using model: NLEmbedding) -> [Double]? {
        guard let v = model.vector(for: text) else { return nil }
        let length = sqrt(v.reduce(0) { $0 + $1 * $1 })
        guard length > 0, length.isFinite else { return nil }
        return v.map { $0 / length }
    }

    public func search(_ raw: String, in records: [SearchRecord], semantic: Bool) throws -> SearchReport {
        try Task.checkCancellation()
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let literal = records.filter {
            query.isEmpty || [$0.title, $0.text, $0.source].contains { $0.localizedCaseInsensitiveContains(query) }
        }
        let fallback = SearchReport(hits: literal.map {
            SearchHit(record: $0, literal: !query.isEmpty, related: false)
        }, model: nil, indexed: 0)
        guard semantic, let lang = Self.languageOf(query), !records.isEmpty else {
            unload()
            return fallback
        }
        if lang != language {
            unload()
            model = NLEmbedding.sentenceEmbedding(for: lang)
            language = model == nil ? nil : lang
        }
        guard let model, let q = Self.vector(query, using: model) else {
            unload()
            return fallback
        }
        defer { scheduleRelease() }
        var next: [String: Entry] = [:]
        var scores: [(String, Double)] = []
        for record in records {
            try Task.checkCancellation()
            // A localized type label must not force English prose into the Chinese model.
            guard Self.languageOf(record.text) == lang else { continue }
            let input = Self.languageOf(record.title) == lang ? record.title + " " + record.text : record.text
            let entry: Entry
            if let previous = cache[record.id], previous.input == input {
                entry = previous
            } else if let vector = Self.vector(input, using: model) {
                entry = Entry(input: input, vector: vector)
            } else { continue }
            next[record.id] = entry
            let similarity = zip(q, entry.vector).reduce(0.0) { $0 + $1.0 * $1.1 }
            // Prototype cutoffs. Scores from the two monolingual models are not comparable.
            if similarity >= (lang == .english ? 0.55 : 0.915) {
                scores.append((record.id, similarity))
            }
        }
        cache = next
        scores.sort { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }
        let best = scores.first?.1 ?? 0
        let related = scores.prefix(10).filter { best - $0.1 <= (lang == .english ? 0.1 : 0.015) }
        let hits = Self.fuse(records, literal: literal.map(\.id), semantic: related.map(\.0))
        let name = lang == .english ? "英语" : "简体中文"
        return SearchReport(hits: hits, model: "\(name) · \(model.dimension) 维", indexed: next.count)
    }

    static func fuse(_ records: [SearchRecord], literal: [String], semantic: [String]) -> [SearchHit] {
        let exact = Set(literal), related = Set(semantic)
        var score: [String: Double] = [:]
        for list in [literal, semantic] {
            for (i, id) in list.enumerated() { score[id, default: 0] += 1 / Double(61 + i) }
        }
        return records.filter { score[$0.id] != nil }.sorted {
            if exact.contains($0.id) != exact.contains($1.id) { return exact.contains($0.id) }
            return score[$0.id, default: 0] > score[$1.id, default: 0]
        }.map { SearchHit(record: $0, literal: exact.contains($0.id), related: related.contains($0.id)) }
    }
}
