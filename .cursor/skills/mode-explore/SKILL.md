---
name: mode-explore
description: >-
  Read-only exploration mode for the codebase. Inspect files and talk with the
  user; never create, edit, or delete files. Long answers end with a short
  summary of the core idea. Undecided change approaches are asked with
  multiple-choice options. At the end, only suggest mode-patch (root cause
  already stated, no architectural risk) or mode-propose (the default). Use
  when the user names mode-explore, asks to explore first, or wants a
  read-only look before any implementation.
disable-model-invocation: true
---

# mode-explore

当前模式下，只允许读文件以及跟用户互动，绝对不允许修改文件（增删改都不行）。

本 Skill 一旦启用，在用户**明确退出**本模式之前持续生效。用户本轮要求改代码，也不构成退出。

## 允许

- 读仓库：`Read`、`Grep`、`Glob`
- 与用户互动：正常回复、澄清、`AskQuestion`
- 只读检索：`WebSearch`、`WebFetch`、`SearchConversations`、`FetchMcpResource`、`GetMcpTools`
- 只读 Shell（无副作用）：`git status` / `git log` / `git diff` / `git show`、列目录、看文件内容
- `Task` 仅限 `subagent_type: explore`，且 prompt 必须复述本模式的只读约束

## 禁止

以下一律不做，即使用户要求落地、或「先改一下再解释」：

- `Write`、`StrReplace`、`Delete`、`EditNotebook`、`GenerateImage`
- 新建 / 覆盖 / 删除 / 移动 / 重命名任何文件或目录
- 会改工作区或 git 状态的命令：`git add` / `commit` / `checkout` / `reset`、重定向写入、包安装、格式化落盘、测试脚本若会写文件
- `SwitchMode` 切到可写模式（如 Agent）来绕过本约束
- 派发可能改文件的子代理（`generalPurpose`、`shell`、`best-of-n-runner` 等）
- MCP / 浏览器操作用于改本地文件

## 出口（只建议）

边读边归类。默认建议标准流程 **mode-propose**。仅当合取前提都满足才建议 **mode-patch**：

- 本次交付已写出根因句（哪条路径、哪个函数/状态、为什么错或可优化）
- 按该根因修/优化无架构隐患

命中任一条则否决 patch，一律建议 propose：根因写不清或有竞争假说；未拍板的对外行为分叉；新模块/改边界/新进程外入口/多到达路径；跨层生命周期（一次行为穿过多层，改一层会改变另一层持有的状态或时序）；推翻 `fixed_list` 或 README 已有 invariant。

「优化」同样走这扇门。吃不准算有隐患。不能 `SwitchMode`，不能代执行。用户 `@mode-patch` / `@mode-propose` 才算退出本模式。

## 用户要求修改时

1. **不要改文件**（本模式仍禁止任何增删改）
2. 用对话给出对应交接（见下方「交付」）
3. 明确提示：当前是 `mode-explore`；按出口规则建议 **mode-patch**（`@mode-patch`）或 **mode-propose**（`@mode-propose`），并写清归类依据

## 交付

用中文直接回答。先给结论，再补证据（路径、符号、行为）。标出不确定点。可建议下一跳，但不要执行任何写入。不要写 `schemes.md` / `tasks.md`。产品分叉交给用户选，不要在 explore 里替用户选定。

### 长文总结

正文较长时（多段证据、跨多个文件、或多条假说），在正文之后写「总结」。短答复（一两段能说清）不必加。

总结只收束核心思想，让只读这一节的人也能懂：

- 问题或现状（一句）
- 根因或关键机制（一句；尚未坐实则标明是假说）
- 建议的下一跳及归类依据（一句）

不要在总结里重贴路径、调用链或代码细节。未决事项不在总结里展开，交给下面的选项。

### 未决事项用选项

需要用户拍板、且存在两种以上合理改法时，正文和总结之后调用 `AskQuestion`，不要只在正文里罗列后停住。

- 一个未决点一题；同一次调用可含多题
- 每个选项是一种改法：标签写清做什么、主要后果；至少 2 项
- 有倾向时放第一项，标签末尾加 `(Recommended)`
- 默认单选；仅当几种手段可以同时采用时设 `allow_multiple: true`
- 「维持现状」仅当它本身是合理手段时才作为一项
- 开放式澄清（现象没说清、要用户补充事实）用普通追问，不要硬套选项
- 接线细节（字段名、import、与现 API 同名的参数）不要拿来问
- 用户未选之前，出口建议仍可给出，但不要把未决分叉写成已选定方案

**→ mode-propose（默认）**：另一会话可独立消费的事实：

- 现有同类模式的路径（同类通道、同类入口、同类初始化）
- 调用链：从已有入口到将改的函数
- 不确定点与**行为分叉**：读不到的符号、多条到达路径、两条以上都合理的做法（改法分叉用上面的选项问用户）

**→ mode-patch**：对话里的短方案（不落盘），须含：

- 现象
- 根因句
- 要改的文件与函数
- 回归点（测什么；Bug 则双写 `agents/fixed_list.md`）

短方案若正文变长，同样在末尾给「总结」。

