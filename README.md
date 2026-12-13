# Capy App

**跨 AI 的本地项目记忆。** 用户可以换一个 Agent 继续工作，仍能查到之前做过的决定、背后的原因和原始记录。

Capy CLI 继续独立采集和检索 Timeline。Capy App 让用户核对 Agent 提炼的草稿，决定哪些信息可以被下一个 Agent 复用。

## 当前进度

这是独立的 macOS SwiftUI 项目。可运行原型使用模拟时间线和内存中的记忆库，支持核对、编辑、确认、查找、删除和回看来源。退出后示例记录重置。无需安装 Capy CLI，也不会读取真实屏幕历史。

**尚未接入**真实 Timeline、加密持久化、客户端授权、记忆 MCP 服务和付费系统。下列设计描述了接入目标。

| 文档 | 主要内容 |
|---|---|
| [产品设计](docs/product.md) | CLI 与 App 的边界、核心场景、界面、版本计划和验证指标 |
| [数据与权限设计](docs/architecture.md) | 两个独立数据库、来源校验、权限、冲突与删除规则 |
| [MCP 接口草案](docs/mcp.md) | 四个记忆工具的输入、返回值和验收条件 |
| [本地搜索](docs/local-search.md) | 关键词、可选的本机语义搜索与资源释放 |

## 体验原型

macOS 14 或更高版本，使用 Swift 6 工具链。没有第三方 Swift 包依赖。在项目根目录执行以下命令。

```sh
./scripts/build-app.sh
open dist/Capy.app
```

1. 在「待核对」中对照两条原始记录，编辑项目决策并确认。
2. 在「记忆库」搜索 CLI，查看已确认内容。按 ⌘K 也可以分别搜索记忆和时间线。
3. 在「时间线」选择一条来源，查看关联记忆。删除记忆后，原始会话依然保留。

## 开发

```sh
swift run CapyApp
swift test --disable-xctest
```

[MemoryCore](Sources/MemoryCore) 管理草稿、确认、来源和检索。[CapyApp](Sources/CapyApp) 提供 SwiftUI 界面与示例数据。[测试](Tests/MemoryCoreTests) 使用 Swift Testing。构建脚本输出本机临时签名的应用包，供开发验证。

下一步优先验证端到端接续。让一个真实 Agent 基于用户选择的两条来源提交草稿，用户确认后，另一个获权 Agent 能查到决定和引用。未确认、未授权或已删除的内容都应不可见。
