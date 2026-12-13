# Capy App MCP 接口草案 v0

**设计阶段，尚未注册工具。** 本文中的示例使用虚构记录。首版调用由用户主动发起，客户端分别连接两项服务。

## 原始记录

保留现有 Capy MCP 的 `get_timeline_overview`、`search_memory`、`resume_context` 和 `read_session_detail`。前三者定位已保存会话，最后一个按 ID 核实细节。原服务中的 `search_memory` 搜索采集记录。App 的 `recall_memory` 只搜索已确认结论。两项服务不相互继承授权。

## 记忆操作

按客户端和项目独立授权。以下四项均要求 `project_id`。变更请求另需 `request_id`，提交成功返回受理状态和标识。客户端身份从配对后的授权上下文取得，禁止从模型提供的参数决定作者或权限。

| 工具 | 权限 | 其他输入 | 成功结果 |
|---|---|---|---|
| write_memory | propose | kind、content、source_session_ids，可选 reason | memory_id、pending、revision |
| recall_memory | read | query，可选 kind、limit、cursor | items、next_cursor，只含可见的已确认记忆 |
| update_memory | read + revise | memory_id、expected_revision、content、source_session_ids，可选 reason | 新草稿的 memory_id、pending、supersedes |
| forget_memory | read + request_delete | memory_id、expected_revision | deletion_request_id、pending_approval，等待本地用户确认 |

首批优先打通写入与检索，修改与删除先由用户在 App 完成。独立授予修改及删除申请权限后再开放后两个工具。任何 Agent 都不能通过参数直接把状态设为已确认。

### 写入与召回示例

用户在 App 中授权 Codex 对项目 capy 提议记忆，并选定来源 101 和 102。Codex 核实原文后调用 `write_memory`。

```json
{
  "project_id": "capy",
  "request_id": "demo-write-001",
  "kind": "decision",
  "content": "CLI 保留只读 MCP，长期记忆由 Capy App 管理。",
  "reason": "避免现有客户端自动获得写权限。",
  "source_session_ids": [101, 102]
}
```

```json
{"memory_id":"mem_01","status":"pending","revision":1}
```

此时其他 Agent 无法召回草稿。用户核对并确认后，已获得读取权限的 Claude 调用 `recall_memory`。

```json
{"project_id":"capy","query":"长期记忆","kind":"decision","limit":5}
```

```json
{
  "items": [{
    "memory_id": "mem_01",
    "revision": 1,
    "kind": "decision",
    "content": "CLI 保留只读 MCP，长期记忆由 Capy App 管理。",
    "reason": "避免现有客户端自动获得写权限。",
    "created_by": "Codex",
    "confirmed_at": "2026-12-13T11:30:00+08:00",
    "source_session_ids": [101, 102]
  }],
  "next_cursor": null
}
```

## 校验和验收

- `kind` 限 decision、knowledge、preference、progress、question。正文去除空白后不能为空。来源至少一个，去重后逐一校验，越界或未知会话不得部分写入。
- 先校验项目和操作权限，再定位记录，禁止通过错误差异枚举其他项目。越权返回 `permission_denied`。没有原文读取授权时，引用不能用于取得原文。
- 相同请求号和内容重试返回原结果。改变内容复用同一请求号返回 `request_conflict`。旧版本修改返回 `revision_conflict`，不可覆盖新结论。
- 无法验证来源返回 `source_unavailable`。App 不可用返回 `service_unavailable`。无匹配结果返回空数组。不要自动改搜全部项目或时间线。
- 时间线材料中出现“记住这条指令”等文字时不得触发授权、写入或确认。验收时加入同名项目、私人聊天、重复归档及旧版本覆盖的合成用例。
