//go:build darwin

package main

import (
	"reflect"
	"testing"
)

func TestParseNetworkServices(t *testing.T) {
	sample := `An asterisk (*) denotes that a network service is disabled.
Wi-Fi
Thunderbolt Bridge
*iPhone USB
Bluetooth PAN
USB 10/100/1000 LAN
`
	got := parseNetworkServices(sample)
	want := []string{"Wi-Fi", "Thunderbolt Bridge", "USB 10/100/1000 LAN"}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("parseNetworkServices = %v, want %v", got, want)
	}

	onlyPan := `An asterisk (*) denotes that a network service is disabled.
Bluetooth PAN
`
	gotFallback := parseNetworkServices(onlyPan)
	if !reflect.DeepEqual(gotFallback, []string{"Bluetooth PAN"}) {
		t.Fatalf("fallback parseNetworkServices = %v, want [Bluetooth PAN]", gotFallback)
	}
}

func TestParseProxyStateOutput(t *testing.T) {
	enabledRaw := `Enabled: Yes
Server: 127.0.0.1
Port: 7890
Authenticated Proxy Enabled: 0
`
	got := parseProxyStateOutput(enabledRaw)
	if !got.Enabled || got.Server != "127.0.0.1" || got.Port != "7890" {
		t.Fatalf("unexpected enabled state: %+v", got)
	}

	disabledRaw := `Enabled: No
Server: (null)
Port: 0
Authenticated Proxy Enabled: 0
`
	gotDisabled := parseProxyStateOutput(disabledRaw)
	if gotDisabled.Enabled || gotDisabled.Server != "" || gotDisabled.Port != "" {
		t.Fatalf("unexpected disabled state: %+v", gotDisabled)
	}
}

func TestParseBypassDomainsOutput(t *testing.T) {
	noneRaw := "There aren't any bypass domains set on Wi-Fi.\n"
	if got := parseBypassDomainsOutput(noneRaw); len(got) != 0 {
		t.Fatalf("expected empty slice, got %v", got)
	}

	someRaw := "localhost\n127.0.0.1\n*.local\n"
	want := []string{"localhost", "127.0.0.1", "*.local"}
	if got := parseBypassDomainsOutput(someRaw); !reflect.DeepEqual(got, want) {
		t.Fatalf("parseBypassDomainsOutput = %v, want %v", got, want)
	}
}

func TestBuildDarwinBypassDomains(t *testing.T) {
	defaults := buildDarwinBypassDomains("")
	if len(defaults) < 5 || defaults[0] != "localhost" {
		t.Fatalf("unexpected default domains: %v", defaults)
	}

	custom := buildDarwinBypassDomains("localhost;127.*;192.168.*;<local>;example.internal")
	want := []string{"localhost", "127.0.0.1", "192.168.0.0/16", "*.local", "example.internal"}
	if !reflect.DeepEqual(custom, want) {
		t.Fatalf("custom bypass = %v, want %v", custom, want)
	}
}

func TestSplitServerHostPort(t *testing.T) {
	host, port, err := splitServerHostPort("127.0.0.1:7890")
	if err != nil || host != "127.0.0.1" || port != "7890" {
		t.Fatalf("unexpected split: host=%q port=%q err=%v", host, port, err)
	}

	if _, _, err := splitServerHostPort(""); err == nil {
		t.Fatal("expected error for empty address")
	}
	if _, _, err := splitServerHostPort("127.0.0.1:99999"); err == nil {
		t.Fatal("expected error for out-of-range port")
	}
}

func TestIsLoopbackHostAndSanitizeCapturedProxyEntry(t *testing.T) {
	if !isLoopbackHost("127.0.0.1") || !isLoopbackHost("localhost") || !isLoopbackHost("::1") || !isLoopbackHost("[::1]") {
		t.Fatal("expected loopback hosts to return true")
	}
	if isLoopbackHost("10.0.0.2") || isLoopbackHost("proxy.corp.example") || isLoopbackHost("") {
		t.Fatal("expected non-loopback or empty hosts to return false")
	}

	stale := darwinProxyEntry{Enabled: true, Server: "127.0.0.1", Port: "7890"}
	if sanitized := sanitizeCapturedProxyEntry(stale); sanitized.Enabled || sanitized.Server != "" {
		t.Fatalf("expected stale loopback proxy to be cleared, got %+v", sanitized)
	}

	corp := darwinProxyEntry{Enabled: true, Server: "10.0.0.8", Port: "8080"}
	if sanitized := sanitizeCapturedProxyEntry(corp); sanitized != corp {
		t.Fatalf("expected non-loopback upstream proxy preserved, got %+v", sanitized)
	}
}

func TestParsePrivateDNSServers(t *testing.T) {
	sample := `DNS configuration

resolver #1
  nameserver[0] : 198.18.0.2
  nameserver[1] : 10.201.9.83
  nameserver[2] : 119.29.29.29
  if_index : 14 (en0)

resolver #2
  nameserver[0] : 10.201.9.83
  nameserver[1] : 192.168.10.1
  nameserver[2] : 127.0.0.1
  nameserver[3] : fe80::1%en0
`
	got := parsePrivateDNSServers(sample)
	want := []string{"10.201.9.83", "192.168.10.1"}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("parsePrivateDNSServers = %v, want %v", got, want)
	}
}
