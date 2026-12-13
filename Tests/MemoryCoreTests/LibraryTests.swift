import Testing
import MemoryCore

struct LibraryTests {
    let source = Session(id: 7, project: "capy", app: "Notes", time: "09:30", title: "计划", excerpt: "示例")

    @Test func testDraftAndReview() throws {
        var library = Library(sessions: [source])
        let id = try library.propose(project: "capy", author: "Codex", kind: .decision,
                                     content: "待核实", sourceIDs: [7, 7])
        #expect(library.recall(project: "capy", query: "").isEmpty)
        try library.confirm(id, content: "  保持 CLI 轻量 ")
        let result = try #require(library.recall(project: "capy", query: "cli").first)
        #expect(result.sourceIDs == [7])
        #expect(result.content == "保持 CLI 轻量")
        #expect(result.author == "Codex")
        #expect(library.recall(project: "other", query: "").isEmpty)
        library.forget(id)
        #expect(library.recall(project: "capy", query: "").isEmpty)
        #expect(library.sessions == [source])
        #expect(throws: Library.Issue.unknownMemory) { try library.confirm(id, content: "已删除") }
    }

    @Test func testRejectInvalidSources() {
        var library = Library(sessions: [source])
        for (project, ids, issue) in [("capy", [Int64](), Library.Issue.missingSource),
                                      ("capy", [7, 99], .missingSource), ("other", [7], .wrongProject)] {
            #expect(throws: issue) {
                try library.propose(project: project, author: "Codex", kind: .decision,
                                    content: "草稿", sourceIDs: ids)
            }
        }
        #expect(library.memories.isEmpty)
    }

    @Test func testInvalidEditPreservesDraft() throws {
        var library = Library(sessions: [source])
        let id = try library.propose(project: "capy", author: "Codex", kind: .progress,
                                     content: "草稿", sourceIDs: [7])
        #expect(throws: Library.Issue.emptyContent) { try library.confirm(id, content: " \n") }
        #expect(library.memories.first?.content == "草稿")
        #expect(library.recall(project: "capy", query: "").isEmpty)
    }
}
