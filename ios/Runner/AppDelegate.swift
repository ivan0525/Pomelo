import Flutter
import NetworkExtension
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL {
      PomeloVpnPlugin.storeDeepLink(url.absoluteString)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    PomeloVpnPlugin.storeDeepLink(url.absoluteString)
    return super.application(app, open: url, options: options)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PomeloVpnPlugin") {
      PomeloVpnPlugin.register(with: registrar)
    }
  }
}

/// Manages iOS NETunnelProviderManager lifecycle, App Group config sharing,
/// Deep Link intake, and local YAML document picking.
final class PomeloVpnPlugin: NSObject, FlutterPlugin, FlutterStreamHandler, UIDocumentPickerDelegate {
  private static let methodChannelName = "com.pomelo.pomelo/vpn"
  private static let eventChannelName = "com.pomelo.pomelo/vpn_state"
  private static let appGroupId = "group.com.pomelo.pomelo"
  private static let tunnelBundleId = "com.pomelo.pomelo.PacketTunnel"

  private static var pendingDeepLink: String?

  private var eventSink: FlutterEventSink?
  private var manager: NETunnelProviderManager?
  private var pendingPickerResult: FlutterResult?
  private var lastControllerAddress: String?
  private var lastControllerSecret: String?
  private var lastErrorMessage: String?

  static func storeDeepLink(_ urlString: String) {
    let lower = urlString.lowercased()
    if lower.hasPrefix("clash://") || lower.hasPrefix("mihomo://") {
      pendingDeepLink = urlString
    }
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = PomeloVpnPlugin()
    let methodChannel = FlutterMethodChannel(
      name: methodChannelName,
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(instance, channel: methodChannel)

    let eventChannel = FlutterEventChannel(
      name: eventChannelName,
      binaryMessenger: registrar.messenger()
    )
    eventChannel.setStreamHandler(instance)
  }

  override init() {
    super.init()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(vpnStatusDidChange(_:)),
      name: .NEVPNStatusDidChange,
      object: nil
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "prepareVpn":
      loadOrCreateManager { manager, error in
        if let error = error {
          result(FlutterError(code: "VPN_PREPARE_FAILED", message: error.localizedDescription, details: nil))
          return
        }
        result(manager != nil)
      }

    case "startVpn":
      let args = call.arguments as? [String: Any] ?? [:]
      let configPath = args["configPath"] as? String ?? ""
      let homeDir = args["homeDir"] as? String ?? ""
      let controllerAddress = args["controllerAddress"] as? String ?? "127.0.0.1:19090"
      let controllerSecret = args["controllerSecret"] as? String ?? ""
      let bypassLan = args["bypassLan"] as? Bool ?? true

      lastControllerAddress = controllerAddress
      lastControllerSecret = controllerSecret
      lastErrorMessage = nil

      loadOrCreateManager { [weak self] manager, error in
        guard let self = self, let manager = manager else {
          result(FlutterError(
            code: "VPN_START_FAILED",
            message: error?.localizedDescription ?? "无法加载 VPN 配置",
            details: nil
          ))
          return
        }

        let options: [String: NSObject] = [
          "configPath": configPath as NSString,
          "homeDir": homeDir as NSString,
          "controllerAddress": controllerAddress as NSString,
          "controllerSecret": controllerSecret as NSString,
          "bypassLan": NSNumber(value: bypassLan),
        ]

        do {
          try manager.connection.startVPNTunnel(options: options)
          result(self.buildStatePayload(for: manager.connection))
        } catch {
          self.lastErrorMessage = error.localizedDescription
          result(FlutterError(
            code: "VPN_START_FAILED",
            message: error.localizedDescription,
            details: nil
          ))
        }
      }

    case "stopVpn":
      manager?.connection.stopVPNTunnel()
      result(nil)

    case "getVpnState":
      loadOrCreateManager { [weak self] manager, _ in
        guard let self = self else { return }
        result(self.buildStatePayload(for: manager?.connection))
      }

    case "validateConfig":
      result(nil)

    case "getInstalledApps":
      result([])

    case "getSharedContainerDir":
      if let groupUrl = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupId) {
        result(groupUrl.path)
      } else {
        let docs = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first
        result(docs)
      }

    case "consumePendingDeepLink":
      let link = Self.pendingDeepLink
      Self.pendingDeepLink = nil
      result(link)

    case "pickLocalYamlFile":
      presentYamlDocumentPicker(result: result)

    case "isIgnoringBatteryOptimizations", "requestIgnoreBatteryOptimizations":
      result(true)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func presentYamlDocumentPicker(result: @escaping FlutterResult) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      guard let rootVC = Self.activeRootViewController() else {
        result(FlutterError(code: "NO_VIEW_CONTROLLER", message: "无法打开文件选择器", details: nil))
        return
      }
      self.pendingPickerResult = result
      var contentTypes: [UTType] = [.plainText, .data]
      if let yamlType = UTType(filenameExtension: "yaml") {
        contentTypes.insert(yamlType, at: 0)
      }
      let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: true)
      picker.delegate = self
      picker.allowsMultipleSelection = false
      rootVC.present(picker, animated: true)
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let callback = pendingPickerResult
    pendingPickerResult = nil
    guard let url = urls.first else {
      callback?(nil)
      return
    }
    let accessed = url.startAccessingSecurityScopedResource()
    defer {
      if accessed { url.stopAccessingSecurityScopedResource() }
    }
    do {
      let content = try String(contentsOf: url, encoding: .utf8)
      let name = url.deletingPathExtension().lastPathComponent
      callback?(["name": name.isEmpty ? "本地配置" : name, "content": content])
    } catch {
      callback?(FlutterError(code: "READ_YAML_FAILED", message: error.localizedDescription, details: nil))
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let callback = pendingPickerResult
    pendingPickerResult = nil
    callback?(nil)
  }

  private static func activeRootViewController() -> UIViewController? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }?
      .rootViewController
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    loadOrCreateManager { [weak self] manager, _ in
      guard let self = self else { return }
      events(self.buildStatePayload(for: manager?.connection))
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    return nil
  }

  @objc private func vpnStatusDidChange(_ notification: Notification) {
    let connection = (notification.object as? NEVPNConnection) ?? manager?.connection
    eventSink?(buildStatePayload(for: connection))
  }

  private func loadOrCreateManager(completion: @escaping (NETunnelProviderManager?, Error?) -> Void) {
    NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
      guard let self = self else { return }
      if let error = error {
        completion(nil, error)
        return
      }

      if let existing = managers?.first(where: {
        ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == Self.tunnelBundleId
      }) {
        self.manager = existing
        existing.isEnabled = true
        existing.saveToPreferences { saveError in
          completion(saveError == nil ? existing : nil, saveError)
        }
        return
      }

      let created = NETunnelProviderManager()
      created.localizedDescription = "Pomelo"
      let proto = NETunnelProviderProtocol()
      proto.providerBundleIdentifier = Self.tunnelBundleId
      proto.serverAddress = "Pomelo Local Mihomo"
      created.protocolConfiguration = proto
      created.isEnabled = true

      created.saveToPreferences { saveError in
        if let saveError = saveError {
          completion(nil, saveError)
          return
        }
        created.loadFromPreferences { loadError in
          self.manager = created
          completion(loadError == nil ? created : nil, loadError)
        }
      }
    }
  }

  private func buildStatePayload(for connection: NEVPNConnection?) -> [String: Any?] {
    let statusStr: String
    switch connection?.status {
    case .connecting, .reasserting:
      statusStr = "connecting"
    case .connected:
      statusStr = "connected"
    case .disconnecting:
      statusStr = "disconnecting"
    default:
      statusStr = lastErrorMessage != nil ? "error" : "disconnected"
    }

    let startedAtMs: Int64
    if let connectedDate = connection?.connectedDate, connection?.status == .connected {
      startedAtMs = Int64(connectedDate.timeIntervalSince1970 * 1000)
    } else {
      startedAtMs = 0
    }

    return [
      "status": statusStr,
      "startedAtMs": startedAtMs,
      "controllerAddress": lastControllerAddress,
      "controllerSecret": lastControllerSecret,
      "errorMessage": lastErrorMessage,
    ]
  }
}
