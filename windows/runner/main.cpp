#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "host_window.h"
#include "utils.h"

namespace {

int FitWindowLength(int preferred, int available, int minimum, int margin) {
  int limit = available - margin;
  if (limit < minimum) {
    limit = minimum;
  }
  int length = preferred;
  if (length > limit) {
    length = limit;
  }
  if (length < minimum) {
    length = minimum;
  }
  return length;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  // 按手机宽度打开，并尽量落在工作区中间。拉宽后的内容宽度由 Dart 侧再收一次。
  RECT work_area = {0, 0, GetSystemMetrics(SM_CXSCREEN), GetSystemMetrics(SM_CYSCREEN)};
  SystemParametersInfoW(SPI_GETWORKAREA, 0, &work_area, 0);
  UINT dpi = GetDpiForSystem();
  if (dpi == 0) {
    dpi = 96;
  }
  const double scale = dpi / 96.0;
  const int logical_width = static_cast<int>((work_area.right - work_area.left) / scale);
  const int logical_height = static_cast<int>((work_area.bottom - work_area.top) / scale);
  const int width = FitWindowLength(kPhoneColumnWidth, logical_width, kMinWindowWidth, 32);
  const int height = FitWindowLength(kPreferredWindowHeight, logical_height, kMinWindowHeight, 48);
  int origin_x = (logical_width - width) / 2;
  int origin_y = (logical_height - height) / 2;
  if (origin_x < 0) {
    origin_x = 0;
  }
  if (origin_y < 0) {
    origin_y = 0;
  }
  Win32Window::Point origin(static_cast<unsigned int>(origin_x), static_cast<unsigned int>(origin_y));
  Win32Window::Size size(static_cast<unsigned int>(width), static_cast<unsigned int>(height));
  if (!window.Create(L"迷你酒馆", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
