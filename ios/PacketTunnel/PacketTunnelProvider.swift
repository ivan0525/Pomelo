import Foundation
import NetworkExtension
#if canImport(MihomoCore)
import MihomoCore
#endif

/// Network Extension entry point running inside its own isolated process (~50MB jetsam limit).
/// Add a "Network Extension (Packet Tunnel)" target in Xcode with bundle ID
/// `com.pomelo.pomelo.PacketTunnel`, link `ios/Frameworks/MihomoCore.xcframework`,
/// and enable App Group `group.com.pomelo.pomelo` on both Runner and PacketTunnel targets.
class PacketTunnelProvider: NEPacketTunnelProvider {
  private static let appGroupId = "group.com.pomelo.pomelo"
  /// 38MB soft Go memory ceiling to stay comfortably below iOS's ~50MB NetworkExtension limit.
  private static let memoryLimitBytes: Int64 = 38 * 1024 * 1024

  override func startTunnel(
    options: [String: NSObject]?,
    completionHandler: @escaping (Error?) -> Void
  ) {
    let configPath = options?["configPath"] as? String ?? ""
    let homeDir = options?["homeDir"] as? String ?? sharedContainerPath()
    let controllerAddress = options?["controllerAddress"] as? String ?? "127.0.0.1:19090"
    let controllerSecret = options?["controllerSecret"] as? String ?? ""
    let bypassLan = (options?["bypassLan"] as? NSNumber)?.boolValue ?? true

    let settings = buildNetworkSettings(bypassLan: bypassLan)
    setTunnelNetworkSettings(settings) { [weak self] error in
      if let error = error {
        completionHandler(error)
        return
      }
      guard let self = self else {
        completionHandler(nil)
        return
      }

      #if canImport(MihomoCore)
      PomeloApplyMemoryLimits(Self.memoryLimitBytes, 30)
      let utunFd = self.resolveTunnelFileDescriptor()
      var startErr: NSError?
      PomeloStart(homeDir, configPath, controllerAddress, controllerSecret, utunFd, &startErr)
      if let startErr = startErr {
        completionHandler(startErr)
        return
      }
      completionHandler(nil)
      #else
      let err = NSError(
        domain: "com.pomelo.pomelo.PacketTunnel",
        code: -1,
        userInfo: [
          NSLocalizedDescriptionKey:
            "MihomoCore.xcframework 未链接，请先运行 core/scripts/build_ios.sh 并在 Xcode 中链接到 PacketTunnel Target"
        ]
      )
      completionHandler(err)
      #endif
    }
  }

  override func stopTunnel(
    with reason: NEProviderStopReason,
    completionHandler: @escaping () -> Void
  ) {
    #if canImport(MihomoCore)
    var stopErr: NSError?
    PomeloStop(&stopErr)
    PomeloForceGC()
    #endif
    completionHandler()
  }

  private func sharedContainerPath() -> String {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupId)?
      .path ?? NSTemporaryDirectory()
  }

  private func buildNetworkSettings(bypassLan: Bool) -> NEPacketTunnelNetworkSettings {
    let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
    settings.mtu = 9000

    let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.255.252"])
    ipv4.includedRoutes = [NEIPv4Route.default()]
    if bypassLan {
      ipv4.excludedRoutes = [
        NEIPv4Route(destinationAddress: "10.0.0.0", subnetMask: "255.0.0.0"),
        NEIPv4Route(destinationAddress: "172.16.0.0", subnetMask: "255.240.0.0"),
        NEIPv4Route(destinationAddress: "192.168.0.0", subnetMask: "255.255.0.0"),
        NEIPv4Route(destinationAddress: "169.254.0.0", subnetMask: "255.255.0.0"),
      ]
    }
    settings.ipv4Settings = ipv4

    let ipv6 = NEIPv6Settings(
      addresses: ["fdfe:dcba:9876::1"],
      networkPrefixLengths: [126]
    )
    ipv6.includedRoutes = [NEIPv6Route.default()]
    if bypassLan {
      ipv6.excludedRoutes = [
        NEIPv6Route(destinationAddress: "fe80::", networkPrefixLength: 10),
      ]
    }
    settings.ipv6Settings = ipv6

    let dns = NEDNSSettings(servers: ["198.18.0.2", "fdfe:dcba:9876::2"])
    dns.matchDomains = [""]
    settings.dnsSettings = dns

    return settings
  }

  /// Resolves the underlying utun file descriptor managed by NEPacketTunnelFlow.
  private func resolveTunnelFileDescriptor() -> Int {
    if let fd = packetFlow.value(forKeyPath: "socket.fileDescriptor") as? Int32, fd > 0 {
      return Int(fd)
    }
    // Fallback scan for utun control socket fd
    var buf = [CChar](repeating: 0, count: Int(IFNAMSIZ))
    for fd: Int32 in 0..<1024 {
      var len = socklen_t(buf.count)
      if getsockopt(fd, 2 /* SYSPROTO_CONTROL */, 2 /* UTUN_OPT_IFNAME */, &buf, &len) == 0 {
        return Int(fd)
      }
    }
    return 0
  }
}
