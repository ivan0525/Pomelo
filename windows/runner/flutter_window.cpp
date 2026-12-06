#include "flutter_window.h"

#include <optional>
#include <utility>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             bool start_minimized, bool start_maximized,
                             std::string initial_deep_link)
    : project_(project),
      start_minimized_(start_minimized),
      start_maximized_(start_maximized),
      initial_deep_link_(std::move(initial_deep_link)) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  desktop_bridge_ = std::make_unique<DesktopBridge>(
      GetHandle(), flutter_controller_->engine()->messenger());
  if (!initial_deep_link_.empty()) {
    desktop_bridge_->SetPendingDeepLink(initial_deep_link_);
    initial_deep_link_.clear();
  }

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    if (start_minimized_) {
      return;
    }
    if (start_maximized_) {
      ::ShowWindow(GetHandle(), SW_SHOWMAXIMIZED);
    } else {
      this->Show();
    }
  });

  // Ensure a frame is scheduled so SetNextFrameCallback fires promptly.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (GetHandle() != nullptr) {
    SaveWindowGeometry(GetHandle());
  }
  desktop_bridge_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (desktop_bridge_) {
    LRESULT bridge_result = 0;
    if (desktop_bridge_->HandleWindowMessage(hwnd, message, wparam, lparam,
                                             &bridge_result)) {
      return bridge_result;
    }
  }

  if (message == WM_GETMINMAXINFO) {
    auto* mmi = reinterpret_cast<MINMAXINFO*>(lparam);
    if (mmi != nullptr) {
      HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
      double scale = dpi > 0 ? static_cast<double>(dpi) / 96.0 : 1.0;
      mmi->ptMinTrackSize.x = static_cast<LONG>(820 * scale);
      mmi->ptMinTrackSize.y = static_cast<LONG>(600 * scale);
      return 0;
    }
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      if (flutter_controller_ && flutter_controller_->engine()) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
