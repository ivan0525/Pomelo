//go:build !(android && cmfa)

package core

import (
	"github.com/metacubex/mihomo/component/iface"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

// NotifyNetworkChanged flushes interface and DNS caches when the underlying
// OS network changes, optionally closing stale active connections.
func NotifyNetworkChanged(dnsCsv string, resetConnections bool) {
	iface.FlushCache()
	resolver.ClearCache()
	resolver.ResetConnection()

	if resetConnections && IsRunning() {
		statistic.DefaultManager.Range(func(c statistic.Tracker) bool {
			_ = c.Close()
			return true
		})
	}
}
