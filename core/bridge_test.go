package core

import (
	"net/http"
	"os"
	"path/filepath"
	"reflect"
	"testing"
	"time"
)

const minimalValidConfig = `
mixed-port: 0
allow-lan: false
mode: rule
log-level: silent
proxies:
  - name: "test-ss"
    type: ss
    server: 127.0.0.1
    port: 1080
    cipher: aes-128-gcm
    password: "secret"
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - "test-ss"
      - DIRECT
rules:
  - MATCH,DIRECT
`

func TestValidateConfig(t *testing.T) {
	tmpDir := t.TempDir()
	validPath := filepath.Join(tmpDir, "valid.yaml")
	if err := os.WriteFile(validPath, []byte(minimalValidConfig), 0o600); err != nil {
		t.Fatalf("write valid config: %v", err)
	}

	if errMsg := ValidateConfig(tmpDir, validPath); errMsg != "" {
		t.Fatalf("expected valid config, got error: %s", errMsg)
	}

	invalidPath := filepath.Join(tmpDir, "invalid.yaml")
	if err := os.WriteFile(invalidPath, []byte("proxies:\n  - name: broken\n    type: unknown_proto\n"), 0o600); err != nil {
		t.Fatalf("write invalid config: %v", err)
	}

	if errMsg := ValidateConfig(tmpDir, invalidPath); errMsg == "" {
		t.Fatalf("expected invalid config error, got empty string")
	}

	vlessConfig := `
mixed-port: 0
allow-lan: false
mode: rule
log-level: silent
proxies:
  - name: "vless-reality"
    type: vless
    server: 1.2.3.4
    port: 443
    uuid: 11111111-1111-1111-1111-111111111111
    udp: true
    xudp: true
    tls: true
    flow: xtls-rprx-vision
    servername: www.apple.com
    client-fingerprint: chrome
    network: tcp
    reality-opts:
      public-key: AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
      short-id: ""
  - name: "vless-ws"
    type: vless
    server: 1.2.3.5
    port: 443
    uuid: 22222222-2222-2222-2222-222222222222
    udp: true
    xudp: true
    tls: true
    client-fingerprint: chrome
    alpn: [h2, http/1.1]
    network: ws
    ws-opts:
      path: /ws
      max-early-data: 2048
      early-data-header-name: Sec-WebSocket-Protocol
      headers:
        Host: ws.example.com
  - name: "vless-xhttp"
    type: vless
    server: 1.2.3.6
    port: 443
    uuid: 33333333-3333-3333-3333-333333333333
    udp: true
    xudp: true
    tls: true
    client-fingerprint: chrome
    network: xhttp
    xhttp-opts:
      path: /xhttp
      host: x.example.com
      mode: auto
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - "vless-reality"
      - "vless-ws"
      - "vless-xhttp"
rules:
  - MATCH,Proxy
`
	vlessPath := filepath.Join(tmpDir, "vless.yaml")
	if err := os.WriteFile(vlessPath, []byte(vlessConfig), 0o600); err != nil {
		t.Fatalf("write vless config: %v", err)
	}
	if errMsg := ValidateConfig(tmpDir, vlessPath); errMsg != "" {
		t.Fatalf("expected valid VLESS config in mihomo, got error: %s", errMsg)
	}
}

func TestStartControllerAndStop(t *testing.T) {
	tmpDir := t.TempDir()
	cfgPath := filepath.Join(tmpDir, "runtime.yaml")
	if err := os.WriteFile(cfgPath, []byte(minimalValidConfig), 0o600); err != nil {
		t.Fatalf("write runtime config: %v", err)
	}

	ApplyMemoryLimits(40*1024*1024, 50)

	addr := "127.0.0.1:29191"
	secret := "pomelo-test-secret"

	if err := Start(tmpDir, cfgPath, addr, secret, 0); err != nil {
		t.Fatalf("Start failed: %v", err)
	}
	defer func() {
		if err := Stop(); err != nil {
			t.Errorf("Stop failed: %v", err)
		}
	}()

	if !IsRunning() {
		t.Fatalf("expected IsRunning() == true")
	}

	// Verify mihomo external-controller responds to /version with Bearer secret
	req, err := http.NewRequest(http.MethodGet, "http://"+addr+"/version", nil)
	if err != nil {
		t.Fatalf("create request: %v", err)
	}
	req.Header.Set("Authorization", "Bearer "+secret)

	client := &http.Client{Timeout: 3 * time.Second}
	var resp *http.Response
	for i := 0; i < 10; i++ {
		resp, err = client.Do(req)
		if err == nil {
			break
		}
		time.Sleep(100 * time.Millisecond)
	}
	if err != nil {
		t.Fatalf("controller /version request failed: %v", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected status 200 from /version, got %d", resp.StatusCode)
	}

	if err := Stop(); err != nil {
		t.Fatalf("Stop failed: %v", err)
	}
	if IsRunning() {
		t.Fatalf("expected IsRunning() == false after Stop")
	}
}

func TestValidateOptimizedRuntimeConfigWithBundledGeo(t *testing.T) {
	tmpDir := t.TempDir()
	for _, name := range []string{"geoip.metadb", "geosite.dat"} {
		data, err := os.ReadFile(filepath.Join("..", "assets", "geo", name))
		if err != nil {
			t.Fatalf("read bundled %s: %v", name, err)
		}
		if err := os.WriteFile(filepath.Join(tmpDir, name), data, 0o600); err != nil {
			t.Fatalf("write %s: %v", name, err)
		}
	}

	optimizedCfg := `
mixed-port: 7890
allow-lan: false
mode: rule
log-level: info
tcp-concurrent: true
find-process-mode: off
geodata-loader: standard
profile:
  store-selected: true
  store-fake-ip: true
dns:
  enable: true
  cache-algorithm: arc
  ipv6: false
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  respect-rules: true
  default-nameserver:
    - 223.5.5.5
  proxy-server-nameserver:
    - 223.5.5.5
  nameserver:
    - 223.5.5.5
proxies:
  - name: "test-ss"
    type: ss
    server: 127.0.0.1
    port: 1080
    cipher: aes-128-gcm
    password: "secret"
proxy-groups:
  - name: "Proxy"
    type: select
    proxies:
      - "test-ss"
      - DIRECT
rules:
  - IP-CIDR,127.0.0.0/8,DIRECT,no-resolve
  - DOMAIN-SUFFIX,cn,DIRECT
  - GEOSITE,cn,DIRECT
  - AND,((GEOSITE,samsung),(GEOIP,CN)),DIRECT
  - GEOSITE,geolocation-!cn,Proxy
  - GEOIP,CN,DIRECT
  - MATCH,Proxy
`
	cfgPath := filepath.Join(tmpDir, "runtime.yaml")
	if err := os.WriteFile(cfgPath, []byte(optimizedCfg), 0o600); err != nil {
		t.Fatalf("write optimized config: %v", err)
	}
	if errMsg := ValidateConfig(tmpDir, cfgPath); errMsg != "" {
		t.Fatalf("expected optimized runtime config to validate with bundled geo assets, got: %s", errMsg)
	}
}

func TestNotifyNetworkChanged(t *testing.T) {
	// Safe when core is stopped
	NotifyNetworkChanged("192.168.1.1,223.5.5.5", false)
	NotifyNetworkChanged("", true)

	// Safe when core is running with connection reset
	tmpDir := t.TempDir()
	cfgPath := filepath.Join(tmpDir, "runtime.yaml")
	if err := os.WriteFile(cfgPath, []byte(minimalValidConfig), 0o600); err != nil {
		t.Fatalf("write runtime config: %v", err)
	}
	if err := Start(tmpDir, cfgPath, "127.0.0.1:29192", "pomelo-net-secret", 0); err != nil {
		t.Fatalf("Start failed: %v", err)
	}
	defer func() {
		if err := Stop(); err != nil {
			t.Errorf("Stop failed: %v", err)
		}
	}()

	NotifyNetworkChanged("10.0.0.1, 119.29.29.29", false)
	NotifyNetworkChanged("", true)
}

func TestParseSystemDNSServers(t *testing.T) {
	got := parseSystemDNSServers("202.96.128.86, 240e:1f:1::1, 223.5.5.5:53, [240e:1f:1::33]:5353, 202.96.128.86, invalid")
	want := []string{
		"202.96.128.86:53",
		"[240e:1f:1::1]:53",
		"223.5.5.5:53",
		"[240e:1f:1::33]:5353",
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("parseSystemDNSServers() = %v, want %v", got, want)
	}

	fallback := parseSystemDNSServers(" , ")
	if !reflect.DeepEqual(fallback, defaultAndroidSystemDNS) {
		t.Fatalf("parseSystemDNSServers(empty) = %v, want %v", fallback, defaultAndroidSystemDNS)
	}
}
