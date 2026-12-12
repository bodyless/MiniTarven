import 'dart:io';

/// 安卓是主平台。Windows 只在这里列出的点上走自己的路径。
enum AppHost { android, windows, other }

/// 与 `windows/runner/host_window.h` 的 `kPhoneColumnWidth` 保持一致。
const phoneColumnMaxWidth = 480.0;

const androidSettingsApiHint =
    '填写 OpenAI 兼容的 Chat Completions 地址。手机直接请求它，不经过酒馆服务器。本地或局域网地址也可以，例如 http://192.168.1.6:11434/v1。';

const windowsSettingsApiHint =
    '填写 OpenAI 兼容的 Chat Completions 地址。这台电脑直接请求它，不经过酒馆服务器。本地或局域网地址也可以，例如 http://192.168.1.6:11434/v1。';

const androidMissingApiBanner = '还没有填写接口。到设置页写上地址和模型名，手机就会直接请求它。';

const windowsMissingApiBanner = '还没有填写接口。到设置页写上地址和模型名，这台电脑就会直接请求它。';

const androidPickPortraitLabel = '从相册选择背景';

const windowsPickPortraitLabel = '选择背景图片';

const androidMissingPortraitNotice = '先从相册选一张图片，才能导出 PNG 角色卡';

const windowsMissingPortraitNotice = '先选一张图片，才能导出 PNG 角色卡';

const androidUnreadableFileNotice = '没有读到文件。请在系统设置里允许迷你酒馆读取照片和文件，然后再试一次。';

const windowsUnreadableFileNotice = '没有读到文件。';

AppHost currentHost() {
  if (Platform.isAndroid) return AppHost.android;
  if (Platform.isWindows) return AppHost.windows;
  return AppHost.other;
}

/// 只有安卓申请存储权限。Windows 的系统对话框不需要这项权限。
bool requestsStoragePermission(AppHost host) => host == AppHost.android;

/// 红米的系统选择器会停在安全访问模式，所以安卓才用应用内文件夹列表。
bool offersInAppFolderBrowser(AppHost host) => host == AppHost.android;

/// 回到前台后补画只服务安卓的 TextureView。Windows 没有这块失效表面。
bool redrawAfterResume(AppHost host) => host == AppHost.android;

/// file_picker 的 Windows 实现丢掉 saveFile 的 bytes，调用方必须覆盖写入。
/// 安卓选择器会自己写，不能改成一律覆盖。
bool callerOverwritesSavedFile(AppHost host) => host == AppHost.windows;

/// 拉宽窗口时把界面收在手机宽度里，背景裁切和气泡宽度才跟安卓一致。
bool limitsContentToPhoneColumn(AppHost host) => host == AppHost.windows;

/// 不锁住父窗口时，Windows 文件对话框会落到应用后面。
bool lockFileDialogToWindow(AppHost host) => host == AppHost.windows;

/// 安卓继续用框架默认的拖动设备，不把鼠标加进去。
bool scrollDragIncludesMouse(AppHost host) => host == AppHost.windows;

String settingsApiHint(AppHost host) => host == AppHost.windows ? windowsSettingsApiHint : androidSettingsApiHint;

String missingApiBanner(AppHost host) => host == AppHost.windows ? windowsMissingApiBanner : androidMissingApiBanner;

String pickPortraitLabel(AppHost host) => host == AppHost.windows ? windowsPickPortraitLabel : androidPickPortraitLabel;

String missingPortraitNotice(AppHost host) =>
    host == AppHost.windows ? windowsMissingPortraitNotice : androidMissingPortraitNotice;

String unreadableFileNotice(AppHost host) =>
    host == AppHost.windows ? windowsUnreadableFileNotice : androidUnreadableFileNotice;
