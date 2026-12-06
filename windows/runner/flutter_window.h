#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>
#include <string>

#include "desktop_bridge.h"
#include "win32_window.h"

// A window that hosts the Flutter view and the Windows desktop bridge.
class FlutterWindow : public Win32Window {
 public:
  explicit FlutterWindow(const flutter::DartProject& project,
                         bool start_minimized = false,
                         bool start_maximized = false,
                         std::string initial_deep_link = "");
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  flutter::DartProject project_;
  bool start_minimized_ = false;
  bool start_maximized_ = false;
  std::string initial_deep_link_;
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<DesktopBridge> desktop_bridge_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
