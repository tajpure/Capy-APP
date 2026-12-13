import Foundation

public struct Session: Identifiable, Equatable {
    public let id: Int64
    public let project: String
    public let app: String
    public let time: String
    public let title: String
    public let excerpt: String

    public init(id: Int64, project: String, app: String, time: String, title: String, excerpt: String) {
        self.id = id
        self.project = project
        self.app = app
        self.time = time
        self.title = title
        self.excerpt = excerpt
    }
}

public enum Kind: String, CaseIterable {
    case decision = "项目决策"
    case progress = "工作进度"
    case preference = "偏好"
    case question = "待解决问题"
    case knowledge = "知识"
}

public struct Memory: Identifiable, Equatable {
    public let id: UUID
    public let project: String
    public let author: String
    public let kind: Kind
    public let content: String
    public let sourceIDs: [Int64]
    public let confirmed: Bool
}

/// In-memory model for the interactive prototype. No storage or agent transport.
public struct Library {
    public enum Issue: Error, Equatable {
        case missingSource, wrongProject, emptyContent, unknownMemory
    }

    public let sessions: [Session]
    public private(set) var memories: [Memory] = []

    public init(sessions: [Session]) {
        self.sessions = sessions
    }

    @discardableResult
    public mutating func propose(project: String, author: String, kind: Kind, content: String,
                                 sourceIDs: [Int64]) throws -> UUID {
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw Issue.emptyContent }
        guard !sourceIDs.isEmpty else { throw Issue.missingSource }
        var unique: [Int64] = []
        for id in sourceIDs {
            guard let session = sessions.first(where: { $0.id == id }) else { throw Issue.missingSource }
            guard session.project == project else { throw Issue.wrongProject }
            if !unique.contains(id) { unique.append(id) }
        }
        let id = UUID()
        memories.insert(Memory(id: id, project: project, author: author, kind: kind,
                               content: text, sourceIDs: unique, confirmed: false), at: 0)
        return id
    }

    public mutating func confirm(_ id: UUID, content: String) throws {
        guard let index = memories.firstIndex(where: { $0.id == id }) else { throw Issue.unknownMemory }
        let text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw Issue.emptyContent }
        let prior = memories[index]
        memories[index] = Memory(id: id, project: prior.project, author: prior.author, kind: prior.kind,
                                 content: text, sourceIDs: prior.sourceIDs, confirmed: true)
    }

    public mutating func forget(_ id: UUID) {
        memories.removeAll { $0.id == id }
    }

    public func recall(project: String, query: String) -> [Memory] {
        memories.filter {
            $0.confirmed && $0.project == project &&
            (query.isEmpty || $0.content.localizedCaseInsensitiveContains(query))
        }
    }
}
