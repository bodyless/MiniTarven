## 目录

- 2026-12-01 — 查看提示词看不出预设
- 2026-11-29 — 挂后台回来一片黑
- 2026-11-29 — 灵感选项先闪出思维链
- 2026-11-29 — 插件关掉后子项还留着
- 2026-11-29 — 纸飞机和灯泡隔得太开
- 2026-11-29 — 选项回复写成了角色的下一句
- 2026-11-29 — 灵感灯泡单独占一行
- 2026-11-29 — 空文本发送被续写条件拦住
- 2026-11-29 — 打开对话因 TavernScope 断言失败

## 条目格式

- 现象：用户能看到的问题
- 根因：为什么会发生
- 修复要点：以后不能再怎样写
- 相关：可选，文件或测试

## 清单

### 2026-12-01 — 查看提示词看不出预设
- **现象**：聊天顶栏的文档图标里能看到世界书、角色卡和对话，看不出哪些字来自预设。角色卡写了系统提示时，预设主提示被整段换掉，预览里更没有预设原文。
- **根因**：预览只显示发给模型的角色和正文。后处理会把相邻的系统消息拼成一条，预设和角色卡混在一起。被角色卡换掉的预设原文没有另列。
- **修复要点**：预览的每一段要带来源，例如「预设 · 主提示」「世界书（前）」「角色卡 · 描述」「对话」。来源只给预览看，不要放进发给模型的请求。被换掉、且正文里已经没有原文的预设，要列在「没有发送」下面，不要假装它已经发出去。
- **相关**：`lib/screens/chat_screen.dart`，`lib/logic/prompt_order.dart`，`lib/logic/prompt_turns.dart`，`test/tavern_logic_test.dart`

### 2026-11-29 — 挂后台回来一片黑
- **现象**：应用切到后台再回来，页面不恢复，只剩一片黑，必须重启进程。
- **根因**：HyperOS 销毁 TextureView 的表面后，`onSurfaceTextureDestroyed` 返回 true 并释放纹理，系统却经常不再回调 `onSurfaceTextureAvailable`。渲染器一直没有表面。窗口底色是 `#120E0B`，空表面看起来就是黑屏。只在 Dart 里 `scheduleFrame` 画不到已经不存在的表面上。
- **修复要点**：回到前台后不要只请求重绘。要把 TextureView 从父布局摘下再挂上，让 `onSurfaceTextureAvailable` 在 Activity 已 resume 时触发，走完整的 `onSurfaceCreated`。不要在 `removeView` 之后用这块 View 自己的 `post` 去 `addView`，摘掉之后它的消息不会跑。补画要用 `scheduleForcedFrame`，并且多补几次，第一次经常早于新表面挂上。
- **相关**：`MainActivity.kt`，`lib/logic/resume_redraw.dart`，`lib/app.dart`，`test/resume_redraw_test.dart`

### 2026-11-29 — 灵感选项先闪出思维链
- **现象**：点灯泡后先弹出一段思维链，接着被清空，然后才出现真正的选项。
- **根因**：思维链比正文先到。正文还是空的时候就拿思维链去解析，流式过程中把它当成了选项。
- **修复要点**：生成过程中只解析正文。等生成结束、正文仍是空的，才用思维链兜底。不要在流式过程中解析思维链。
- **相关**：`lib/plugins/option_reply/option_reply.dart`，`lib/plugins/option_reply/option_reply_ui.dart`，`test/option_reply_test.dart`

### 2026-11-29 — 插件关掉后子项还留着
- **现象**：选项回复的总开关关掉后，回复个数和「选择后立即发送」还停在下面，只是不能点。
- **根因**：子项用总开关做了禁用，没有从设置页拿掉。
- **修复要点**：插件总开关为关时，只留这个总开关，不要再画出它下面的个数、子开关和说明。不要改成灰色禁用。
- **相关**：`lib/plugins/option_reply/option_reply_ui.dart`，`test/option_reply_test.dart`

### 2026-11-29 — 纸飞机和灯泡隔得太开
- **现象**：纸飞机和灯泡并排时，中间空出大约一个图标的宽度，图标也偏大。
- **根因**：用了默认 `IconButton`，点击区域约 48，图标 24，两个按钮贴在一起时图标之间仍有约 24 的空隙。
- **修复要点**：输入栏这两个按钮要同时写上 `minimumSize` 和 `fixedSize`（图标 18，按钮 28×40），并 `tapTargetSize: shrinkWrap`。只改 `fixedSize` 会被 Material 3 默认最小 40 顶回去，图标一缩小，中间会显得更空。
- **相关**：`lib/screens/chat_screen.dart`，`test/chat_layout_test.dart`

### 2026-11-29 — 选项回复写成了角色的下一句
- **现象**：点灯泡得到的是角色口吻，像对方的下一句，不是用户自己要说的话。
- **根因**：普通补全里 assistant 是角色，主提示也要求写角色的下一句。只在末尾加一句「代替用户」，压不过这个身份。
- **修复要点**：选项回复必须先把 `user` 和 `assistant` 对调，让模型续写的是用户说过的那一侧，再追加「你就是用户」的指令。不要只追加指令，却把角色留在 assistant 上。
- **相关**：`lib/plugins/option_reply/option_reply.dart`，`test/option_reply_test.dart`

### 2026-11-29 — 灵感灯泡单独占一行
- **现象**：灯泡在纸飞机下面独占一行，输入区被撑高。
- **根因**：插件按钮被放到了纸飞机的下一行。
- **修复要点**：灯泡和纸飞机同一行，放在纸飞机右边，并与输入框垂直居中。不要再为它另起一行。
- **相关**：`lib/screens/chat_screen.dart`，`test/chat_layout_test.dart`

### 2026-11-29 — 空文本发送被续写条件拦住
- **现象**：删掉对方最新一条后，输入框空着点纸飞机，提示「没有可以续写的回复」。
- **根因**：空文本走了续写，但续写要求上一条必须是 assistant，否则直接停住。
- **修复要点**：纸飞机只看输入框。有字走普通发送；没字让对方续写。只有上一条本来就是对方说的，才接在那条后面。上一条是用户或已经删掉时，新开一条对方回复，不要把续写写进用户气泡，也不要因为上一条不是对方就拦住。
- **相关**：`lib/logic/chat_send.dart`，`lib/screens/chat_screen.dart`，`test/chat_send_test.dart`

### 2026-11-29 — 打开对话因 TavernScope 断言失败
- **现象**：点进一段聊天立刻断言失败：`TavernScope 不在树上`。
- **根因**：聊天页是 `Navigator.push` 出来的新路由，和包住首页的 `TavernScope` 是兄弟，不是子孙。`ChatScreen.build` 里调用 `TavernScope.of` 会直接断言。
- **修复要点**：聊天页只使用打开时传入的 `TavernController` 读显示设置，并监听它来刷新气泡。不要在这条路由上调用 `TavernScope.of`。
- **相关**：`lib/screens/chat_screen.dart`，`test/tag_visual_test.dart`
