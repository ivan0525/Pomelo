package core

import (
	"net"
	"net/netip"
	"strings"
)

var defaultAndroidSystemDNS = []string{"223.5.5.5:53", "119.29.29.29:53"}

func parseSystemDNSServers(dnsCsv string) []string {
	parts := strings.Split(dnsCsv, ",")
	servers := make([]string, 0, len(parts))
	seen := make(map[string]struct{}, len(parts))
	for _, part := range parts {
		trimmed := strings.TrimSpace(part)
		if trimmed == "" {
			continue
		}
		normalized := normalizeSystemDNSServer(trimmed)
		if normalized == "" {
			continue
		}
		if _, dup := seen[normalized]; dup {
			continue
		}
		seen[normalized] = struct{}{}
		servers = append(servers, normalized)
	}
	if len(servers) == 0 {
		out := make([]string, len(defaultAndroidSystemDNS))
		copy(out, defaultAndroidSystemDNS)
		return out
	}
	return servers
}

func normalizeSystemDNSServer(raw string) string {
	if addr, err := netip.ParseAddr(raw); err == nil {
		return net.JoinHostPort(addr.Unmap().String(), "53")
	}
	host, port, err := net.SplitHostPort(raw)
	if err != nil || host == "" || port == "" {
		return ""
	}
	if addr, err := netip.ParseAddr(host); err == nil {
		return net.JoinHostPort(addr.Unmap().String(), port)
	}
	return net.JoinHostPort(host, port)
}
