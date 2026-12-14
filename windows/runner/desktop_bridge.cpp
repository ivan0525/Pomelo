#include "desktop_bridge.h"

#include <commdlg.h>
#include <dwmapi.h>
#include <flutter_windows.h>
#include <shellapi.h>
#include <winver.h>

constexpr DWORD kDwmwaUseImmersiveDarkMode = 20;

#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <cstdint>
#include <variant>
#include <vector>

#include "resource.h"
#include "utils.h"

namespace {

constexpr const wchar_t kWindowRegPath[] = L"Software\\Pomelo\\Window";
constexpr const wchar_t kStartupRegPath[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr const wchar_t kStartupValueName[] = L"Pomelo";
constexpr const char kDesktopChannelName[] = "com.pomelo.pomelo/desktop";

constexpr UINT kTrayIconId = 1;
constexpr UINT kIdTrayShow = 40001;
constexpr UINT kIdTrayToggleConnect = 40002;
constexpr UINT kIdTrayModeRule = 40003;
constexpr UINT kIdTrayModeGlobal = 40004;
constexpr UINT kIdTrayModeDirect = 40005;
constexpr UINT kIdTrayToggleSysProxy = 40006;
constexpr UINT kIdTrayQuit = 40007;

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int needed = ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                     static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(needed), L'\0');
  int written = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), out.data(), needed);
  if (written <= 0) return std::wstring();
  return out;
}

std::wstring GetCurrentExePath() {
  std::vector<wchar_t> buf(MAX_PATH, L'\0');
  for (;;) {
    DWORD len = ::GetModuleFileNameW(nullptr, buf.data(),
                                     static_cast<DWORD>(buf.size()));
    if (len == 0) return std::wstring();
    if (len < buf.size() - 1) {
      return std::wstring(buf.data(), len);
    }
    if (buf.size() >= 32768) return std::wstring();
    buf.resize(buf.size() * 2, L'\0');
  }
}

void RegisterSingleProtocol(const wchar_t* scheme, const std::wstring& exe_path) {
  std::wstring base_key = std::wstring(L"Software\\Classes\\") + scheme;
  HKEY hkey = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, base_key.c_str(), 0, nullptr, 0,
                        KEY_SET_VALUE, nullptr, &hkey, nullptr) != ERROR_SUCCESS) {
    return;
  }
  std::wstring desc = std::wstring(L"URL:") + scheme + L" Protocol";
  ::RegSetValueExW(hkey, nullptr, 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(desc.c_str()),
                   static_cast<DWORD>((desc.size() + 1) * sizeof(wchar_t)));
  const wchar_t empty[] = L"";
  ::RegSetValueExW(hkey, L"URL Protocol", 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(empty), sizeof(empty));
  ::RegCloseKey(hkey);

  std::wstring cmd_key = base_key + L"\\shell\\open\\command";
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, cmd_key.c_str(), 0, nullptr, 0,
                        KEY_SET_VALUE, nullptr, &hkey, nullptr) == ERROR_SUCCESS) {
    std::wstring cmd = L"\"" + exe_path + L"\" \"%1\"";
    ::RegSetValueExW(hkey, nullptr, 0, REG_SZ,
                     reinterpret_cast<const BYTE*>(cmd.c_str()),
                     static_cast<DWORD>((cmd.size() + 1) * sizeof(wchar_t)));
    ::RegCloseKey(hkey);
  }
}

bool ReadRegDword(HKEY key, const wchar_t* name, DWORD* out) {
  DWORD size = sizeof(DWORD);
  DWORD type = 0;
  LSTATUS status =
      ::RegQueryValueExW(key, name, nullptr, &type,
                         reinterpret_cast<BYTE*>(out), &size);
  return status == ERROR_SUCCESS && type == REG_DWORD;
}

void WriteRegDword(HKEY key, const wchar_t* name, DWORD value) {
  ::RegSetValueExW(key, name, 0, REG_DWORD,
                   reinterpret_cast<const BYTE*>(&value), sizeof(value));
}

bool IsProcessElevated() {
  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) {
    return false;
  }
  TOKEN_ELEVATION elevation{};
  DWORD size = sizeof(elevation);
  BOOL ok = ::GetTokenInformation(token, TokenElevation, &elevation, size, &size);
  ::CloseHandle(token);
  return ok && elevation.TokenIsElevated != 0;
}

std::string ReadStringArg(const flutter::EncodableMap& map, const char* key,
                          const std::string& fallback = "") {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* s = std::get_if<std::string>(&it->second)) {
    return *s;
  }
  return fallback;
}

bool ReadBoolArg(const flutter::EncodableMap& map, const char* key,
                 bool fallback = false) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* b = std::get_if<bool>(&it->second)) {
    return *b;
  }
  return fallback;
}

std::optional<std::string> ReadFileUtf8(const std::wstring& path) {
  HANDLE file = ::CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ,
                              nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL,
                              nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return std::nullopt;
  }
  LARGE_INTEGER file_size{};
  if (!::GetFileSizeEx(file, &file_size) || file_size.QuadPart < 0 ||
      file_size.QuadPart > 16 * 1024 * 1024) {
    ::CloseHandle(file);
    return std::nullopt;
  }
  const DWORD total = static_cast<DWORD>(file_size.QuadPart);
  std::string content(total, '\0');
  DWORD offset = 0;
  while (offset < total) {
    DWORD read_bytes = 0;
    if (!::ReadFile(file, content.data() + offset, total - offset, &read_bytes,
                    nullptr) ||
        read_bytes == 0) {
      ::CloseHandle(file);
      return std::nullopt;
    }
    offset += read_bytes;
  }
  ::CloseHandle(file);
  return content;
}

std::wstring FileBaseName(const std::wstring& path) {
  size_t pos = path.find_last_of(L"\\/");
  if (pos == std::wstring::npos) return path;
  return path.substr(pos + 1);
}

bool EndsWithExeInsensitive(const std::wstring& path) {
  if (path.size() < 4) return false;
  const wchar_t expected[4] = {L'.', L'e', L'x', L'e'};
  const size_t start = path.size() - 4;
  for (size_t i = 0; i < 4; ++i) {
    wchar_t c = path[start + i];
    if (c >= L'A' && c <= L'Z') {
      c = static_cast<wchar_t>(c - L'A' + L'a');
    }
    if (c != expected[i]) return false;
  }
  return true;
}

}  // namespace

void RegisterUrlProtocols() {
  std::wstring exe_path = GetCurrentExePath();
  if (exe_path.empty()) return;
  RegisterSingleProtocol(L"clash", exe_path);
  RegisterSingleProtocol(L"mihomo", exe_path);
}

SavedWindowGeometry LoadSavedWindowGeometry() {
  SavedWindowGeometry geo;
  HKEY key = nullptr;
  if (::RegOpenKeyExW(HKEY_CURRENT_USER, kWindowRegPath, 0, KEY_READ, &key) !=
      ERROR_SUCCESS) {
    return geo;
  }

  DWORD x = 0;
  DWORD y = 0;
  DWORD w = 0;
  DWORD h = 0;
  DWORD max_flag = 0;
  bool has_x = ReadRegDword(key, L"x", &x);
  bool has_y = ReadRegDword(key, L"y", &y);
  bool has_w = ReadRegDword(key, L"width", &w);
  bool has_h = ReadRegDword(key, L"height", &h);
  if (ReadRegDword(key, L"maximized", &max_flag)) {
    geo.maximized = max_flag != 0;
  }
  ::RegCloseKey(key);

  if (has_w && has_h && w >= 820 && w <= 7680 && h >= 600 && h <= 4320) {
    geo.width = static_cast<int>(w);
    geo.height = static_cast<int>(h);
  }
  if (has_x && has_y) {
    int sx = static_cast<int>(static_cast<int32_t>(x));
    int sy = static_cast<int>(static_cast<int32_t>(y));
    RECT candidate{sx, sy, sx + geo.width, sy + geo.height};
    if (::MonitorFromRect(&candidate, MONITOR_DEFAULTTONULL) != nullptr) {
      geo.x = sx;
      geo.y = sy;
      geo.has_position = true;
    }
  }
  return geo;
}

void SaveWindowGeometry(HWND hwnd) {
  if (!hwnd || !::IsWindow(hwnd)) return;

  WINDOWPLACEMENT wp{};
  wp.length = sizeof(wp);
  if (!::GetWindowPlacement(hwnd, &wp)) return;

  const RECT& r = wp.rcNormalPosition;
  int width = static_cast<int>(r.right - r.left);
  int height = static_cast<int>(r.bottom - r.top);
  if (width < 400 || height < 300) return;

  // Convert physical pixels stored by GetWindowPlacement to logical DIPs so
  // Win32Window::Create scales consistently on restore.
  HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
  UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  double scale = dpi > 0 ? static_cast<double>(dpi) / 96.0 : 1.0;
  int logical_x = static_cast<int>(r.left / scale);
  int logical_y = static_cast<int>(r.top / scale);
  int logical_w = (std::max)(820, static_cast<int>(width / scale));
  int logical_h = (std::max)(600, static_cast<int>(height / scale));

  HKEY key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, kWindowRegPath, 0, nullptr, 0,
                        KEY_SET_VALUE, nullptr, &key, nullptr) != ERROR_SUCCESS) {
    return;
  }
  WriteRegDword(key, L"x", static_cast<DWORD>(static_cast<int32_t>(logical_x)));
  WriteRegDword(key, L"y", static_cast<DWORD>(static_cast<int32_t>(logical_y)));
  WriteRegDword(key, L"width", static_cast<DWORD>(logical_w));
  WriteRegDword(key, L"height", static_cast<DWORD>(logical_h));
  WriteRegDword(key, L"maximized", wp.showCmd == SW_SHOWMAXIMIZED ? 1 : 0);
  ::RegCloseKey(key);
}

DesktopBridge::DesktopBridge(HWND hwnd, flutter::BinaryMessenger* messenger)
    : hwnd_(hwnd) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, kDesktopChannelName,
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleMethodCall(call, std::move(result));
      });
  graceful_quit_msg_ = ::RegisterWindowMessageW(L"PomeloGracefulQuit");
  if (graceful_quit_msg_ != 0 && hwnd_ != nullptr) {
    ::ChangeWindowMessageFilterEx(hwnd_, graceful_quit_msg_, MSGFLT_ALLOW,
                                  nullptr);
  }
  is_maximized_ = hwnd_ != nullptr && ::IsZoomed(hwnd_) != FALSE;
  CreateTrayIcon();
}

DesktopBridge::~DesktopBridge() {
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
  }
  RemoveTrayIcon();
}

void DesktopBridge::SetPendingDeepLink(const std::string& uri) {
  if (uri.empty()) return;
  pending_deep_link_ = uri;
  SendActionToDart("onDeepLinkReceived", uri);
}

void DesktopBridge::CreateTrayIcon() {
  if (tray_created_ || !hwnd_) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = hwnd_;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  nid.uCallbackMessage = WM_POMELO_TRAY;
  nid.hIcon = ::LoadIconW(::GetModuleHandleW(nullptr),
                          MAKEINTRESOURCEW(IDI_APP_ICON));
  wcsncpy_s(nid.szTip, tray_tooltip_.c_str(), _TRUNCATE);
  if (::Shell_NotifyIconW(NIM_ADD, &nid)) {
    nid.uVersion = NOTIFYICON_VERSION_4;
    ::Shell_NotifyIconW(NIM_SETVERSION, &nid);
    tray_created_ = true;
  }
}

void DesktopBridge::RemoveTrayIcon() {
  if (!tray_created_ || !hwnd_) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(nid);
  nid.hWnd = hwnd_;
  nid.uID = kTrayIconId;
  ::Shell_NotifyIconW(NIM_DELETE, &nid);
  tray_created_ = false;
}

void DesktopBridge::ShowAndFocusWindow() {
  if (!hwnd_) return;
  if (::IsIconic(hwnd_)) {
    ::ShowWindow(hwnd_, SW_RESTORE);
  } else {
    ::ShowWindow(hwnd_, SW_SHOW);
  }
  ::SetForegroundWindow(hwnd_);
}

void DesktopBridge::ShowTrayContextMenu() {
  HMENU menu = ::CreatePopupMenu();
  if (!menu) return;

  ::AppendMenuW(menu, MF_STRING, kIdTrayShow, label_show_.c_str());
  ::AppendMenuW(menu, MF_STRING, kIdTrayToggleConnect,
                connected_ ? label_disconnect_.c_str() : label_connect_.c_str());
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);

  auto add_mode_item = [&](UINT id, const std::wstring& text, bool selected) {
    UINT flags = MF_STRING | (selected ? (MF_CHECKED | MFT_RADIOCHECK) : 0);
    ::AppendMenuW(menu, flags, id, text.c_str());
  };
  add_mode_item(kIdTrayModeRule, label_mode_rule_, mode_ == "rule");
  add_mode_item(kIdTrayModeGlobal, label_mode_global_, mode_ == "global");
  add_mode_item(kIdTrayModeDirect, label_mode_direct_, mode_ == "direct");

  ::AppendMenuW(menu,
                MF_STRING | (sysproxy_enabled_ ? MF_CHECKED : MF_UNCHECKED),
                kIdTrayToggleSysProxy, label_sysproxy_.c_str());
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kIdTrayQuit, label_quit_.c_str());

  POINT pt{};
  ::GetCursorPos(&pt);
  ::SetForegroundWindow(hwnd_);
  UINT cmd = static_cast<UINT>(
      ::TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
                       pt.x, pt.y, 0, hwnd_, nullptr));
  ::DestroyMenu(menu);
  ::PostMessageW(hwnd_, WM_NULL, 0, 0);

  if (cmd != 0) {
    HandleTrayCommand(cmd);
  }
}

void DesktopBridge::HandleTrayCommand(UINT cmd_id) {
  switch (cmd_id) {
    case kIdTrayShow:
      if (::IsWindowVisible(hwnd_) && !::IsIconic(hwnd_)) {
        ::ShowWindow(hwnd_, SW_HIDE);
      } else {
        ShowAndFocusWindow();
      }
      break;
    case kIdTrayToggleConnect:
      SendActionToDart("onTrayAction", "toggle_connect");
      break;
    case kIdTrayModeRule:
      SendActionToDart("onTrayAction", "mode_rule");
      break;
    case kIdTrayModeGlobal:
      SendActionToDart("onTrayAction", "mode_global");
      break;
    case kIdTrayModeDirect:
      SendActionToDart("onTrayAction", "mode_direct");
      break;
    case kIdTrayToggleSysProxy:
      SendActionToDart("onTrayAction", "toggle_sysproxy");
      break;
    case kIdTrayQuit:
      RequestDartQuit();
      break;
    default:
      break;
  }
}

void DesktopBridge::RequestDartQuit() {
  if (quitting_) return;
  quitting_ = true;
  ::SetTimer(hwnd_, kPomeloQuitFallbackTimerId, 2500, nullptr);
  SendActionToDart("onAppQuitRequested", "");
}

void DesktopBridge::ForceDestroyWindow() {
  ::KillTimer(hwnd_, kPomeloQuitFallbackTimerId);
  RemoveTrayIcon();
  if (hwnd_ && ::IsWindow(hwnd_)) {
    ::DestroyWindow(hwnd_);
  }
}

void DesktopBridge::SendActionToDart(const std::string& method,
                                     const std::string& arg) {
  if (!channel_) return;
  auto payload = arg.empty()
                     ? std::make_unique<flutter::EncodableValue>()
                     : std::make_unique<flutter::EncodableValue>(arg);
  channel_->InvokeMethod(method, std::move(payload));
}

bool DesktopBridge::HandleWindowMessage(HWND hwnd, UINT message, WPARAM wparam,
                                        LPARAM lparam, LRESULT* result) {
  if (graceful_quit_msg_ != 0 && message == graceful_quit_msg_) {
    RequestDartQuit();
    *result = 1;
    return true;
  }
  switch (message) {
    case WM_SIZE: {
      if (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED) {
        const bool now_maximized = ::IsZoomed(hwnd) != FALSE;
        if (now_maximized != is_maximized_) {
          is_maximized_ = now_maximized;
          if (channel_) {
            channel_->InvokeMethod(
                "onWindowMaximizedChanged",
                std::make_unique<flutter::EncodableValue>(now_maximized));
          }
        }
      }
      break;
    }
    case WM_POMELO_TRAY: {
      UINT event = LOWORD(lparam);
      if (event == WM_LBUTTONUP || event == WM_LBUTTONDBLCLK ||
          event == NIN_SELECT) {
        ShowAndFocusWindow();
        *result = 0;
        return true;
      }
      if (event == WM_RBUTTONUP || event == WM_CONTEXTMENU) {
        ShowTrayContextMenu();
        *result = 0;
        return true;
      }
      break;
    }
    case WM_CLOSE: {
      if (minimize_to_tray_ && !quitting_) {
        ::ShowWindow(hwnd, SW_HIDE);
        *result = 0;
        return true;
      }
      if (!quitting_) {
        RequestDartQuit();
        *result = 0;
        return true;
      }
      break;
    }
    case WM_TIMER: {
      if (wparam == kPomeloQuitFallbackTimerId) {
        ForceDestroyWindow();
        *result = 0;
        return true;
      }
      break;
    }
    case WM_COPYDATA: {
      const auto* cds = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
      if (cds && cds->dwData == kPomeloCopyDataDeepLinkTag &&
          cds->lpData != nullptr && cds->cbData > 0) {
        std::string uri(static_cast<const char*>(cds->lpData),
                        static_cast<size_t>(cds->cbData));
        if (!uri.empty() && uri.back() == '\0') {
          uri.pop_back();
        }
        SetPendingDeepLink(uri);
        ShowAndFocusWindow();
        *result = TRUE;
        return true;
      }
      break;
    }
    case WM_QUERYENDSESSION: {
      if ((static_cast<ULONG_PTR>(lparam) & ENDSESSION_CLOSEAPP) != 0) {
        *result = TRUE;
        return true;
      }
      break;
    }
    case WM_ENDSESSION: {
      if (wparam) {
        SaveWindowGeometry(hwnd);
        RemoveTrayIcon();
        if ((static_cast<ULONG_PTR>(lparam) & ENDSESSION_CLOSEAPP) != 0) {
          RequestDartQuit();
        }
      }
      break;
    }
  }
  return false;
}

void DesktopBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "pickLocalYamlFile") {
    wchar_t file_buf[4096]{};
    OPENFILENAMEW ofn{};
    ofn.lStructSize = sizeof(ofn);
    ofn.hwndOwner = hwnd_;
    ofn.lpstrFilter =
        L"Clash / Mihomo YAML (*.yaml;*.yml)\0*.yaml;*.yml\0All Files (*.*)\0*.*\0";
    ofn.lpstrFile = file_buf;
    ofn.nMaxFile = static_cast<DWORD>(sizeof(file_buf) / sizeof(wchar_t));
    ofn.Flags = OFN_PATHMUSTEXIST | OFN_FILEMUSTEXIST | OFN_NOCHANGEDIR;
    if (!::GetOpenFileNameW(&ofn)) {
      result->Success(flutter::EncodableValue());
      return;
    }
    std::wstring path(file_buf);
    auto content = ReadFileUtf8(path);
    if (!content.has_value()) {
      result->Error("READ_FAILED", "Failed to read selected YAML file");
      return;
    }
    flutter::EncodableMap map;
    map[flutter::EncodableValue("name")] =
        flutter::EncodableValue(Utf8FromUtf16(FileBaseName(path).c_str()));
    map[flutter::EncodableValue("content")] =
        flutter::EncodableValue(*content);
    result->Success(flutter::EncodableValue(map));
    return;
  }

  if (method == "openExternalUrl") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    std::string url = args ? ReadStringArg(*args, "url") : "";
    bool valid = url.rfind("https://", 0) == 0 || url.rfind("http://", 0) == 0;
    if (!valid) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    std::wstring wurl = Utf16FromUtf8(url);
    HINSTANCE res = ::ShellExecuteW(hwnd_, L"open", wurl.c_str(), nullptr,
                                    nullptr, SW_SHOWNORMAL);
    bool ok = reinterpret_cast<INT_PTR>(res) > 32;
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "consumePendingDeepLink") {
    if (pending_deep_link_.empty()) {
      result->Success(flutter::EncodableValue());
    } else {
      std::string out = std::move(pending_deep_link_);
      pending_deep_link_.clear();
      result->Success(flutter::EncodableValue(out));
    }
    return;
  }

  if (method == "getLaunchAtStartup") {
    HKEY key = nullptr;
    bool enabled = false;
    if (::RegOpenKeyExW(HKEY_CURRENT_USER, kStartupRegPath, 0, KEY_READ,
                        &key) == ERROR_SUCCESS) {
      DWORD type = 0;
      DWORD size = 0;
      LSTATUS st = ::RegQueryValueExW(key, kStartupValueName, nullptr, &type,
                                      nullptr, &size);
      enabled = (st == ERROR_SUCCESS &&
                 (type == REG_SZ || type == REG_EXPAND_SZ) && size > 2);
      ::RegCloseKey(key);
    }
    result->Success(flutter::EncodableValue(enabled));
    return;
  }

  if (method == "setLaunchAtStartup") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    bool enable = args ? ReadBoolArg(*args, "enabled", false) : false;
    HKEY key = nullptr;
    LSTATUS st = ::RegCreateKeyExW(HKEY_CURRENT_USER, kStartupRegPath, 0,
                                   nullptr, 0, KEY_SET_VALUE, nullptr, &key,
                                   nullptr);
    if (st != ERROR_SUCCESS) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    bool ok = false;
    if (enable) {
      std::wstring exe = GetCurrentExePath();
      if (!exe.empty()) {
        std::wstring cmd = L"\"" + exe + L"\" --minimized";
        ok = ::RegSetValueExW(
                 key, kStartupValueName, 0, REG_SZ,
                 reinterpret_cast<const BYTE*>(cmd.c_str()),
                 static_cast<DWORD>((cmd.size() + 1) * sizeof(wchar_t))) ==
             ERROR_SUCCESS;
      }
    } else {
      LSTATUS del = ::RegDeleteValueW(key, kStartupValueName);
      ok = (del == ERROR_SUCCESS || del == ERROR_FILE_NOT_FOUND);
    }
    ::RegCloseKey(key);
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "setMinimizeToTray") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    minimize_to_tray_ = args ? ReadBoolArg(*args, "enabled", true) : true;
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "updateTrayState") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (args) {
      connected_ = ReadBoolArg(*args, "connected", connected_);
      mode_ = ReadStringArg(*args, "mode", mode_);
      sysproxy_enabled_ =
          ReadBoolArg(*args, "systemProxy", sysproxy_enabled_);

      auto update_label = [&](const char* key, std::wstring& target) {
        std::string val = ReadStringArg(*args, key);
        if (!val.empty()) target = Utf16FromUtf8(val);
      };
      update_label("tooltip", tray_tooltip_);
      update_label("showLabel", label_show_);
      update_label("connectLabel", label_connect_);
      update_label("disconnectLabel", label_disconnect_);
      update_label("modeRuleLabel", label_mode_rule_);
      update_label("modeGlobalLabel", label_mode_global_);
      update_label("modeDirectLabel", label_mode_direct_);
      update_label("sysProxyLabel", label_sysproxy_);
      update_label("quitLabel", label_quit_);

      if (tray_created_ && hwnd_) {
        NOTIFYICONDATAW nid{};
        nid.cbSize = sizeof(nid);
        nid.hWnd = hwnd_;
        nid.uID = kTrayIconId;
        nid.uFlags = NIF_TIP;
        wcsncpy_s(nid.szTip, tray_tooltip_.c_str(), _TRUNCATE);
        ::Shell_NotifyIconW(NIM_MODIFY, &nid);
      }
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "isElevated") {
    result->Success(flutter::EncodableValue(IsProcessElevated()));
    return;
  }

  if (method == "relaunchAsAdmin") {
    std::wstring exe = GetCurrentExePath();
    if (exe.empty()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    HINSTANCE res = ::ShellExecuteW(hwnd_, L"runas", exe.c_str(), nullptr,
                                    nullptr, SW_SHOWNORMAL);
    bool ok = reinterpret_cast<INT_PTR>(res) > 32;
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "launchInstaller") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    std::string path = args ? ReadStringArg(*args, "path") : "";
    bool silent = args ? ReadBoolArg(*args, "silent", true) : true;
    std::wstring wpath = Utf16FromUtf8(path);
    DWORD attrs =
        wpath.empty() ? INVALID_FILE_ATTRIBUTES : ::GetFileAttributesW(wpath.c_str());
    if (wpath.empty() || !EndsWithExeInsensitive(wpath) ||
        attrs == INVALID_FILE_ATTRIBUTES ||
        (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    std::wstring params =
        silent ? L"/SP- /SILENT /NORESTART /CLOSEAPPLICATIONS /FORCECLOSEAPPLICATIONS"
               : L"";
    HINSTANCE res = ::ShellExecuteW(
        hwnd_, L"open", wpath.c_str(),
        params.empty() ? nullptr : params.c_str(), nullptr, SW_SHOWNORMAL);
    bool ok = reinterpret_cast<INT_PTR>(res) > 32;
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "quitApp") {
    quitting_ = true;
    result->Success(flutter::EncodableValue(true));
    ForceDestroyWindow();
    return;
  }

  if (method == "getAppVersion") {
    std::wstring exe = GetCurrentExePath();
    DWORD dummy = 0;
    DWORD info_size =
        exe.empty() ? 0 : ::GetFileVersionInfoSizeW(exe.c_str(), &dummy);
    if (info_size == 0) {
      result->Success(flutter::EncodableValue());
      return;
    }
    std::vector<BYTE> data(info_size);
    if (!::GetFileVersionInfoW(exe.c_str(), 0, info_size, data.data())) {
      result->Success(flutter::EncodableValue());
      return;
    }
    VS_FIXEDFILEINFO* fixed = nullptr;
    UINT fixed_len = 0;
    if (!::VerQueryValueW(data.data(), L"\\",
                          reinterpret_cast<LPVOID*>(&fixed), &fixed_len) ||
        !fixed) {
      result->Success(flutter::EncodableValue());
      return;
    }
    int major = HIWORD(fixed->dwProductVersionMS);
    int minor = LOWORD(fixed->dwProductVersionMS);
    int patch = HIWORD(fixed->dwProductVersionLS);
    int build = LOWORD(fixed->dwProductVersionLS);
    std::string ver = std::to_string(major) + "." + std::to_string(minor) +
                      "." + std::to_string(patch);
    flutter::EncodableMap map;
    map[flutter::EncodableValue("versionName")] = flutter::EncodableValue(ver);
    map[flutter::EncodableValue("versionCode")] =
        flutter::EncodableValue(build);
    result->Success(flutter::EncodableValue(map));
    return;
  }

  if (method == "startWindowDrag") {
    result->Success(flutter::EncodableValue(true));
    if (hwnd_ != nullptr) {
      ::ReleaseCapture();
      ::SendMessageW(hwnd_, WM_NCLBUTTONDOWN, HTCAPTION, 0);
    }
    return;
  }

  if (method == "minimizeWindow") {
    if (hwnd_ != nullptr) {
      ::ShowWindow(hwnd_, SW_MINIMIZE);
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "toggleMaximizeWindow") {
    bool now_max = false;
    if (hwnd_ != nullptr) {
      ::ShowWindow(hwnd_, ::IsZoomed(hwnd_) ? SW_RESTORE : SW_MAXIMIZE);
      now_max = ::IsZoomed(hwnd_) != FALSE;
      is_maximized_ = now_max;
    }
    result->Success(flutter::EncodableValue(now_max));
    return;
  }

  if (method == "closeWindow") {
    if (hwnd_ != nullptr) {
      ::PostMessageW(hwnd_, WM_CLOSE, 0, 0);
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "isWindowMaximized") {
    const bool now_max = hwnd_ != nullptr && ::IsZoomed(hwnd_) != FALSE;
    is_maximized_ = now_max;
    result->Success(flutter::EncodableValue(now_max));
    return;
  }

  if (method == "setWindowTheme") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    const bool is_dark = args ? ReadBoolArg(*args, "dark", false) : false;
    if (hwnd_ != nullptr) {
      BOOL dark_mode = is_dark ? TRUE : FALSE;
      ::DwmSetWindowAttribute(hwnd_, kDwmwaUseImmersiveDarkMode,
                              &dark_mode, sizeof(dark_mode));
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  result->NotImplemented();
}
