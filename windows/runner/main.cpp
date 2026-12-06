#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <cstring>
#include <string>
#include <vector>

#include "desktop_bridge.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr const wchar_t kSingleInstanceMutex[] =
    L"Local\\PomeloDesktopSingleInstance";
constexpr const wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";
constexpr const wchar_t kWindowTitle[] = L"Pomelo";

bool StartsWithInsensitive(const std::string& value, const char* prefix) {
  size_t len = strlen(prefix);
  if (value.size() < len) return false;
  for (size_t i = 0; i < len; ++i) {
    char a = value[i];
    char b = prefix[i];
    if (a >= 'A' && a <= 'Z') a = static_cast<char>(a - 'A' + 'a');
    if (b >= 'A' && b <= 'Z') b = static_cast<char>(b - 'A' + 'a');
    if (a != b) return false;
  }
  return true;
}

bool IsSupportedDeepLink(const std::string& arg) {
  return StartsWithInsensitive(arg, "clash://") ||
         StartsWithInsensitive(arg, "mihomo://");
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t* command_line, _In_ int show_command) {
  std::vector<std::string> command_line_arguments = GetCommandLineArguments();
  bool start_minimized = false;
  std::string initial_deep_link;
  for (const auto& arg : command_line_arguments) {
    if (arg == "--minimized") {
      start_minimized = true;
    } else if (initial_deep_link.empty() && IsSupportedDeepLink(arg)) {
      initial_deep_link = arg;
    }
  }

  HANDLE instance_mutex =
      ::CreateMutexW(nullptr, TRUE, kSingleInstanceMutex);
  if (instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing = ::FindWindowW(kWindowClassName, kWindowTitle);
    if (existing != nullptr) {
      if (!initial_deep_link.empty()) {
        COPYDATASTRUCT cds{};
        cds.dwData = kPomeloCopyDataDeepLinkTag;
        cds.cbData = static_cast<DWORD>(initial_deep_link.size() + 1);
        cds.lpData = const_cast<char*>(initial_deep_link.c_str());
        ::SendMessageW(existing, WM_COPYDATA, 0,
                       reinterpret_cast<LPARAM>(&cds));
      } else {
        ::ShowWindow(existing,
                     ::IsIconic(existing) ? SW_RESTORE : SW_SHOW);
        ::SetForegroundWindow(existing);
      }
    }
    ::CloseHandle(instance_mutex);
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  RegisterUrlProtocols();

  flutter::DartProject project(L"data");
  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  SavedWindowGeometry geo = LoadSavedWindowGeometry();
  int origin_x = geo.has_position ? geo.x : 60;
  int origin_y = geo.has_position ? geo.y : 60;
  if (origin_x < 0) origin_x = 0;
  if (origin_y < 0) origin_y = 0;

  FlutterWindow window(project, start_minimized, geo.maximized,
                       initial_deep_link);
  Win32Window::Point origin(static_cast<unsigned int>(origin_x),
                            static_cast<unsigned int>(origin_y));
  Win32Window::Size size(static_cast<unsigned int>(geo.width),
                         static_cast<unsigned int>(geo.height));
  if (!window.Create(kWindowTitle, origin, size)) {
    if (instance_mutex != nullptr) ::CloseHandle(instance_mutex);
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_mutex != nullptr) {
    ::ReleaseMutex(instance_mutex);
    ::CloseHandle(instance_mutex);
  }
  return EXIT_SUCCESS;
}
