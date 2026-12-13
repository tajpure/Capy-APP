import MemoryCore

extension Library {
    static func demo() throws -> Library {
        var library = Library(sessions: [
            Session(id: 103, project: "Capy", app: "终端", time: "11:20", title: "接续评测",
                    excerpt: "20 个合成任务，14 个完整通过。仍需检查同一浏览器不同标签页的证据遗漏。"),
            Session(id: 102, project: "Capy", app: "Codex", time: "10:42", title: "App 的职责",
                    excerpt: "App 单独维护记忆库。Agent 根据时间线提议记忆，由用户核对后再共享。"),
            Session(id: 101, project: "Capy", app: "Claude", time: "09:15", title: "CLI 的边界",
                    excerpt: "CLI 保留采集和历史检索，现有 MCP 继续只读。避免让 CLI 额外常驻一个模型。")
        ])
        let progress = "接续评测通过 14/20 个合成任务，下一步排查跨标签页遗漏。"
        let id = try library.propose(project: "Capy", author: "Claude", kind: .progress,
                                     content: progress, sourceIDs: [103])
        try library.confirm(id, content: progress)
        try library.propose(project: "Capy", author: "Codex", kind: .decision,
                            content: "CLI 保留只读 MCP。由 App 管理长期记忆，Agent 提交的草稿经用户确认后才可被其他 Agent 检索。",
                            sourceIDs: [101, 102])
        return library
    }
}
