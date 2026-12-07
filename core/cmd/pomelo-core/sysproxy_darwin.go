//go:build darwin

package main

import (
	"bytes"
	"fmt"
	"net"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"sync"
)

// DefaultBypassList keeps cross-platform token compatibility with tests and Windows defaults.
const DefaultBypassList = "localhost;127.*;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;172.21.*;172.22.*;172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;172.28.*;172.29.*;172.30.*;172.31.*;192.168.*;<local>"

const networksetupBin = "/usr/sbin/networksetup"

type darwinProxyEntry struct {
	Enabled bool
	Server  string
	Port    string
}

type darwinServiceSnapshot struct {
	Service       string
	Web           darwinProxyEntry
	SecureWeb     darwinProxyEntry
	Socks         darwinProxyEntry
	BypassDomains []string
}

// SysProxySnapshot captures prior macOS networksetup proxy values so they can be restored cleanly.
type SysProxySnapshot struct {
	Services []darwinServiceSnapshot
}

func isElevated() bool {
	return os.Geteuid() == 0
}

func isPrivateLANIP(ip net.IP) bool {
	ip4 := ip.To4()
	if ip4 == nil {
		return false
	}
	// RFC1918: 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16
	if ip4[0] == 10 {
		return true
	}
	if ip4[0] == 172 && ip4[1] >= 16 && ip4[1] <= 31 {
		return true
	}
	if ip4[0] == 192 && ip4[1] == 168 {
		return true
	}
	return false
}

func parsePrivateDNSServers(scutilOutput string) []string {
	seen := make(map[string]struct{})
	var servers []string
	for _, rawLine := range strings.Split(scutilOutput, "\n") {
		line := strings.TrimSpace(rawLine)
		if !strings.HasPrefix(strings.ToLower(line), "nameserver[") {
			continue
		}
		colonIdx := strings.IndexByte(line, ':')
		if colonIdx < 0 || colonIdx+1 >= len(line) {
			continue
		}
		candidate := strings.TrimSpace(line[colonIdx+1:])
		if pct := strings.IndexByte(candidate, '%'); pct >= 0 {
			candidate = candidate[:pct]
		}
		ip := net.ParseIP(candidate)
		if ip == nil || !isPrivateLANIP(ip) {
			continue
		}
		ipStr := ip.String()
		if _, ok := seen[ipStr]; ok {
			continue
		}
		seen[ipStr] = struct{}{}
		servers = append(servers, ipStr)
	}
	return servers
}

func discoverPrivateDNSServers() []string {
	out, err := exec.Command("/usr/sbin/scutil", "--dns").Output()
	if err != nil {
		return nil
	}
	return parsePrivateDNSServers(string(out))
}

func runNetworksetup(args ...string) (string, error) {
	cmd := exec.Command(networksetupBin, args...)
	var out bytes.Buffer
	var stderr bytes.Buffer
	cmd.Stdout = &out
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		msg := strings.TrimSpace(stderr.String())
		if msg == "" {
			msg = err.Error()
		}
		return "", fmt.Errorf("networksetup %s: %s", strings.Join(args, " "), msg)
	}
	return out.String(), nil
}

func parseNetworkServices(raw string) []string {
	lines := strings.Split(raw, "\n")
	var all []string
	for idx, rawLine := range lines {
		line := strings.TrimSpace(rawLine)
		if line == "" {
			continue
		}
		if idx == 0 && strings.Contains(strings.ToLower(line), "asterisk") {
			continue
		}
		if strings.HasPrefix(line, "*") {
			continue
		}
		all = append(all, line)
	}
	if len(all) == 0 {
		return nil
	}
	var preferred []string
	for _, svc := range all {
		lower := strings.ToLower(svc)
		if strings.Contains(lower, "bluetooth pan") || strings.Contains(lower, "iphone usb") {
			continue
		}
		preferred = append(preferred, svc)
	}
	if len(preferred) > 0 {
		return preferred
	}
	return all
}

func parseProxyStateOutput(raw string) darwinProxyEntry {
	var entry darwinProxyEntry
	for _, rawLine := range strings.Split(raw, "\n") {
		line := strings.TrimSpace(rawLine)
		if line == "" {
			continue
		}
		colon := strings.IndexByte(line, ':')
		if colon < 0 {
			continue
		}
		key := strings.ToLower(strings.TrimSpace(line[:colon]))
		val := strings.TrimSpace(line[colon+1:])
		switch key {
		case "enabled":
			entry.Enabled = strings.EqualFold(val, "yes") || strings.EqualFold(val, "true") || val == "1"
		case "server":
			if val != "(null)" {
				entry.Server = val
			}
		case "port":
			if val != "0" && val != "(null)" {
				entry.Port = val
			}
		}
	}
	return entry
}

func parseBypassDomainsOutput(raw string) []string {
	var domains []string
	for _, rawLine := range strings.Split(raw, "\n") {
		line := strings.TrimSpace(rawLine)
		if line == "" {
			continue
		}
		if strings.Contains(strings.ToLower(line), "aren't any bypass domains") ||
			strings.Contains(strings.ToLower(line), "there aren't any bypass domains") {
			return nil
		}
		domains = append(domains, line)
	}
	return domains
}

func buildDarwinBypassDomains(bypass string) []string {
	trimmed := strings.TrimSpace(bypass)
	if trimmed == "" || trimmed == DefaultBypassList {
		return []string{
			"localhost",
			"127.0.0.1",
			"*.local",
			"169.254/16",
			"10.0.0.0/8",
			"172.16.0.0/12",
			"192.168.0.0/16",
			"::1",
			"fc00::/7",
			"fe80::/10",
			"timestamp.apple.com",
		}
	}
	parts := strings.FieldsFunc(trimmed, func(r rune) bool {
		return r == ';' || r == ',' || r == '\n'
	})
	seen := make(map[string]struct{})
	var out []string
	for _, p := range parts {
		token := strings.TrimSpace(p)
		if token == "" {
			continue
		}
		switch token {
		case "<local>":
			token = "*.local"
		case "127.*":
			token = "127.0.0.1"
		case "10.*":
			token = "10.0.0.0/8"
		case "192.168.*":
			token = "192.168.0.0/16"
		}
		if _, ok := seen[token]; ok {
			continue
		}
		seen[token] = struct{}{}
		out = append(out, token)
	}
	if len(out) == 0 {
		return []string{"localhost", "127.0.0.1", "*.local"}
	}
	return out
}

func splitServerHostPort(server string) (string, string, error) {
	trimmed := strings.TrimSpace(server)
	if trimmed == "" {
		return "", "", fmt.Errorf("system proxy server address must not be empty")
	}
	host, portStr, err := net.SplitHostPort(trimmed)
	if err != nil {
		return "", "", fmt.Errorf("invalid proxy address %q: %w", trimmed, err)
	}
	port, err := strconv.Atoi(portStr)
	if err != nil || port < 1 || port > 65535 {
		return "", "", fmt.Errorf("invalid proxy port %q", portStr)
	}
	return host, portStr, nil
}

func listActiveNetworkServices() ([]string, error) {
	raw, err := runNetworksetup("-listallnetworkservices")
	if err != nil {
		return nil, err
	}
	services := parseNetworkServices(raw)
	if len(services) == 0 {
		return nil, fmt.Errorf("no enabled macOS network services found")
	}
	return services, nil
}

func isLoopbackHost(host string) bool {
	trimmed := strings.ToLower(strings.TrimSpace(host))
	if trimmed == "" {
		return false
	}
	trimmed = strings.TrimPrefix(trimmed, "[")
	trimmed = strings.TrimSuffix(trimmed, "]")
	return trimmed == "localhost" || trimmed == "::1" || strings.HasPrefix(trimmed, "127.")
}

func sanitizeCapturedProxyEntry(entry darwinProxyEntry) darwinProxyEntry {
	if !entry.Enabled {
		return entry
	}
	if isLoopbackHost(entry.Server) {
		// Never capture an active loopback proxy (likely left behind by a previous
		// proxy session) as the baseline to restore on disconnect.
		return darwinProxyEntry{}
	}
	return entry
}

func captureServiceSnapshot(svc string) darwinServiceSnapshot {
	snap := darwinServiceSnapshot{Service: svc}
	if out, err := runNetworksetup("-getwebproxy", svc); err == nil {
		snap.Web = sanitizeCapturedProxyEntry(parseProxyStateOutput(out))
	}
	if out, err := runNetworksetup("-getsecurewebproxy", svc); err == nil {
		snap.SecureWeb = sanitizeCapturedProxyEntry(parseProxyStateOutput(out))
	}
	if out, err := runNetworksetup("-getsocksfirewallproxy", svc); err == nil {
		snap.Socks = sanitizeCapturedProxyEntry(parseProxyStateOutput(out))
	}
	if out, err := runNetworksetup("-getproxybypassdomains", svc); err == nil {
		snap.BypassDomains = parseBypassDomainsOutput(out)
	}
	return snap
}

func enableSystemProxy(server, bypass string) (*SysProxySnapshot, error) {
	host, port, err := splitServerHostPort(server)
	if err != nil {
		return nil, err
	}
	services, err := listActiveNetworkServices()
	if err != nil {
		return nil, err
	}

	bypassDomains := buildDarwinBypassDomains(bypass)
	snaps := make([]darwinServiceSnapshot, len(services))
	var wg sync.WaitGroup
	var errMu sync.Mutex
	var firstErr error

	setErr := func(e error) {
		if e == nil {
			return
		}
		errMu.Lock()
		if firstErr == nil {
			firstErr = e
		}
		errMu.Unlock()
	}

	for i, svc := range services {
		wg.Add(1)
		go func(idx int, service string) {
			defer wg.Done()
			snaps[idx] = captureServiceSnapshot(service)

			if _, err := runNetworksetup("-setwebproxy", service, host, port); err != nil {
				setErr(err)
				return
			}
			if _, err := runNetworksetup("-setwebproxystate", service, "on"); err != nil {
				setErr(err)
				return
			}
			if _, err := runNetworksetup("-setsecurewebproxy", service, host, port); err != nil {
				setErr(err)
				return
			}
			if _, err := runNetworksetup("-setsecurewebproxystate", service, "on"); err != nil {
				setErr(err)
				return
			}
			if _, err := runNetworksetup("-setsocksfirewallproxy", service, host, port); err != nil {
				setErr(err)
				return
			}
			if _, err := runNetworksetup("-setsocksfirewallproxystate", service, "on"); err != nil {
				setErr(err)
				return
			}
			bypassArgs := append([]string{"-setproxybypassdomains", service}, bypassDomains...)
			if _, err := runNetworksetup(bypassArgs...); err != nil {
				setErr(err)
			}
		}(i, svc)
	}
	wg.Wait()

	if firstErr != nil {
		return nil, firstErr
	}
	return &SysProxySnapshot{Services: snaps}, nil
}

func restoreProxyEntry(setCmd, stateCmd, svc string, entry darwinProxyEntry) error {
	if !entry.Enabled {
		_, err := runNetworksetup(stateCmd, svc, "off")
		return err
	}
	if entry.Server != "" && entry.Port != "" {
		if _, err := runNetworksetup(setCmd, svc, entry.Server, entry.Port); err != nil {
			return err
		}
	}
	_, err := runNetworksetup(stateCmd, svc, "on")
	return err
}

func disableSystemProxy(prev *SysProxySnapshot) error {
	var wg sync.WaitGroup
	var errMu sync.Mutex
	var firstErr error
	recordErr := func(e error) {
		if e == nil {
			return
		}
		errMu.Lock()
		if firstErr == nil {
			firstErr = e
		}
		errMu.Unlock()
	}

	if prev == nil || len(prev.Services) == 0 {
		services, err := listActiveNetworkServices()
		if err != nil {
			return err
		}
		for _, svc := range services {
			wg.Add(1)
			go func(service string) {
				defer wg.Done()
				for _, stateCmd := range []string{"-setwebproxystate", "-setsecurewebproxystate", "-setsocksfirewallproxystate"} {
					if _, err := runNetworksetup(stateCmd, service, "off"); err != nil {
						recordErr(err)
					}
				}
			}(svc)
		}
		wg.Wait()
		return firstErr
	}

	for _, svcSnap := range prev.Services {
		wg.Add(1)
		go func(snap darwinServiceSnapshot) {
			defer wg.Done()
			recordErr(restoreProxyEntry("-setwebproxy", "-setwebproxystate", snap.Service, snap.Web))
			recordErr(restoreProxyEntry("-setsecurewebproxy", "-setsecurewebproxystate", snap.Service, snap.SecureWeb))
			recordErr(restoreProxyEntry("-setsocksfirewallproxy", "-setsocksfirewallproxystate", snap.Service, snap.Socks))
			var bypassArgs []string
			if len(snap.BypassDomains) > 0 {
				bypassArgs = append([]string{"-setproxybypassdomains", snap.Service}, snap.BypassDomains...)
			} else {
				bypassArgs = []string{"-setproxybypassdomains", snap.Service, "Empty"}
			}
			if _, err := runNetworksetup(bypassArgs...); err != nil {
				recordErr(err)
			}
		}(svcSnap)
	}
	wg.Wait()
	return firstErr
}

func clearLoopbackSystemProxy() error {
	services, err := listActiveNetworkServices()
	if err != nil {
		return err
	}
	var wg sync.WaitGroup
	var errMu sync.Mutex
	var firstErr error
	recordErr := func(e error) {
		if e == nil {
			return
		}
		errMu.Lock()
		if firstErr == nil {
			firstErr = e
		}
		errMu.Unlock()
	}

	for _, svc := range services {
		wg.Add(1)
		go func(service string) {
			defer wg.Done()
			if out, err := runNetworksetup("-getwebproxy", service); err == nil {
				e := parseProxyStateOutput(out)
				if e.Enabled && isLoopbackHost(e.Server) {
					_, err := runNetworksetup("-setwebproxystate", service, "off")
					recordErr(err)
				}
			}
			if out, err := runNetworksetup("-getsecurewebproxy", service); err == nil {
				e := parseProxyStateOutput(out)
				if e.Enabled && isLoopbackHost(e.Server) {
					_, err := runNetworksetup("-setsecurewebproxystate", service, "off")
					recordErr(err)
				}
			}
			if out, err := runNetworksetup("-getsocksfirewallproxy", service); err == nil {
				e := parseProxyStateOutput(out)
				if e.Enabled && isLoopbackHost(e.Server) {
					_, err := runNetworksetup("-setsocksfirewallproxystate", service, "off")
					recordErr(err)
				}
			}
		}(svc)
	}
	wg.Wait()
	return firstErr
}
