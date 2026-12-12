#ifndef RUNNER_HOST_WINDOW_H_
#define RUNNER_HOST_WINDOW_H_

// 与 lib/platform/host.dart 的 phoneColumnMaxWidth 保持一致。
// 窗口按这个宽度打开；拉宽后 Dart 侧仍把内容收在同一宽度里。
constexpr int kPhoneColumnWidth = 480;
constexpr int kPreferredWindowHeight = 860;
constexpr int kMinWindowWidth = 360;
constexpr int kMinWindowHeight = 640;

#endif  // RUNNER_HOST_WINDOW_H_
