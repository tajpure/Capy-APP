import Testing
import NaturalLanguage
@testable import MemoryCore

struct LocalSearchTests {
    private func sample() throws -> Library {
        var library = Library(sessions: [
            Session(id: 1, project: "A", app: "Notes", time: "09:00", title: "缓存", excerpt: "内存占用不断增长"),
            Session(id: 2, project: "B", app: "Notes", time: "09:30", title: "私人", excerpt: "内存占用不断增长")
        ])
        for (project, source) in [("A", Int64(1)), ("B", Int64(2))] {
            let id = try library.propose(project: project, author: "Codex", kind: .decision,
                                         content: "Keep CLI small", sourceIDs: [source])
            try library.confirm(id, content: "Keep CLI small")
        }
        try library.propose(project: "A", author: "Codex", kind: .decision, content: "Draft CLI", sourceIDs: [1])
        return library
    }

    @Test func testScopeAndForget() async throws {
        var library = try sample()
        let engine = LocalSearch()
        let rows = SearchRecord.records(in: library, project: "A", timeline: false)
        #expect(rows.map(\.references) == [[1]])
        let timeline = SearchRecord.records(in: library, project: "A", timeline: true)
        #expect(timeline.map(\.id) == ["s:1"])
        let exact = try await engine.search("cli", in: rows, semantic: false)
        #expect(exact.hits.map(\.record.text) == ["Keep CLI small"])
        #expect(exact.model == nil)
        let hybrid = try await engine.search("cli", in: rows, semantic: true)
        #expect(hybrid.hits.map(\.record.text) == ["Keep CLI small"])
        library.forget(try #require(library.recall(project: "A", query: "").first).id)
        let result = try await engine.search("cli", in: SearchRecord.records(in: library, project: "A", timeline: false), semantic: true)
        #expect(result.hits.isEmpty)
        #expect(result.indexed == 0)
    }

    @Test func testLiteralWinsAndNoDuplicates() throws {
        let rows = SearchRecord.records(in: try sample(), project: "A", timeline: true)
            + SearchRecord.records(in: try sample(), project: "B", timeline: true)
        let fused = LocalSearch.fuse(rows, literal: ["s:1"], semantic: ["s:2", "s:1"])
        #expect(fused.map(\.id) == ["s:1", "s:2"])
        #expect(fused[0].literal && fused[0].related)
        #expect(!fused[1].literal)
    }

    @Test func testNativeModelAndExpiry() async throws {
        let engine = LocalSearch(idle: .milliseconds(80))
        let rows = SearchRecord.records(in: try sample(), project: "A", timeline: true)
        let result = try await engine.search("内存占用不断增长", in: rows, semantic: true)
        #expect(result.hits.map(\.id) == ["s:1"])
        if NLEmbedding.sentenceEmbedding(for: .simplifiedChinese) != nil {
            #expect(result.indexed == 1)
            #expect(result.model != nil)
            #expect(result.hits[0].related)
        }
        try await Task.sleep(for: .milliseconds(240))
        let loaded = await engine.isLoaded
        #expect(!loaded)
    }

    @Test func testNoModelForNumericQueryAndEmptySearch() async throws {
        let rows = SearchRecord.records(in: try sample(), project: "A", timeline: true)
        let engine = LocalSearch()
        let all = try await engine.search(" ", in: rows, semantic: true)
        #expect(all.hits.map(\.id) == ["s:1"])
        let none = try await engine.search("404", in: rows, semantic: true)
        #expect(none.model == nil)
        #expect(none.hits.isEmpty)
    }

    @Test func testShortQueryDoesNotReturnTheEntireTimeline() async throws {
        let library = Library(sessions: [
            Session(id: 1, project: "A", app: "Claude", time: "09:15", title: "CLI 的边界",
                    excerpt: "CLI 保留采集和历史检索，现有 MCP 继续只读。避免让 CLI 额外常驻一个模型。"),
            Session(id: 2, project: "A", app: "终端", time: "11:20", title: "接续评测",
                    excerpt: "20 个合成任务，14 个完整通过。仍需检查同一浏览器不同标签页的证据遗漏。")
        ])
        let rows = SearchRecord.records(in: library, project: "A", timeline: true)
        let engine = LocalSearch()
        let match = try await engine.search("模型", in: rows, semantic: true)
        #expect(match.hits.map(\.id) == ["s:1"])
        let missing = try await engine.search("退款", in: rows, semantic: true)
        #expect(missing.hits.isEmpty)
        await engine.unload()
        let loaded = await engine.isLoaded
        #expect(!loaded)
    }
}
