#ifndef RUNNER_DESKTOP_BRIDGE_H_
#define RUNNER_DESKTOP_BRIDGE_H_

#include <windows.h>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <memory>
#include <optional>
#include <string>

#include "win32_window.h"

constexpr UINT WM_POMELO_TRAY = WM_APP + 1;
constexpr UINT_PTR kPomeloQuitFallbackTimerId = 1001;
constexpr ULONG_PTR kPomeloCopyDataDeepLinkTag = 0x504D4C4F;  // 'PMLO'

struct SavedWindowGeometry {
  int x = 10;
  int y = 10;
  int width = 1080;
  int height = 720;
  bool maximized = false;
  bool has_position = false;
};

// Registers clash:// and mihomo:// URL protocol handlers under HKCU\Software\Classes.
void RegisterUrlProtocols();

// Loads persisted window bounds from HKCU\Software\Pomelo\Window, validating monitor visibility.
SavedWindowGeometry LoadSavedWindowGeometry();

// Saves current window bounds and maximized state to HKCU\Software\Pomelo\Window.
void SaveWindowGeometry(HWND hwnd);

// Bridges Windows desktop capabilities (tray, startup, file dialog, single-instance deep links,
// admin elevation, external browser open, version info) to Dart over `com.pomelo.pomelo/desktop`.
class DesktopBridge {
 public:
  explicit DesktopBridge(HWND hwnd, flutter::BinaryMessenger* messenger);
  ~DesktopBridge();

  DesktopBridge(const DesktopBridge&) = delete;
  DesktopBridge& operator=(const DesktopBridge&) = delete;

  void SetPendingDeepLink(const std::string& uri);
  void SetMinimizeToTray(bool enabled) { minimize_to_tray_ = enabled; }
  bool MinimizeToTray() const { return minimize_to_tray_; }
  bool IsQuitting() const { return quitting_; }

  // Called from FlutterWindow::MessageHandler; returns true if message was handled.
  bool HandleWindowMessage(HWND hwnd, UINT message, WPARAM wparam,
                           LPARAM lparam, LRESULT* result);

  void ShowAndFocusWindow();

 private:
  void CreateTrayIcon();
  void RemoveTrayIcon();
  void ShowTrayContextMenu();
  void HandleTrayCommand(UINT cmd_id);
  void RequestDartQuit();
  void ForceDestroyWindow();

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void SendActionToDart(const std::string& method, const std::string& arg);

  HWND hwnd_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  UINT graceful_quit_msg_ = 0;
  bool tray_created_ = false;
  bool minimize_to_tray_ = true;
  bool quitting_ = false;
  bool is_maximized_ = false;

  std::string pending_deep_link_;

  // Tray menu state & localized labels synced from Dart.
  bool connected_ = false;
  std::string mode_ = "rule";
  bool sysproxy_enabled_ = false;
  std::wstring tray_tooltip_ = L"Pomelo";
  std::wstring label_show_ = L"Show / Hide Pomelo";
  std::wstring label_connect_ = L"Connect";
  std::wstring label_disconnect_ = L"Disconnect";
  std::wstring label_mode_rule_ = L"Rule Mode";
  std::wstring label_mode_global_ = L"Global Mode";
  std::wstring label_mode_direct_ = L"Direct Mode";
  std::wstring label_sysproxy_ = L"System Proxy";
  std::wstring label_quit_ = L"Quit Pomelo";
};

#endif  // RUNNER_DESKTOP_BRIDGE_H_
