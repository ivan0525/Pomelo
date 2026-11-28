//go:build android && cmfa

package core

import (
	"github.com/metacubex/mihomo/dns"
	"github.com/metacubex/mihomo/hub/route"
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
