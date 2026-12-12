# 单元测试门禁。在仓库根执行 flutter test，退出码原样返回。
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Join-Path $PSScriptRoot '..')
flutter test
exit $LASTEXITCODE
