//go:build android && cmfa

package core

import (
	"strings"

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
	dns.UpdateSystemDNS([]string{"223.5.5.5", "119.29.29.29"})
}

// NotifyNetworkChanged updates mihomo's system DNS list and flushes stale
// interface/DNS caches when Android switches underlying networks (e.g. Wi-Fi <-> 5G).
func NotifyNetworkChanged(dnsCsv string, resetConnections bool) {
	parts := strings.Split(dnsCsv, ",")
	servers := make([]string, 0, len(parts))
	for _, part := range parts {
		trimmed := strings.TrimSpace(part)
		if trimmed != "" {
			servers = append(servers, trimmed)
		}
	}
	if len(servers) == 0 {
		servers = []string{"223.5.5.5", "119.29.29.29"}
	}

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
