---
name: run-unit-tests
description: >-
  Run Mind Recall unit tests in a generalPurpose subagent and return only
  PASSED or failed test names plus assertion diffs. Use when running
  scripts/run_unit_tests, a single flutter test file under test/, or the
  unit-test completion gate. Never run those commands in the parent session.
---

# run-unit-tests

主会话不执行测试命令。`scripts/run_unit_tests` 与调试用的单文件 `flutter test` 都派发子代理；子代理的最终消息是主上下文里唯一允许出现的测试输出。

## 派发

`Task`，`subagent_type: generalPurpose`，`run_in_background: false`。prompt 自包含，不要让子代理先通读仓库。

命令只许这两个之一（仓库根、按当前系统选全量脚本）：

- 完成门禁：Windows `.\scripts\run_unit_tests.ps1`；macOS / Linux `./scripts/run_unit_tests.sh`
- 调试：`flutter test test/<一个文件>.dart`（仅 `test/` 下一个文件）

完成前必须再派发一次全量，且摘要为 `PASSED`。调试单文件通过不能代替全量。

把下面整段放进 prompt，替换 `{repo}` 与 `{command}`：

```
你只跑测试，不改文件，不读源码。
仓库根：{repo}
命令：{command}
在仓库根用 Shell 执行该命令。全量 block_until_ms 至少 300000；单文件至少 120000。
通过且退出码为 0 时，最终回复只能是这一行：
PASSED
否则最终回复只能是：
FAILED
- <用例全名>
  Expected: <一行>
  Actual: <一行>
没有 Expected/Actual 时，该条第二行改为异常首行（不超过 160 字）。
没有用例名时：
FAILED
- <退出码> <首条错误，不超过 160 字>
禁止粘贴通过列表、进度、堆栈、完整日志。
```

## 主会话

- 禁止用本会话 Shell 跑 `scripts/run_unit_tests` 或 `flutter test`
- 只凭子代理最终消息改代码或宣告完成
- 回传超出上述格式时，丢掉多余正文，只留 `PASSED` 或失败用例名与断言差；缺断言差则按同一格式再派发一次，不要在主会话重跑命令
- 向用户汇报时同样只给 `PASSED`，或失败用例名与断言差
