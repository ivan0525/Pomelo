package main

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	P "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/rules/provider"
	"github.com/pomelo/core"
	"go.yaml.in/yaml/v3"
)

func TestInspectRawSubscriptionClashYAML(t *testing.T) {
	raw := "\uFEFF" + `mixed-port: 7890
proxies:
  - name: "Tokyo-01"
    type: vless
    server: jp.example.com
    port: 443
    uuid: 11111111-1111-1111-1111-111111111111
    udp: true
  - name: "SG-02"
    type: ss
    server: sg.example.com
    port: 8388
    cipher: aes-128-gcm
    password: secret
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - Auto
      - Tokyo-01
  - name: "Auto"
    type: url-test
    include-all: true
    filter: "SG|Tokyo"
rules:
  - MATCH,Proxy
`
	res := inspectRawSubscription(raw, true)
	if !res.Valid {
		t.Fatalf("expected valid config, got error: %s", res.Error)
	}
	if res.NodeCount != 2 || res.GroupCount != 2 {
		t.Fatalf("unexpected counts: nodes=%d groups=%d", res.NodeCount, res.GroupCount)
	}
	if res.ConvertedYaml != "" {
		t.Fatalf("did not expect ConvertedYaml for native Clash YAML")
	}
	autoGroup, ok := res.Proxies["Auto"]
	if !ok || autoGroup.Type != "URLTest" || len(autoGroup.All) != 2 {
		t.Fatalf("unexpected Auto group: %+v", autoGroup)
	}
	if _, ok := res.Proxies["DIRECT"]; !ok {
		t.Fatalf("expected DIRECT node")
	}
}

func TestInspectRawSubscriptionShareLinksAndBase64(t *testing.T) {
	ssLink := "ss://YWVzLTEyOC1nY206cGFzc3dvcmQ=@1.2.3.4:8388#HK-SS"
	b64 := base64.StdEncoding.EncodeToString([]byte(ssLink + "\n"))

	res := inspectRawSubscription(b64, false)
	if !res.Valid {
		t.Fatalf("expected base64 share link to convert cleanly, error: %s", res.Error)
	}
	if res.NodeCount != 1 {
		t.Fatalf("expected 1 node, got %d", res.NodeCount)
	}
	if res.GroupCount != 0 || len(res.GroupOrder) != 0 {
		t.Fatalf("expected groupless preview for bare share links, got groupCount=%d groupOrder=%v", res.GroupCount, res.GroupOrder)
	}
	if res.ConvertedYaml == "" || !strings.Contains(res.ConvertedYaml, "HK-SS") {
		t.Fatalf("expected converted YAML containing HK-SS, got: %s", res.ConvertedYaml)
	}

	invalid := inspectRawSubscription("not a yaml or share link ::: [", true)
	if invalid.Valid {
		t.Fatalf("expected invalid input to fail")
	}
}

func TestBuildRuntimeYAMLSystemProxyAndTunAndCoreValidate(t *testing.T) {
	raw := `mixed-port: 9999
port: 7890
external-ui: /tmp/ui
proxies:
  - name: "Tokyo-01"
    type: ss
    server: 1.2.3.4
    port: 443
    cipher: aes-128-gcm
    password: pass
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - Tokyo-01
rules:
  - DOMAIN-SUFFIX,google.com,Proxy
  - MATCH,Proxy
`

	sysOpts := runtimeBuildOptions{
		ControllerAddress: "127.0.0.1:19090",
		ControllerSecret:  "secret-token",
		Mode:              "rule",
		Ipv6Enabled:       false,
		UnifiedDelay:      true,
		MixedPort:         7890,
		GeoAutoUpdate:     true,
		DesktopTunMode:    true,
		TunEnabled:        false,
		SnifferEnabled:    true,
		DnsEnhancedMode:   "fake-ip",
		BypassLan:         true,
		BypassCn:          true,
	}

	outSys, err := buildRuntimeYAML(raw, sysOpts, true)
	if err != nil {
		t.Fatalf("buildRuntimeYAML sysproxy error: %v", err)
	}
	var parsedSys map[string]any
	if err := yaml.Unmarshal([]byte(outSys), &parsedSys); err != nil {
		t.Fatalf("unmarshal generated yaml: %v", err)
	}
	if _, exists := parsedSys["port"]; exists {
		t.Fatalf("expected deprecated port key to be removed")
	}
	if _, exists := parsedSys["external-ui"]; exists {
		t.Fatalf("expected external-ui key to be removed")
	}
	if parsedSys["external-controller"] != "127.0.0.1:19090" {
		t.Fatalf("unexpected external-controller: %v", parsedSys["external-controller"])
	}
	tunMap, _ := parsedSys["tun"].(map[string]any)
	if asBool(tunMap["enable"]) {
		t.Fatalf("expected tun.enable=false in sysproxy mode")
	}
	rulesList, _ := parsedSys["rules"].([]any)
	if len(rulesList) < 6 {
		t.Fatalf("expected LAN and CN rules injected, got %v", rulesList)
	}

	// Verify TUN mode and real mihomo config.Parse validation
	tunOpts := sysOpts
	tunOpts.TunEnabled = true
	tunOpts.DnsEnhancedMode = "redir-host"
	tunOpts.Ipv6Enabled = true
	outTun, err := buildRuntimeYAML(raw, tunOpts, true)
	if err != nil {
		t.Fatalf("buildRuntimeYAML tun error: %v", err)
	}

	var parsedTun map[string]any
	if err := yaml.Unmarshal([]byte(outTun), &parsedTun); err != nil {
		t.Fatalf("unmarshal tun yaml: %v", err)
	}
	tunEnabledMap, _ := parsedTun["tun"].(map[string]any)
	if !asBool(tunEnabledMap["enable"]) || tunEnabledMap["stack"] != "mixed" || !asBool(tunEnabledMap["auto-route"]) {
		t.Fatalf("unexpected desktop tun config: %+v", tunEnabledMap)
	}

	dir := t.TempDir()
	// Seed offline geo databases when running inside the repo so ValidateConfig never needs network access.
	for _, pair := range [][2]string{
		{"../../../assets/geo/geoip.metadb", "geoip.metadb"},
		{"../../../assets/geo/geosite.dat", "GeoSite.dat"},
	} {
		if b, err := os.ReadFile(pair[0]); err == nil {
			_ = os.WriteFile(filepath.Join(dir, pair[1]), b, 0o600)
		}
	}
	runtimePath := filepath.Join(dir, "runtime.yaml")
	if err := os.WriteFile(runtimePath, []byte(outSys), 0o600); err != nil {
		t.Fatalf("write runtime yaml: %v", err)
	}
	if errMsg := core.ValidateConfig(dir, runtimePath); errMsg != "" {
		t.Fatalf("mihomo ValidateConfig rejected generated runtime.yaml: %s", errMsg)
	}
	if _, err := os.Stat(filepath.Join(dir, "cache.db")); err == nil {
		t.Fatal("ValidateConfig created cache.db")
	} else if !os.IsNotExist(err) {
		t.Fatalf("stat cache.db: %v", err)
	}
}

func TestVlessRealityWithoutTLSOrGroupsNormalizesAndValidates(t *testing.T) {
	testPubKey := base64.RawURLEncoding.EncodeToString([]byte(strings.Repeat("P", 32)))

	// 1. VLESS REALITY share link without explicit security=reality
	link := "vless://11111111-1111-1111-1111-111111111111@1.2.3.4:443?type=tcp&pbk=" + testPubKey + "&sid=abcd1234&sni=www.example.com#Freedom"
	res := inspectRawSubscription(link, false)
	if !res.Valid {
		t.Fatalf("expected share link inspect to succeed, error=%s", res.Error)
	}
	if res.GroupCount != 0 || len(res.GroupOrder) != 0 {
		t.Fatalf("expected groupless inspect result, got groupCount=%d groupOrder=%v", res.GroupCount, res.GroupOrder)
	}
	var converted map[string]any
	if err := yaml.Unmarshal([]byte(res.ConvertedYaml), &converted); err != nil {
		t.Fatalf("unmarshal converted yaml: %v", err)
	}
	proxies, _ := converted["proxies"].([]any)
	if len(proxies) != 1 {
		t.Fatalf("expected 1 proxy, got %d", len(proxies))
	}
	px, _ := proxies[0].(map[string]any)
	if !asBool(px["tls"]) {
		t.Fatalf("expected tls=true to be inferred for REALITY node, got %+v", px)
	}
	if asString(px["client-fingerprint"]) == "" {
		t.Fatalf("expected default client-fingerprint for REALITY node")
	}

	// 2. Bare Clash YAML with single VLESS REALITY node (string port, tls omitted, no groups, no rules)
	bareYAML := `proxies:
  - name: FreedomNode
    type: vless
    server: 1.2.3.4
    port: "443"
    uuid: 11111111-1111-1111-1111-111111111111
    network: tcp
    udp: true
    reality-opts:
      public-key: ` + testPubKey + `
      short-id: abcd1234
`
	opts := runtimeBuildOptions{
		ControllerAddress: "127.0.0.1:19091",
		ControllerSecret:  "secret",
		Mode:              "rule",
		MixedPort:         7890,
		DesktopTunMode:    true,
		TunEnabled:        false,
		SnifferEnabled:    true,
		DnsEnhancedMode:   "fake-ip",
		BypassLan:         true,
		BypassCn:          true,
	}
	outYAML, err := buildRuntimeYAML(bareYAML, opts, false)
	if err != nil {
		t.Fatalf("buildRuntimeYAML failed for bare VLESS REALITY YAML: %v", err)
	}

	var parsed map[string]any
	if err := yaml.Unmarshal([]byte(outYAML), &parsed); err != nil {
		t.Fatalf("unmarshal runtime yaml: %v", err)
	}
	if groups, _ := parsed["proxy-groups"].([]any); len(groups) == 0 {
		t.Fatalf("expected synthesized proxy-groups, got empty")
	}
	if rules, _ := parsed["rules"].([]any); len(rules) == 0 {
		t.Fatalf("expected synthesized rules, got empty")
	}

	dir := t.TempDir()
	for _, pair := range [][2]string{
		{"../../../assets/geo/geoip.metadb", "geoip.metadb"},
		{"../../../assets/geo/geosite.dat", "GeoSite.dat"},
	} {
		if b, err := os.ReadFile(pair[0]); err == nil {
			_ = os.WriteFile(filepath.Join(dir, pair[1]), b, 0o600)
		}
	}
	runtimePath := filepath.Join(dir, "runtime.yaml")
	if err := os.WriteFile(runtimePath, []byte(outYAML), 0o600); err != nil {
		t.Fatalf("write runtime yaml: %v", err)
	}
	if errMsg := core.ValidateConfig(dir, runtimePath); errMsg != "" {
		t.Fatalf("mihomo ValidateConfig rejected bare VLESS REALITY runtime.yaml: %s", errMsg)
	}
}

func TestTunCorporateIntranetDNSAndBypassRules(t *testing.T) {
	raw := `mixed-port: 7890
dns:
  enable: true
  nameserver:
    - https://dns.alidns.com/dns-query
    - https://doh.pub/dns-query
  fallback:
    - https://1.1.1.1/dns-query
proxies:
  - name: SG
    type: ss
    server: 1.2.3.4
    port: 443
    cipher: aes-128-gcm
    password: pass
proxy-groups:
  - name: Proxy
    type: select
    proxies:
      - SG
rules:
  - MATCH,Proxy
`
	opts := runtimeBuildOptions{
		ControllerAddress: "127.0.0.1:19092",
		ControllerSecret:  "secret",
		Mode:              "rule",
		MixedPort:         7890,
		DesktopTunMode:    true,
		TunEnabled:        true,
		SnifferEnabled:    true,
		DnsEnhancedMode:   "fake-ip",
		BypassLan:         true,
		BypassCn:          true,
		PrivateDNSServers: []string{"10.201.9.83"},
	}

	outYAML, err := buildRuntimeYAML(raw, opts, true)
	if err != nil {
		t.Fatalf("buildRuntimeYAML failed: %v", err)
	}

	var parsed map[string]any
	if err := yaml.Unmarshal([]byte(outYAML), &parsed); err != nil {
		t.Fatalf("unmarshal runtime yaml: %v", err)
	}

	dnsMap, _ := parsed["dns"].(map[string]any)
	nsList, _ := dnsMap["nameserver"].([]any)
	if len(nsList) == 0 || asString(nsList[0]) != "10.201.9.83" {
		t.Fatalf("expected private LAN DNS 10.201.9.83 prepended to dns.nameserver, got %v", nsList)
	}
	directList, _ := dnsMap["direct-nameserver"].([]any)
	if len(directList) == 0 || asString(directList[0]) != "10.201.9.83" {
		t.Fatalf("expected private LAN DNS in dns.direct-nameserver, got %v", directList)
	}

	tunMap, _ := parsed["tun"].(map[string]any)
	excluded, _ := tunMap["route-exclude-address"].([]any)
	hasTenNet := false
	for _, item := range excluded {
		if asString(item) == "10.0.0.0/8" {
			hasTenNet = true
			break
		}
	}
	if !hasTenNet {
		t.Fatalf("expected 10.0.0.0/8 in tun.route-exclude-address, got %v", excluded)
	}

	rulesList, _ := parsed["rules"].([]any)
	geoLanIdx := -1
	matchIdx := -1
	for idx, r := range rulesList {
		s := asString(r)
		if s == "GEOIP,LAN,DIRECT" {
			geoLanIdx = idx
		}
		if strings.HasPrefix(s, "MATCH,") {
			matchIdx = idx
		}
	}
	if geoLanIdx < 0 || matchIdx < 0 || geoLanIdx >= matchIdx {
		t.Fatalf("expected GEOIP,LAN,DIRECT before MATCH, got %v", rulesList)
	}

	dir := t.TempDir()
	for _, pair := range [][2]string{
		{"../../../assets/geo/geoip.metadb", "geoip.metadb"},
		{"../../../assets/geo/geosite.dat", "GeoSite.dat"},
	} {
		if b, err := os.ReadFile(pair[0]); err == nil {
			_ = os.WriteFile(filepath.Join(dir, pair[1]), b, 0o600)
		}
	}
	runtimePath := filepath.Join(dir, "runtime.yaml")
	if err := os.WriteFile(runtimePath, []byte(outYAML), 0o600); err != nil {
		t.Fatalf("write runtime yaml: %v", err)
	}
	if errMsg := core.ValidateConfig(dir, runtimePath); errMsg != "" {
		t.Fatalf("mihomo ValidateConfig rejected corporate LAN TUN config: %s", errMsg)
	}
}

func validateConvertedRuntimeYAML(t *testing.T, convertedYAML string) {
	t.Helper()
	opts := runtimeBuildOptions{
		ControllerAddress: "127.0.0.1:19093",
		ControllerSecret:  "secret",
		Mode:              "rule",
		MixedPort:         7890,
		DesktopTunMode:    true,
		TunEnabled:        false,
		SnifferEnabled:    true,
		DnsEnhancedMode:   "fake-ip",
		BypassLan:         true,
		BypassCn:          true,
	}
	outYAML, err := buildRuntimeYAML(convertedYAML, opts, false)
	if err != nil {
		t.Fatalf("buildRuntimeYAML failed: %v", err)
	}
	dir := t.TempDir()
	for _, pair := range [][2]string{
		{"../../../assets/geo/geoip.metadb", "geoip.metadb"},
		{"../../../assets/geo/geosite.dat", "GeoSite.dat"},
	} {
		if b, err := os.ReadFile(pair[0]); err == nil {
			_ = os.WriteFile(filepath.Join(dir, pair[1]), b, 0o600)
		}
	}
	runtimePath := filepath.Join(dir, "runtime.yaml")
	if err := os.WriteFile(runtimePath, []byte(outYAML), 0o600); err != nil {
		t.Fatalf("write runtime yaml: %v", err)
	}
	if errMsg := core.ValidateConfig(dir, runtimePath); errMsg != "" {
		t.Fatalf("mihomo ValidateConfig rejected config: %s\nYAML:\n%s", errMsg, outYAML)
	}
}

func TestShadowrocketVlessRealityAndWSShareLinks(t *testing.T) {
	// 1. Shadowrocket Base64 VLESS + REALITY link (matching auto:uuid@ip:port + remarks/peer/xtls=2/pbk/sid)
	authority := "auto:357f4110-7b42-4e5b-baa2-be27e324251e@154.17.2.66:443"
	b64Auth := base64.StdEncoding.EncodeToString([]byte(authority))
	srRealityLink := "vless://" + b64Auth + "?remarks=freedom&obfs=none&tls=1&peer=www.apple.com&xtls=2&pbk=7d0YFKQwjlxzF5EmL7Z2dOYZF6rCJDbKVEgQr06xdjY&sid=b9ec91c979dc"

	res := inspectRawSubscription(srRealityLink, false)
	if !res.Valid {
		t.Fatalf("expected Shadowrocket VLESS REALITY link to parse, got error: %s", res.Error)
	}
	var doc map[string]any
	if err := yaml.Unmarshal([]byte(res.ConvertedYaml), &doc); err != nil {
		t.Fatalf("unmarshal converted yaml: %v", err)
	}
	proxies, _ := doc["proxies"].([]any)
	if len(proxies) != 1 {
		t.Fatalf("expected 1 proxy, got %d", len(proxies))
	}
	px, _ := proxies[0].(map[string]any)
	if asString(px["name"]) != "freedom" {
		t.Fatalf("expected name=freedom from remarks, got %q", asString(px["name"]))
	}
	if asString(px["server"]) != "154.17.2.66" {
		t.Fatalf("expected server=154.17.2.66, got %q", asString(px["server"]))
	}
	if asInt(px["port"]) != 443 {
		t.Fatalf("expected port=443, got %v", px["port"])
	}
	if asString(px["uuid"]) != "357f4110-7b42-4e5b-baa2-be27e324251e" {
		t.Fatalf("expected uuid=357f4110-7b42-4e5b-baa2-be27e324251e, got %q", asString(px["uuid"]))
	}
	if asString(px["servername"]) != "www.apple.com" {
		t.Fatalf("expected servername=www.apple.com from peer, got %q", asString(px["servername"]))
	}
	if asString(px["flow"]) != "xtls-rprx-vision" {
		t.Fatalf("expected flow=xtls-rprx-vision from xtls=2, got %q", asString(px["flow"]))
	}
	if !asBool(px["tls"]) {
		t.Fatalf("expected tls=true, got %v", px["tls"])
	}
	if asString(px["client-fingerprint"]) != "chrome" {
		t.Fatalf("expected client-fingerprint=chrome, got %q", asString(px["client-fingerprint"]))
	}
	realityOpts, _ := px["reality-opts"].(map[string]any)
	if asString(realityOpts["public-key"]) != "7d0YFKQwjlxzF5EmL7Z2dOYZF6rCJDbKVEgQr06xdjY" || asString(realityOpts["short-id"]) != "b9ec91c979dc" {
		t.Fatalf("unexpected reality-opts: %+v", realityOpts)
	}
	validateConvertedRuntimeYAML(t, res.ConvertedYaml)

	// 2. Shadowrocket Base64 VLESS + WebSocket + TLS + allowInsecure=1 + obfsParam
	wsLink := "vless://" + base64.RawURLEncoding.EncodeToString([]byte("none:22222222-2222-2222-2222-222222222222@ws.example.com:8443")) +
		"?remarks=WS-Edge&obfs=websocket&obfsParam=cdn.example.com&path=/vless-ws&tls=1&peer=cdn.example.com&allowInsecure=1"
	wsRes := inspectRawSubscription(wsLink, false)
	if !wsRes.Valid {
		t.Fatalf("expected Shadowrocket VLESS WS link to parse, got error: %s", wsRes.Error)
	}
	var wsDoc map[string]any
	if err := yaml.Unmarshal([]byte(wsRes.ConvertedYaml), &wsDoc); err != nil {
		t.Fatalf("unmarshal ws yaml: %v", err)
	}
	wsProxies, _ := wsDoc["proxies"].([]any)
	wsPx, _ := wsProxies[0].(map[string]any)
	if asString(wsPx["name"]) != "WS-Edge" || asString(wsPx["network"]) != "ws" || asString(wsPx["servername"]) != "cdn.example.com" {
		t.Fatalf("unexpected WS proxy metadata: %+v", wsPx)
	}
	if !asBool(wsPx["skip-cert-verify"]) {
		t.Fatalf("expected skip-cert-verify=true from allowInsecure=1, got %+v", wsPx)
	}
	wsOpts, _ := wsPx["ws-opts"].(map[string]any)
	wsHeaders, _ := wsOpts["headers"].(map[string]any)
	if asString(wsOpts["path"]) != "/vless-ws" || asString(wsHeaders["Host"]) != "cdn.example.com" {
		t.Fatalf("unexpected ws-opts: %+v", wsOpts)
	}
	validateConvertedRuntimeYAML(t, wsRes.ConvertedYaml)
}

func TestPlaintextVlessAutoPrefixAndShadowrocketVmessAndCorruptedYamlRepair(t *testing.T) {
	// 1. Plaintext vless://auto:<uuid>@<host>:443?...
	plainVless := "vless://auto:33333333-3333-3333-3333-333333333333@v.example.com:443?remarks=PlainAuto&tls=1&peer=v.example.com&xtls=2"
	res1 := inspectRawSubscription(plainVless, false)
	if !res1.Valid {
		t.Fatalf("expected plaintext vless auto:uuid link to parse, got %s", res1.Error)
	}
	var doc1 map[string]any
	_ = yaml.Unmarshal([]byte(res1.ConvertedYaml), &doc1)
	px1, _ := doc1["proxies"].([]any)[0].(map[string]any)
	if asString(px1["uuid"]) != "33333333-3333-3333-3333-333333333333" || asString(px1["server"]) != "v.example.com" {
		t.Fatalf("unexpected plaintext vless proxy: %+v", px1)
	}
	validateConvertedRuntimeYAML(t, res1.ConvertedYaml)

	// 2. Shadowrocket Base64 vmess://auto:<uuid>@<host>:443?remarks=...&tls=1&peer=...
	vmessAuth := base64.StdEncoding.EncodeToString([]byte("auto:44444444-4444-4444-4444-444444444444@vm.example.com:443"))
	srVmess := "vmess://" + vmessAuth + "?remarks=SR-VMess&tls=1&peer=vm.example.com&obfs=websocket&obfsParam=vm.example.com&path=/vm"
	res2 := inspectRawSubscription(srVmess, false)
	if !res2.Valid {
		t.Fatalf("expected Shadowrocket vmess link to parse, got %s", res2.Error)
	}
	var doc2 map[string]any
	_ = yaml.Unmarshal([]byte(res2.ConvertedYaml), &doc2)
	px2, _ := doc2["proxies"].([]any)[0].(map[string]any)
	if asString(px2["name"]) != "SR-VMess" || asString(px2["uuid"]) != "44444444-4444-4444-4444-444444444444" || asString(px2["server"]) != "vm.example.com" {
		t.Fatalf("unexpected Shadowrocket vmess proxy: %+v", px2)
	}
	validateConvertedRuntimeYAML(t, res2.ConvertedYaml)

	// 3. Defensive repair in buildRuntimeYAML for already-corrupted VLESS YAML
	corruptedYAML := `proxies:
  - name: Node
    type: vless
    server: auto:357f4110-7b42-4e5b-baa2-be27e324251e@154.17.2.66
    port: 443
    uuid: ""
    tls: true
    client-fingerprint: chrome
    reality-opts:
      public-key: 7d0YFKQwjlxzF5EmL7Z2dOYZF6rCJDbKVEgQr06xdjY
      short-id: b9ec91c979dc
`
	opts := runtimeBuildOptions{
		ControllerAddress: "127.0.0.1:19094",
		ControllerSecret:  "secret",
		Mode:              "rule",
		MixedPort:         7890,
		DesktopTunMode:    true,
		TunEnabled:        false,
		SnifferEnabled:    true,
		DnsEnhancedMode:   "fake-ip",
		BypassLan:         true,
		BypassCn:          true,
	}
	outYAML, err := buildRuntimeYAML(corruptedYAML, opts, false)
	if err != nil {
		t.Fatalf("buildRuntimeYAML failed on corrupted YAML repair: %v", err)
	}
	var repairedDoc map[string]any
	if err := yaml.Unmarshal([]byte(outYAML), &repairedDoc); err != nil {
		t.Fatalf("unmarshal repaired yaml: %v", err)
	}
	repairedPx, _ := repairedDoc["proxies"].([]any)[0].(map[string]any)
	if asString(repairedPx["server"]) != "154.17.2.66" || asString(repairedPx["uuid"]) != "357f4110-7b42-4e5b-baa2-be27e324251e" {
		t.Fatalf("expected repaired server and uuid, got %+v", repairedPx)
	}
	validateConvertedRuntimeYAML(t, outYAML)
}

func TestExtractPreviewNormalizesCorruptedYAMLCaseInsensitiveParamsAndSingleGroupRuntime(t *testing.T) {
	// 1. extractPreview normalizes corrupted server: auto:<uuid>@<ip> and string port
	corruptedYAML := `proxies:
  - name: Node
    type: vless
    server: auto:357f4110-7b42-4e5b-baa2-be27e324251e@154.17.2.66
    port: "443"
    uuid: ""
`
	inspectRes := inspectRawSubscription(corruptedYAML, false)
	if !inspectRes.Valid {
		t.Fatalf("expected inspectRawSubscription to succeed, got %s", inspectRes.Error)
	}
	if inspectRes.GroupCount != 0 || len(inspectRes.GroupOrder) != 0 {
		t.Fatalf("expected 0 groups for groupless YAML, got groupCount=%d groupOrder=%v", inspectRes.GroupCount, inspectRes.GroupOrder)
	}
	nodePreview, ok := inspectRes.Proxies["Node"]
	if !ok || nodePreview.Server != "154.17.2.66" || nodePreview.Port != 443 {
		t.Fatalf("expected normalized server 154.17.2.66 and port 443 in inspect preview, got %+v", nodePreview)
	}

	// 2. Case-insensitive query parameters & SNI/fingerprint aliases
	testPubKey := base64.RawURLEncoding.EncodeToString([]byte(strings.Repeat("Q", 32)))
	b64Auth := base64.StdEncoding.EncodeToString([]byte("auto:55555555-5555-5555-5555-555555555555@198.51.100.10:443"))
	ciLink := "vless://" + b64Auth + "?Remarks=CaseTest&Peer=sni.example.com&PBK=" + testPubKey + "&SID=a1b2c3d4&XTLS=2&Fingerprint=safari"
	ciRes := inspectRawSubscription(ciLink, false)
	if !ciRes.Valid {
		t.Fatalf("expected case-insensitive Shadowrocket VLESS link to parse, got %s", ciRes.Error)
	}
	var ciDoc map[string]any
	if err := yaml.Unmarshal([]byte(ciRes.ConvertedYaml), &ciDoc); err != nil {
		t.Fatalf("unmarshal ci yaml: %v", err)
	}
	ciPx, _ := ciDoc["proxies"].([]any)[0].(map[string]any)
	if asString(ciPx["name"]) != "CaseTest" || asString(ciPx["servername"]) != "sni.example.com" || asString(ciPx["flow"]) != "xtls-rprx-vision" || asString(ciPx["client-fingerprint"]) != "safari" {
		t.Fatalf("unexpected case-insensitive normalized proxy: %+v", ciPx)
	}
	validateConvertedRuntimeYAML(t, ciRes.ConvertedYaml)

	// 3. Multi-node groupless YAML synthesizes exactly 1 internal selector group (no redundant Auto group)
	multiGroupless := `proxies:
  - name: NodeA
    type: ss
    server: 1.1.1.1
    port: 8388
    cipher: aes-128-gcm
    password: pass
  - name: NodeB
    type: ss
    server: 2.2.2.2
    port: 8388
    cipher: aes-128-gcm
    password: pass
`
	opts := runtimeBuildOptions{
		ControllerAddress: "127.0.0.1:19095",
		ControllerSecret:  "secret",
		Mode:              "rule",
		MixedPort:         7890,
		DesktopTunMode:    true,
		TunEnabled:        false,
		SnifferEnabled:    true,
		DnsEnhancedMode:   "fake-ip",
		BypassLan:         true,
		BypassCn:          true,
	}
	multiOut, err := buildRuntimeYAML(multiGroupless, opts, false)
	if err != nil {
		t.Fatalf("buildRuntimeYAML failed for multi-node groupless YAML: %v", err)
	}
	var multiDoc map[string]any
	if err := yaml.Unmarshal([]byte(multiOut), &multiDoc); err != nil {
		t.Fatalf("unmarshal multiOut: %v", err)
	}
	groups, _ := multiDoc["proxy-groups"].([]any)
	if len(groups) != 1 {
		t.Fatalf("expected exactly 1 synthesized internal selector group, got %d (%v)", len(groups), groups)
	}
	gMap, _ := groups[0].(map[string]any)
	if asString(gMap["type"]) != "select" {
		t.Fatalf("expected synthesized group type select, got %v", gMap["type"])
	}
	validateConvertedRuntimeYAML(t, multiOut)
}

func seedTestGeoDatabases(t *testing.T, dir string) {
	t.Helper()
	for _, pair := range [][2]string{
		{"../../../assets/geo/geoip.metadb", "geoip.metadb"},
		{"../../../assets/geo/geosite.dat", "GeoSite.dat"},
	} {
		if b, err := os.ReadFile(pair[0]); err == nil {
			_ = os.WriteFile(filepath.Join(dir, pair[1]), b, 0o600)
		}
	}
}

func writeTestDomainMRS(t *testing.T, dst string, domains []string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
		t.Fatalf("mkdir %s: %v", filepath.Dir(dst), err)
	}
	var buf bytes.Buffer
	payload := strings.Join(domains, "\n") + "\n"
	if err := provider.ConvertToMrs([]byte(payload), P.Domain, P.TextRule, &buf); err != nil {
		t.Fatalf("ConvertToMrs failed: %v", err)
	}
	if err := os.WriteFile(dst, buf.Bytes(), 0o600); err != nil {
		t.Fatalf("write mrs %s: %v", dst, err)
	}
}

func TestNormalizeAdBlockAllowlist(t *testing.T) {
	raw := []string{
		" https://Click.Example.COM/path?a=1#frag ",
		"+.ad.test",
		"*.sub.domain.org:443/x",
		".leading-dot.net",
		"http://UPPER.Case.IO:8443",
		"invalid domain",
		"a*.wildcard.com",
		"a,b.com",
		"localhost",
		".com",
		"+.com",
		"..double-lead.com",
		"trailing.dot.com.",
		"double..dot.com",
		"ftp://example.com",
		"bad-port.com:abc",
		"empty-port.com:",
		"",
		"   ",
		"click.example.com",
		"AD.TEST",
	}

	got := normalizeAdBlockAllowlist(raw)
	want := []string{
		"+.click.example.com",
		"+.ad.test",
		"+.sub.domain.org",
		"+.leading-dot.net",
		"+.upper.case.io",
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("normalizeAdBlockAllowlist mismatch:\ngot:  %#v\nwant: %#v", got, want)
	}
}

func TestBuildRuntimeYAMLAdBlockDisabledLeavesConfigUntouched(t *testing.T) {
	raw := `mixed-port: 7890
proxies:
  - name: "Tokyo-01"
    type: ss
    server: 1.2.3.4
    port: 443
    cipher: aes-128-gcm
    password: pass
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - Tokyo-01
rule-providers:
  existing_sub:
    type: http
    behavior: domain
    url: https://example.com/sub.yaml
    path: ./rulesets/sub.yaml
rules:
  - DOMAIN-SUFFIX,google.com,Proxy
  - MATCH,Proxy
`

	baseOpts := runtimeBuildOptions{
		ControllerAddress: "127.0.0.1:19100",
		ControllerSecret:  "secret",
		Mode:              "rule",
		MixedPort:         7890,
		DesktopTunMode:    true,
		TunEnabled:        false,
		SnifferEnabled:    true,
		DnsEnhancedMode:   "fake-ip",
		BypassLan:         false,
		BypassCn:          false,
	}

	outNil, err := buildRuntimeYAML(raw, baseOpts, true)
	if err != nil {
		t.Fatalf("buildRuntimeYAML nil adBlock failed: %v", err)
	}

	disabledOpts := baseOpts
	disabledOpts.AdBlock = &adBlockOptions{
		Enabled:   false,
		Preset:    "strict",
		Allowlist: []string{"example.com"},
	}
	outDisabled, err := buildRuntimeYAML(raw, disabledOpts, true)
	if err != nil {
		t.Fatalf("buildRuntimeYAML disabled adBlock failed: %v", err)
	}

	if outNil != outDisabled {
		t.Fatalf("expected disabled adBlock output to match nil adBlock output")
	}

	var parsed map[string]any
	if err := yaml.Unmarshal([]byte(outDisabled), &parsed); err != nil {
		t.Fatalf("unmarshal yaml: %v", err)
	}
	providers, _ := parsed["rule-providers"].(map[string]any)
	if _, exists := providers[adBlockProviderName]; exists {
		t.Fatalf("unexpected %s provider when disabled", adBlockProviderName)
	}
	if _, exists := providers[adBlockAllowProviderName]; exists {
		t.Fatalf("unexpected %s provider when disabled", adBlockAllowProviderName)
	}
	if _, exists := providers["existing_sub"]; !exists {
		t.Fatalf("expected existing_sub provider preserved")
	}
	rules, _ := parsed["rules"].([]any)
	wantRules := []any{"DOMAIN-SUFFIX,google.com,Proxy", "MATCH,Proxy"}
	if !reflect.DeepEqual(rules, wantRules) {
		t.Fatalf("expected untouched rules %v, got %v", wantRules, rules)
	}
}

func TestBuildRuntimeYAMLAdBlockBalancedPlacementAndOverrides(t *testing.T) {
	raw := `mixed-port: 7890
proxies:
  - name: "Tokyo-01"
    type: ss
    server: 1.2.3.4
    port: 443
    cipher: aes-128-gcm
    password: pass
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - Tokyo-01
rules:
  - DOMAIN-SUFFIX,google.com,Proxy
  - MATCH,Proxy
`

	optsWithLan := runtimeBuildOptions{
		ControllerAddress: "127.0.0.1:19101",
		ControllerSecret:  "secret",
		Mode:              "rule",
		MixedPort:         7890,
		DesktopTunMode:    true,
		DnsEnhancedMode:   "fake-ip",
		BypassLan:         true,
		BypassCn:          true,
		AdBlock: &adBlockOptions{
			Enabled: true,
		},
	}

	outWithLan, err := buildRuntimeYAML(raw, optsWithLan, true)
	if err != nil {
		t.Fatalf("buildRuntimeYAML with BypassLan failed: %v", err)
	}
	var docWithLan map[string]any
	if err := yaml.Unmarshal([]byte(outWithLan), &docWithLan); err != nil {
		t.Fatalf("unmarshal yaml: %v", err)
	}

	providers, _ := docWithLan["rule-providers"].(map[string]any)
	adProvider, _ := providers[adBlockProviderName].(map[string]any)
	if asString(adProvider["type"]) != "http" ||
		asString(adProvider["behavior"]) != "domain" ||
		asString(adProvider["format"]) != "mrs" ||
		asString(adProvider["url"]) != adBlockPresets["balanced"].URL ||
		asString(adProvider["path"]) != adBlockPresets["balanced"].Path ||
		asInt(adProvider["interval"]) != 86400 {
		t.Fatalf("unexpected balanced adblock provider: %+v", adProvider)
	}
	if _, exists := providers[adBlockAllowProviderName]; exists {
		t.Fatalf("did not expect allowlist provider without allowlist")
	}

	rulesWithLan, _ := docWithLan["rules"].([]any)
	if len(rulesWithLan) < 6 {
		t.Fatalf("unexpected rules list: %v", rulesWithLan)
	}
	if asString(rulesWithLan[3]) != "IP-CIDR,192.168.0.0/16,DIRECT,no-resolve" ||
		asString(rulesWithLan[4]) != "RULE-SET,pomelo_adblock,REJECT" ||
		asString(rulesWithLan[5]) != "DOMAIN-SUFFIX,google.com,Proxy" {
		t.Fatalf("expected adblock rule right after LAN CIDR rules and before subscription rules, got %v", rulesWithLan)
	}

	optsNoBypass := optsWithLan
	optsNoBypass.BypassLan = false
	optsNoBypass.BypassCn = false
	optsNoBypass.AdBlock = &adBlockOptions{
		Enabled:      true,
		Preset:       "unknown-fallback",
		RejectAction: "reject-drop",
		RuleSetURL:   "https://mirror.example.com/custom.mrs",
		RuleSetPath:  "./rulesets/custom.mrs",
	}

	outNoBypass, err := buildRuntimeYAML(raw, optsNoBypass, true)
	if err != nil {
		t.Fatalf("buildRuntimeYAML without bypass failed: %v", err)
	}
	var docNoBypass map[string]any
	if err := yaml.Unmarshal([]byte(outNoBypass), &docNoBypass); err != nil {
		t.Fatalf("unmarshal yaml: %v", err)
	}
	rulesNoBypass, _ := docNoBypass["rules"].([]any)
	wantNoBypassRules := []any{
		"RULE-SET,pomelo_adblock,REJECT-DROP",
		"DOMAIN-SUFFIX,google.com,Proxy",
		"MATCH,Proxy",
	}
	if !reflect.DeepEqual(rulesNoBypass, wantNoBypassRules) {
		t.Fatalf("expected adblock rule first when BypassLan=false, got %v", rulesNoBypass)
	}
	providersNoBypass, _ := docNoBypass["rule-providers"].(map[string]any)
	customProvider, _ := providersNoBypass[adBlockProviderName].(map[string]any)
	if asString(customProvider["url"]) != "https://mirror.example.com/custom.mrs" ||
		asString(customProvider["path"]) != "./rulesets/custom.mrs" {
		t.Fatalf("expected custom url/path override, got %+v", customProvider)
	}
}

func TestBuildRuntimeYAMLAdBlockStrictAllowlistPreservesProvidersAndIsIdempotent(t *testing.T) {
	raw := `mixed-port: 7890
proxies:
  - name: "Tokyo-01"
    type: ss
    server: 1.2.3.4
    port: 443
    cipher: aes-128-gcm
    password: pass
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - Tokyo-01
rule-providers:
  sub_custom:
    type: http
    behavior: classical
    url: https://example.com/custom.yaml
    path: ./rulesets/custom.yaml
rules:
  - DOMAIN-SUFFIX,google.com,Proxy
  - MATCH,Proxy
`

	var opts runtimeBuildOptions
	rawOptsJSON := `{
		"controllerAddress": "127.0.0.1:19102",
		"controllerSecret": "secret",
		"mode": "rule",
		"mixedPort": 7890,
		"desktopTunMode": true,
		"dnsEnhancedMode": "fake-ip",
		"bypassLan": true,
		"bypassCn": false,
		"adBlock": {
			"enabled": true,
			"preset": "strict",
			"allowlist": [" https://Click.Example.COM/path ", "+.ad.test", "invalid domain", "click.example.com"],
			"rejectAction": "reject"
		}
	}`
	if err := json.Unmarshal([]byte(rawOptsJSON), &opts); err != nil {
		t.Fatalf("unmarshal options json: %v", err)
	}

	outFirst, err := buildRuntimeYAML(raw, opts, true)
	if err != nil {
		t.Fatalf("buildRuntimeYAML strict with allowlist failed: %v", err)
	}

	var doc map[string]any
	if err := yaml.Unmarshal([]byte(outFirst), &doc); err != nil {
		t.Fatalf("unmarshal yaml: %v", err)
	}
	providers, _ := doc["rule-providers"].(map[string]any)
	if _, exists := providers["sub_custom"]; !exists {
		t.Fatalf("expected pre-existing rule-provider sub_custom preserved")
	}
	adProvider, _ := providers[adBlockProviderName].(map[string]any)
	if asString(adProvider["url"]) != adBlockPresets["strict"].URL ||
		asString(adProvider["path"]) != adBlockPresets["strict"].Path {
		t.Fatalf("expected strict preset spec, got %+v", adProvider)
	}
	allowProvider, _ := providers[adBlockAllowProviderName].(map[string]any)
	if asString(allowProvider["type"]) != "inline" || asString(allowProvider["behavior"]) != "domain" {
		t.Fatalf("unexpected allowlist provider header: %+v", allowProvider)
	}
	wantPayload := []any{"+.click.example.com", "+.ad.test"}
	if !reflect.DeepEqual(allowProvider["payload"], wantPayload) {
		t.Fatalf("unexpected allowlist payload:\ngot:  %#v\nwant: %#v", allowProvider["payload"], wantPayload)
	}

	wantRule := "AND,((RULE-SET,pomelo_adblock),(NOT,((RULE-SET,pomelo_adblock_allow)))),REJECT"
	rules, _ := doc["rules"].([]any)
	if len(rules) < 6 || asString(rules[4]) != wantRule {
		t.Fatalf("expected allowlisted adblock rule at index 4, got %v", rules)
	}

	optsNoAllow := opts
	optsNoAllow.AdBlock = &adBlockOptions{
		Enabled: true,
		Preset:  "strict",
	}
	outSecond, err := buildRuntimeYAML(outFirst, optsNoAllow, true)
	if err != nil {
		t.Fatalf("second buildRuntimeYAML failed: %v", err)
	}
	var docSecond map[string]any
	if err := yaml.Unmarshal([]byte(outSecond), &docSecond); err != nil {
		t.Fatalf("unmarshal second yaml: %v", err)
	}
	providersSecond, _ := docSecond["rule-providers"].(map[string]any)
	if _, exists := providersSecond[adBlockAllowProviderName]; exists {
		t.Fatalf("expected stale %s provider deleted when allowlist cleared", adBlockAllowProviderName)
	}
	if _, exists := providersSecond["sub_custom"]; !exists {
		t.Fatalf("expected sub_custom preserved across rebuilds")
	}
	rulesSecond, _ := docSecond["rules"].([]any)
	adRuleCount := 0
	for _, r := range rulesSecond {
		if strings.Contains(asString(r), adBlockProviderName) {
			adRuleCount++
		}
	}
	if adRuleCount != 1 || asString(rulesSecond[4]) != "RULE-SET,pomelo_adblock,REJECT" {
		t.Fatalf("expected single idempotent adblock rule at index 4, got %v", rulesSecond)
	}
}

func TestBuildRuntimeYAMLAdBlockRealMihomoValidateConfig(t *testing.T) {
	raw := `mixed-port: 7890
proxies:
  - name: "Tokyo-01"
    type: ss
    server: 1.2.3.4
    port: 443
    cipher: aes-128-gcm
    password: pass
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - Tokyo-01
rules:
  - DOMAIN-SUFFIX,google.com,Proxy
  - MATCH,Proxy
`

	homeDir := t.TempDir()
	seedTestGeoDatabases(t, homeDir)
	writeTestDomainMRS(t, filepath.Join(homeDir, "rulesets", "pomelo-adblock-balanced.mrs"), []string{
		"+.ads.example.com",
		"+.tracker.test",
	})
	writeTestDomainMRS(t, filepath.Join(homeDir, "rulesets", "pomelo-adblock-strict.mrs"), []string{
		"+.ads.example.com",
		"+.click.example.com",
	})

	cases := []struct {
		name string
		opts runtimeBuildOptions
	}{
		{
			name: "balanced-without-allowlist",
			opts: runtimeBuildOptions{
				ControllerAddress: "127.0.0.1:19103",
				ControllerSecret:  "secret",
				Mode:              "rule",
				MixedPort:         7890,
				DesktopTunMode:    true,
				TunEnabled:        false,
				SnifferEnabled:    true,
				DnsEnhancedMode:   "fake-ip",
				BypassLan:         true,
				BypassCn:          true,
				AdBlock: &adBlockOptions{
					Enabled: true,
					Preset:  "balanced",
				},
			},
		},
		{
			name: "strict-with-allowlist-and-reject-drop",
			opts: runtimeBuildOptions{
				ControllerAddress: "127.0.0.1:19104",
				ControllerSecret:  "secret",
				Mode:              "rule",
				MixedPort:         7890,
				DesktopTunMode:    true,
				TunEnabled:        false,
				SnifferEnabled:    true,
				DnsEnhancedMode:   "fake-ip",
				BypassLan:         false,
				BypassCn:          false,
				AdBlock: &adBlockOptions{
					Enabled:      true,
					Preset:       "strict",
					Allowlist:    []string{" https://Click.Example.COM/path ", "+.ad.test", "invalid domain", "click.example.com"},
					RejectAction: "reject-drop",
				},
			},
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			outYAML, err := buildRuntimeYAML(raw, tc.opts, true)
			if err != nil {
				t.Fatalf("buildRuntimeYAML failed: %v", err)
			}
			yamlPath := filepath.Join(homeDir, tc.name+".yaml")
			if err := os.WriteFile(yamlPath, []byte(outYAML), 0o600); err != nil {
				t.Fatalf("write runtime yaml: %v", err)
			}
			if errMsg := core.ValidateConfig(homeDir, yamlPath); errMsg != "" {
				t.Fatalf("mihomo ValidateConfig rejected %s runtime yaml: %s\nYAML:\n%s", tc.name, errMsg, outYAML)
			}
		})
	}
}
