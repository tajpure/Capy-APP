import SwiftUI
import MemoryCore

struct LocalSearchView: View {
    let library: Library
    let project: String

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Bool
    @AppStorage("localSearch.semantic.enabled") private var enabled = false
    @State private var timeline = false
    @State private var query = ""
    @State private var engine = LocalSearch()
    @State private var report: SearchReport?
    @State private var busy = false
    @State private var loaded = false
    @State private var expanded: String?

    private struct Request: Equatable {
        let query: String
        let semantic: Bool
        let timeline: Bool
        let records: [SearchRecord]
    }

    private var status: String {
        if !enabled { return "仅关键词匹配" }
        if busy { return "正在本机检索…" }
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "输入后按需加载系统模型" }
        if let report, let model = report.model {
            return loaded ? "\(model) · 已索引 \(report.indexed) 条" : "模型已释放 · 保留本次结果"
        }
        return "无可用向量，已回退到关键词"
    }

    var body: some View {
        let request = Request(query: query, semantic: enabled, timeline: timeline,
                              records: SearchRecord.records(in: library, project: project, timeline: timeline))
        VStack(spacing: 0) {
            HStack {
                Label("本地搜索", systemImage: "magnifyingglass").font(.title2.bold())
                Text(project).foregroundStyle(.secondary)
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 22).padding(.top, 20)
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索内容、标题或来源", text: $query)
                    .textFieldStyle(.plain).font(.title3).focused($focus)
                if busy { ProgressView().controlSize(.small) }
                if !query.isEmpty {
                    Button { query = ""; focus = true } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).help("清空搜索")
                }
            }
            .padding(12).background(.background, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(.quaternary))
            .padding(.horizontal, 22).padding(.vertical, 16)
            HStack {
                Picker("范围", selection: $timeline) {
                    Text("已确认记忆").tag(false)
                    Text("项目时间线").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 230)
                Spacer()
                Toggle("语义增强", isOn: $enabled).toggleStyle(.switch).controlSize(.small)
                Button { settings.toggle() } label: {
                    Image(systemName: "slider.horizontal.3")
                }.help("模型与缓存").popover(isPresented: $settings) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Apple Natural Language", systemImage: "cpu").font(.headline)
                        Text("按查询语言选用本机的简体中文或英语句向量。两种语言分别检索，模型不可用时保留关键词结果。")
                        Text("向量只保留在内存中。闲置 5 分钟或关闭搜索窗口后，App 会释放模型引用并清空向量。")
                        Button("释放模型并关闭语义增强") {
                            enabled = false
                            settings = false
                        }.disabled(!enabled)
                    }.fixedSize(horizontal: false, vertical: true).frame(width: 280).padding(18)
                }
            }.padding(.horizontal, 22).padding(.bottom, 14)
            Divider()
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(report?.hits ?? []) { hit in
                        result(hit)
                        Divider()
                    }
                }.padding(.horizontal, 22)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor))
            .overlay {
                if report?.hits.isEmpty == true && !busy {
                    ContentUnavailableView("没有匹配记录", systemImage: "magnifyingglass",
                        description: Text("试试更短的关键词，或切换搜索范围。"))
                }
            }
            Divider()
            HStack {
                Label(status, systemImage: "desktopcomputer")
                Spacer()
                Text("\(report?.hits.count ?? 0) 条结果").monospacedDigit()
            }.font(.callout).foregroundStyle(.secondary).padding(.horizontal, 22).padding(.vertical, 12)
        }
        .frame(width: 690, height: 526)
        .onAppear { focus = true }
        .task(id: request) {
            report = nil
            busy = true
            expanded = nil
            do {
                if !request.query.isEmpty && request.semantic { try await Task.sleep(for: .milliseconds(180)) }
                let response = try await engine.search(request.query, in: request.records, semantic: request.semantic)
                try Task.checkCancellation()
                report = response
                loaded = response.model != nil
                busy = false
                if loaded {
                    try await Task.sleep(for: .seconds(301))
                    loaded = await engine.isLoaded
                }
            } catch { /* The next request owns the view state. */ }
        }
        .onDisappear { Task { await engine.unload() } }
    }

    @State private var settings = false

    private func result(_ hit: SearchHit) -> some View {
        let item = hit.record
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(item.title).fontWeight(.semibold)
                Text(item.source).foregroundStyle(.secondary)
                Text(item.time).monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                if hit.related || hit.literal {
                    Text(hit.literal ? (hit.related ? "关键词 + 语义" : "关键词") : "语义相关")
                        .font(.caption.weight(.medium)).foregroundStyle(.teal)
                }
            }
            Text(item.text).lineSpacing(4).textSelection(.enabled)
            if !timeline {
                DisclosureGroup("原始记录 · \(item.references.count)", isExpanded: Binding(
                    get: { expanded == item.id }, set: { expanded = $0 ? item.id : nil }
                )) {
                    ForEach(library.sessions.filter { $0.project == project && item.references.contains($0.id) }) {
                        Text("\($0.time)  \($0.app)  ·  \($0.excerpt)")
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
                    }
                }.font(.callout).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 16)
    }
}
