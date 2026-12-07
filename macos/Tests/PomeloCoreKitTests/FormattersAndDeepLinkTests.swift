import Foundation
import Testing
@testable import PomeloCoreKit

@Suite("FormattersAndDeepLink")
struct FormattersAndDeepLinkTests {
    @Test("Formats bytes, speeds, durations, and shell commands")
    func formatters() {
        #expect(PomeloFormatters.formatBytes(512) == "512 B")
        #expect(PomeloFormatters.formatBytes(1536) == "1.5 KB")
        #expect(PomeloFormatters.formatSpeed(2048) == "2.0 KB/s")
        #expect(PomeloFormatters.formatDuration(3661) == "01:01:01")
        #expect(
            PomeloFormatters.shellExportCommand(mixedPort: 7890)
                == "export https_proxy=http://127.0.0.1:7890 http_proxy=http://127.0.0.1:7890 all_proxy=socks5://127.0.0.1:7890"
        )
    }

    @Test("Parses clash:// and mihomo:// deep links")
    func deepLinks() {
        let clashURL = URL(string: "clash://install-config?url=https%3A%2F%2Fexample.com%2Fsub.yaml&name=Work")!
        let parsedClash = SubscriptionService.parseDeepLink(clashURL)
        #expect(parsedClash?.subscriptionURL == "https://example.com/sub.yaml")
        #expect(parsedClash?.customName == "Work")

        let mihomoURL = URL(string: "mihomo://install-config?url=https%3A%2F%2Fexample.com%2Falt")!
        let parsedMihomo = SubscriptionService.parseDeepLink(mihomoURL)
        #expect(parsedMihomo?.subscriptionURL == "https://example.com/alt")
        #expect(parsedMihomo?.customName == nil)

        let httpsURL = URL(string: "https://example.com/sub.yaml")!
        #expect(SubscriptionService.parseDeepLink(httpsURL) == nil)
    }

    @Test("Resolves bilingual strings cleanly")
    func localization() {
        let zh = AppStrings(isEn: false)
        let en = AppStrings(isEn: true)
        #expect(zh.navConnect == "连接")
        #expect(en.navConnect == "Connect")
        #expect(zh.secAppearance != en.secAppearance)
    }
}
