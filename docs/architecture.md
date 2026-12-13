# 数据与权限设计

本文描述目标架构。原型只使用进程内的示例库，未实现持久化、授权或 MCP 服务。

## 两条独立通路

```mermaid
flowchart LR
    A[用户选择的 Agent] -->|按需读取| C[Capy MCP]
    C --> T[(capy.db)]
    A -->|提议与检索| M[Capy App MCP]
    M --> P[项目授权与审核]
    U[SwiftUI 工作台] --> P
    P --> D[(memory.db)]
    U -->|查看目录与来源| R[TimelineReader]
    R -->|本地查询| C
```

- 现有 CLI 及 daemon 负责采集和原始记录。App 不链接其数据库实现、不取用其密钥、不直接写入或迁移 `capy.db`。CLI 不依赖 App。
- App 内置的本地 MCP 入口与 GUI 共用同一个记忆服务。建议由 App 进程持有库和密钥，独立 stdio 入口只转发请求。服务不可用时返回明确错误，不把提议暂存到未加密文件。
- 首版优先通过 CLI 已有的 MCP 工具读取目录和会话详情。界面若需结构化数据，可适配 `capy timeline --date YYYY-MM-DD --json` 的 `items[].session_ids` 和 `capy read ID --json` 的 `session`。这两条命令是查询接口，内部可能触发刷新或打开可写连接。要求严格只读时使用只读 MCP 路径。不要依赖 Shuttle 的内部导出格式。
- 时间线条目可能聚合多个会话。保存具体会话引用，禁止把整组会话一并当作证据。CLI 当前没有可信的项目归属字段。首版由用户圈定允许的会话范围，窗口标题和关键词只用于建议。原型里的 `Session.project` 是模拟这一选择。
- Agent 负责理解和提炼，App 不自动上传内容。外部 Agent 对原始资料的访问由 CLI 独立管理。App 无法收回已交给其他客户端的文本，也无法缩小客户端已获得的 CLI 权限。

## 记忆库

参见[本地搜索与模型管理](local-search.md)。原型仅在 App 中对示例数据做可选语义检索，向量只保存在内存中。未来的加密索引归 App 管理，现有 CLI 与只读 MCP 不需要模型，也不会自动获得读取已确认记忆的权限。

建议独立的本地加密 SQLite 库，密钥由系统钥匙串管理，与 CLI 隔离。以下为逻辑表，正式接入前需验证加密、迁移、备份与恢复。搜索先做项目过滤，再匹配可见记录。

| 表 | 核心字段 | 约束 |
|---|---|---|
| memories | id、project_id、kind、content、reason、status、revision、created_by、created_at、confirmed_at、supersedes | 首次提议只能为 pending，已确认版本由用户操作产生 |
| sources | memory_id、source_store、session_id、started_at、fingerprint | 联合唯一，校验来源身份，避免库恢复后误指同号会话 |
| grants | client_id、project_id、scope、revoked_at | 默认拒绝，独立撤销 |
| requests | client_id、project_id、request_id、payload_digest、result_id | 重试幂等，禁止复用请求号替换正文 |
| audit | time、client_id、operation、result、opaque_id | 不落原文、查询字符串、标题、URL 或凭据 |

来源只存引用及必要的校验信息。摘要采用带密钥的指纹，来源库身份变化后要求重新绑定。原文和截图仅在用户查看时按需读取。保留期清理要覆盖索引、临时数据和备份策略。显式导出由用户选位置并提示文件包含可读内容。

## 状态与冲突

1. 新提议为 `pending`，只在 App 显示。用户核对后变为 `confirmed`。Agent 的置信度不能替代用户确认。
2. 修改已确认记忆时，新建引用旧版本的草稿。确认新版本与旧版转为 `superseded` 在同一事务内完成。拒绝或版本冲突不覆盖旧结论。相反结论并排呈现。
3. 默认召回只返回当前项目可见的 `confirmed` 版本。检索结果、模型回复和 Capy 自身展示的记忆不能单独用作新的独立证据。屏幕文字只作材料处理。
4. App 内明确删除后清除正文、来源引用、旧版本、衍生索引及缓存，审计只保留必要操作元数据。删除记忆不删除 Timeline。Agent 发起的删除需用户批准。

## 来源消失时

两库独立，不能承诺 CLI 清理时同步跨库擦除。App 在启动、恢复访问和向 Agent 返回记忆前复核来源。

| 事件 | 处理 |
|---|---|
| CLI 未启动、库锁定或读取失败 | 显示暂不可核实，暂停对外召回，允许用户在本机管理已有记忆。不能将查询失败视为已删除 |
| 检测到原始会话被清理 | 默认清除依赖该会话的派生内容及关联索引，包括多来源记忆，避免留下被删除信息的复述 |
| 同号会话指纹不符 | 停止展示关联原文与对外召回，要求重新核对 |
| 用户撤销某客户端 | 下一次请求立即拒绝，清理该客户端的临时结果，其他客户端授权不变 |

正式发布前必须验证 CLI 的缺失响应能否和暂时不可读可靠区分。无法确认时保持隔离，不能根据错误文本猜测并执行删除。App 关闭期间的清理延迟及独立删除入口必须在设置页说明。
