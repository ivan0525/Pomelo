//go:build android && cmfa

package core

import (
	"github.com/metacubex/mihomo/component/iface"
	"github.com/metacubex/mihomo/dns"
	"github.com/metacubex/mihomo/hub/route"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

func init() {
	// hub/route/patch_android.go defaults embedMode=true under android&&cmfa,
	// which disables PATCH /configs (mode switching) and POST /configs/geo.
	// Pomelo uses loopback-only Bearer-authenticated REST API, so keep them enabled.
	route.SetEmbedMode(false)

	// dns/patch_android.go leaves systemResolver empty unless populated;
	// seed reliable fallback DNS so subscriptions referencing `system` still work.
	dns.UpdateSystemDNS(defaultAndroidSystemDNS)
}

// NotifyNetworkChanged updates mihomo's system DNS list and flushes stale
// interface/DNS caches when Android switches underlying networks (e.g. Wi-Fi <-> 5G).
func NotifyNetworkChanged(dnsCsv string, resetConnections bool) {
	servers := parseSystemDNSServers(dnsCsv)

	dns.UpdateSystemDNS(servers)
	iface.FlushCache()
	dns.FlushCacheWithDefaultResolver()

	if resetConnections && IsRunning() {
		statistic.DefaultManager.Range(func(c statistic.Tracker) bool {
			_ = c.Close()
			return true
		})
	}
}
