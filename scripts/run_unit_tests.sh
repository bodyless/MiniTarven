#!/usr/bin/env bash
# 单元测试门禁。在仓库根执行 flutter test，退出码原样返回。
set -euo pipefail
cd "$(dirname "$0")/.."
flutter test
