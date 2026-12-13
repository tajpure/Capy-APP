import AppKit
import SwiftUI
import MemoryCore

@main
struct CapyApp: App {
    var body: some Scene {
        Window("Capy · 记忆工作台", id: "library") {
            Workspace()
                .frame(minWidth: 860, minHeight: 540)
                .tint(.teal)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        .defaultSize(width: 1050, height: 680)
    }
}

private enum Page: String, CaseIterable {
    case inbox = "待核对", library = "记忆库", timeline = "时间线"
    var icon: String {
        switch self {
        case .inbox: "tray"
        case .library: "books.vertical"
        case .timeline: "clock"
        }
    }
}

private struct Workspace: View {
    @State private var store = try! Library.demo()
    @State private var page: Page? = .inbox
    @State private var sessionID: Int64?
    @State private var selection: UUID?
    @State private var query = ""
    @State private var showLocalSearch = false

    private var items: [Memory] {
        if page == .library { return store.recall(project: "Capy", query: query) }
        return store.memories.filter { !$0.confirmed && (query.isEmpty || $0.content.localizedCaseInsensitiveContains(query)) }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                Section("Capy 项目") {
                    ForEach(Page.allCases, id: \.self) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.icon).frame(width: 18)
                            Text(item.rawValue).fixedSize()
                            Spacer()
                            Text(String(count(item))).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 3)
                        .tag(item)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        showLocalSearch = true
                    } label: {
                        HStack {
                            Label("本地搜索", systemImage: "magnifyingglass")
                            Spacer()
                            Text("⌘K").foregroundStyle(.secondary)
                        }
                    }
                    .controlSize(.large)
                    .keyboardShortcut("k", modifiers: .command)
                    .help("搜索已确认记忆和时间线，支持本机语义增强")
                    Divider().padding(.vertical, 6)
                    Label("示例模式", systemImage: "flask").fontWeight(.medium)
                    Text("仅使用模拟记录。退出后恢复初始内容。")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180)
        } content: {
            Group {
                if page == .timeline {
                    List(store.sessions, selection: $sessionID) { session in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text(session.app).fontWeight(.semibold)
                                Spacer()
                                Text(session.time).monospacedDigit().foregroundStyle(.secondary)
                            }
                            Text(session.title)
                        }.padding(.vertical, 7)
                    }
                } else {
                    List(selection: $selection) {
                        ForEach(items) { item in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack {
                                    Text(item.kind.rawValue).fontWeight(.semibold)
                                    Spacer()
                                    Text(item.author).foregroundStyle(.secondary)
                                }.font(.callout)
                                Text(item.content).lineLimit(3)
                                Label("\(item.sourceIDs.count) 条来源", systemImage: "link")
                                    .font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical, 8).tag(item.id)
                        }
                    }
                    .overlay {
                        if items.isEmpty {
                            ContentUnavailableView(query.isEmpty ? "暂无记忆" : "没有匹配结果", systemImage: "tray")
                        }
                    }
                    .searchable(text: $query, prompt: "搜索记忆")
                }
            }
            .navigationTitle(page?.rawValue ?? "Capy")
            .navigationSplitViewColumnWidth(min: 230, ideal: 285)
        } detail: {
            if page == .timeline {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("项目时间线").font(.title.bold())
                        Text("12 月 13 日 · 示例记录").foregroundStyle(.secondary)
                        if let session = store.sessions.first(where: { $0.id == sessionID }) ?? store.sessions.first {
                            SourceView(session: session)
                            Text("关联记忆").font(.headline)
                            let linked = store.memories.filter { $0.sourceIDs.contains(session.id) }
                            if linked.isEmpty { Text("尚未关联记忆").foregroundStyle(.secondary) }
                            ForEach(linked) { memory in
                                Button {
                                    page = memory.confirmed ? .library : .inbox
                                    selection = memory.id
                                } label: {
                                    Label(memory.content, systemImage: "arrow.up.forward.square")
                                        .multilineTextAlignment(.leading)
                                }.buttonStyle(.link)
                            }
                        }
                    }.padding(28)
                }
                .navigationTitle("时间线")
            } else if let item = items.first(where: { $0.id == selection }) ?? items.first {
                ReviewView(memory: item, store: $store) { saved in
                    if saved {
                        page = .library
                        query = ""
                        selection = item.id
                    } else {
                        selection = nil
                    }
                }.id(item.id)
            } else {
                ContentUnavailableView("没有选中的记忆", systemImage: "doc.text")
            }
        }
        .navigationSplitViewStyle(.balanced)
        .sheet(isPresented: $showLocalSearch) {
            LocalSearchView(library: store, project: "Capy")
        }
        .onChange(of: page) { _, newPage in
            query = ""
            if newPage == .timeline { selection = nil }
        }
    }

    private func count(_ page: Page) -> Int {
        switch page {
        case .inbox: store.memories.filter { !$0.confirmed }.count
        case .library: store.memories.filter(\.confirmed).count
        case .timeline: store.sessions.count
        }
    }
}

private struct SourceView: View {
    let session: Session
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(session.app).fontWeight(.semibold)
                Text(session.time).monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Text("#\(session.id)").font(.caption.monospaced()).foregroundStyle(.secondary)
            }
            Text(session.title).font(.headline)
            Text(session.excerpt).lineSpacing(4).textSelection(.enabled)
        }
        .padding(16)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ReviewView: View {
    let memory: Memory
    @Binding var store: Library
    let finish: (Bool) -> Void
    @State private var text: String
    @State private var deleting = false
    @State private var failed = false

    init(memory: Memory, store: Binding<Library>, finish: @escaping (Bool) -> Void) {
        self.memory = memory
        self._store = store
        self.finish = finish
        self._text = State(initialValue: memory.content)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label(memory.confirmed ? "已确认" : "待核对", systemImage: memory.confirmed ? "checkmark.circle.fill" : "tray.fill")
                    .foregroundStyle(memory.confirmed ? Color.teal : Color.orange)
                Text(memory.kind.rawValue).font(.title.bold())
                Text("\(memory.project)  /  \(memory.author) 提议").foregroundStyle(.secondary)
                TextField("记忆内容", text: $text, axis: .vertical)
                    .lineLimit(3...12).textFieldStyle(.plain).font(.body).lineSpacing(5)
                    .padding(12).background(.background, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary))
                Text(memory.confirmed ? "这条记忆已加入项目记忆库。" : "请对照下方记录修改草稿。确认后才会出现在记忆库。")
                    .font(.callout).foregroundStyle(.secondary)
                Divider()
                Text("原始记录").font(.headline)
                ForEach(store.sessions.filter { memory.sourceIDs.contains($0.id) }) { SourceView(session: $0) }
            }.padding(26)
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button("删除", role: .destructive) { deleting = true }
                Spacer()
                if text != memory.content { Button("还原") { text = memory.content } }
                Button(memory.confirmed ? "保存修改" : "确认并加入记忆库") {
                    do {
                        try store.confirm(memory.id, content: text)
                        finish(true)
                    } catch { failed = true }
                }.buttonStyle(.borderedProminent)
                 .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                           (memory.confirmed && text == memory.content))
            }.padding(18).background(.bar)
        }
        .alert("删除这条记忆？", isPresented: $deleting) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                store.forget(memory.id)
                finish(false)
            }
        } message: { Text("原始时间线记录将保留。") }
        .alert("保存失败，请重新选择记忆。", isPresented: $failed) { Button("好") {} }
    }
}
