package main

import (
	"encoding/base64"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"net"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"

	"github.com/metacubex/mihomo/common/convert"
	"go.yaml.in/yaml/v3"
)

type inspectProxyNode struct {
	Name   string   `json:"name"`
	Type   string   `json:"type"`
	UDP    bool     `json:"udp,omitempty"`
	Server string   `json:"server,omitempty"`
	Port   int      `json:"port,omitempty"`
	Now    string   `json:"now,omitempty"`
	All    []string `json:"all,omitempty"`
	Hidden bool     `json:"hidden,omitempty"`
	Icon   string   `json:"icon,omitempty"`
}

type inspectConfigResult struct {
	Valid         bool                        `json:"valid"`
	Error         string                      `json:"error,omitempty"`
	ConvertedYaml string                      `json:"convertedYaml,omitempty"`
	NodeCount     int                         `json:"nodeCount"`
	GroupCount    int                         `json:"groupCount"`
	Proxies       map[string]inspectProxyNode `json:"proxies,omitempty"`
	GroupOrder    []string                    `json:"groupOrder,omitempty"`
	LeafOrder     []string                    `json:"leafOrder,omitempty"`
}

type adBlockOptions struct {
	Enabled      bool     `json:"enabled"`
	Preset       string   `json:"preset,omitempty"`
	Allowlist    []string `json:"allowlist,omitempty"`
	RejectAction string   `json:"rejectAction,omitempty"`
	RuleSetURL   string   `json:"ruleSetUrl,omitempty"`
	RuleSetPath  string   `json:"ruleSetPath,omitempty"`
}

type adBlockPresetSpec struct {
	URL  string
	Path string
}

const (
	adBlockProviderName      = "pomelo_adblock"
	adBlockAllowProviderName = "pomelo_adblock_allow"
	adBlockDefaultPreset     = "balanced"
	adBlockDefaultInterval   = 86400
)

var adBlockPresets = map[string]adBlockPresetSpec{
	"balanced": {
		URL:  "https://testingcf.jsdelivr.net/gh/TG-Twilight/AWAvenue-Ads-Rule@main/Filters/AWAvenue-Ads-Rule-Clash.mrs",
		Path: "./rulesets/pomelo-adblock-balanced.mrs",
	},
	"strict": {
		URL:  "https://testingcf.jsdelivr.net/gh/Cats-Team/AdRules@main/adrules-mihomo.mrs",
		Path: "./rulesets/pomelo-adblock-strict.mrs",
	},
}

var privateLanCIDRs = map[string]struct{}{
	"127.0.0.0/8":    {},
	"10.0.0.0/8":     {},
	"172.16.0.0/12":  {},
	"192.168.0.0/16": {},
}

type runtimeBuildOptions struct {
	ControllerAddress string          `json:"controllerAddress"`
	ControllerSecret  string          `json:"controllerSecret"`
	Mode              string          `json:"mode"`
	Ipv6Enabled       bool            `json:"ipv6Enabled"`
	UnifiedDelay      bool            `json:"unifiedDelay"`
	MixedPort         int             `json:"mixedPort"`
	GeoAutoUpdate     bool            `json:"geoAutoUpdate"`
	DesktopTunMode    bool            `json:"desktopTunMode"`
	TunEnabled        bool            `json:"tunEnabled"`
	SnifferEnabled    bool            `json:"snifferEnabled"`
	DnsEnhancedMode   string          `json:"dnsEnhancedMode"`
	BypassLan         bool            `json:"bypassLan"`
	BypassCn          bool            `json:"bypassCn"`
	LowMemoryMode     bool            `json:"lowMemoryMode"`
	PrivateDNSServers []string        `json:"privateDnsServers,omitempty"`
	AdBlock           *adBlockOptions `json:"adBlock,omitempty"`
}

func stripUTF8BOM(s string) string {
	return strings.TrimPrefix(s, "\uFEFF")
}

func cmdInspectConfig(args []string, stdin io.Reader) int {
	fs := flag.NewFlagSet("inspect-config", flag.ContinueOnError)
	inputPath := fs.String("input", "", "input YAML/subscription file path or - for stdin")
	isEn := fs.Bool("en", false, "emit English messages and default group names")
	if err := fs.Parse(args); err != nil {
		return 2
	}
	if strings.TrimSpace(*inputPath) == "" {
		emitJSON(inspectConfigResult{Valid: false, Error: "--input is required"})
		return 2
	}

	var rawBytes []byte
	var err error
	if *inputPath == "-" {
		if stdin == nil {
			emitJSON(inspectConfigResult{Valid: false, Error: "stdin unavailable"})
			return 1
		}
		rawBytes, err = io.ReadAll(stdin)
	} else {
		rawBytes, err = os.ReadFile(*inputPath)
	}
	if err != nil {
		emitJSON(inspectConfigResult{Valid: false, Error: fmt.Sprintf("read input failed: %v", err)})
		return 1
	}

	res := inspectRawSubscription(string(rawBytes), *isEn)
	emitJSON(res)
	if !res.Valid {
		return 1
	}
	return 0
}

func cmdBuildRuntime(args []string) int {
	fs := flag.NewFlagSet("build-runtime", flag.ContinueOnError)
	inputPath := fs.String("input", "", "source Clash YAML file path")
	outputPath := fs.String("output", "", "destination runtime YAML file path")
	optionsArg := fs.String("options", "", "JSON options string or @path/to/options.json")
	isEn := fs.Bool("en", false, "emit English errors")
	if err := fs.Parse(args); err != nil {
		return 2
	}
	if strings.TrimSpace(*inputPath) == "" || strings.TrimSpace(*outputPath) == "" || strings.TrimSpace(*optionsArg) == "" {
		fmt.Fprintln(os.Stderr, "--input, --output, and --options are required")
		return 2
	}

	optsBytes := []byte(*optionsArg)
	if strings.HasPrefix(*optionsArg, "@") {
		var err error
		optsBytes, err = os.ReadFile(strings.TrimPrefix(*optionsArg, "@"))
		if err != nil {
			fmt.Fprintf(os.Stderr, "read options file: %v\n", err)
			return 1
		}
	}

	var opts runtimeBuildOptions
	if err := json.Unmarshal(optsBytes, &opts); err != nil {
		fmt.Fprintf(os.Stderr, "parse options json: %v\n", err)
		return 2
	}
	if len(opts.PrivateDNSServers) == 0 && opts.BypassLan {
		opts.PrivateDNSServers = discoverPrivateDNSServers()
	}

	rawBytes, err := os.ReadFile(*inputPath)
	if err != nil {
		fmt.Fprintf(os.Stderr, "read input yaml: %v\n", err)
		return 1
	}

	outYAML, err := buildRuntimeYAML(string(rawBytes), opts, *isEn)
	if err != nil {
		fmt.Fprintln(os.Stderr, err.Error())
		return 1
	}

	if err := writeFileAtomic(*outputPath, []byte(outYAML), 0o600); err != nil {
		fmt.Fprintf(os.Stderr, "write runtime yaml: %v\n", err)
		return 1
	}
	return 0
}

func writeFileAtomic(dst string, data []byte, perm os.FileMode) error {
	dir := filepath.Dir(dst)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(dir, ".pomelo-tmp-*")
	if err != nil {
		return err
	}
	tmpPath := tmp.Name()
	cleanup := true
	defer func() {
		if cleanup {
			_ = os.Remove(tmpPath)
		}
	}()
	if _, err := tmp.Write(data); err != nil {
		_ = tmp.Close()
		return err
	}
	if err := tmp.Chmod(perm); err != nil {
		_ = tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	if err := os.Rename(tmpPath, dst); err != nil {
		return err
	}
	cleanup = false
	return nil
}

func inspectRawSubscription(raw string, isEn bool) inspectConfigResult {
	cleaned := strings.TrimSpace(stripUTF8BOM(raw))
	if cleaned == "" {
		return inspectConfigResult{
			Valid: false,
			Error: localizeText(isEn, "Profile content is empty", "配置文件内容为空"),
		}
	}

	var root map[string]any
	convertedYaml := ""

	if parsed, err := parseClashYAMLMap(cleaned); err == nil && hasValidNodesOrProviders(parsed) {
		root = parsed
	} else {
		if converted, convErr := tryConvertShareLinksToClashYAML(cleaned, isEn); convErr == nil && converted != "" {
			if parsedConv, parseErr := parseClashYAMLMap(converted); parseErr == nil && hasValidNodesOrProviders(parsedConv) {
				root = parsedConv
				convertedYaml = converted
			}
		}
		if root == nil {
			if err != nil {
				return inspectConfigResult{
					Valid: false,
					Error: localizeText(isEn, fmt.Sprintf("YAML parse failed: %v", err), fmt.Sprintf("YAML 语法解析失败：%v", err)),
				}
			}
			return inspectConfigResult{
				Valid: false,
				Error: localizeText(isEn, "No valid proxies or proxy-providers found in config", "未在配置中找到有效代理节点（proxies 或 proxy-providers）"),
			}
		}
	}

	nodeCount, groupCount, proxiesMap, groupOrder, leafOrder := extractPreview(root, isEn)
	return inspectConfigResult{
		Valid:         true,
		ConvertedYaml: convertedYaml,
		NodeCount:     nodeCount,
		GroupCount:    groupCount,
		Proxies:       proxiesMap,
		GroupOrder:    groupOrder,
		LeafOrder:     leafOrder,
	}
}

func localizeText(isEn bool, en, zh string) string {
	if isEn {
		return en
	}
	return zh
}

func parseClashYAMLMap(raw string) (map[string]any, error) {
	var doc any
	if err := yaml.Unmarshal([]byte(raw), &doc); err != nil {
		return nil, err
	}
	m, ok := doc.(map[string]any)
	if !ok || m == nil {
		return nil, fmt.Errorf("root node must be a YAML mapping")
	}
	return m, nil
}

func hasValidNodesOrProviders(root map[string]any) bool {
	if rawProxies, ok := root["proxies"].([]any); ok && len(rawProxies) > 0 {
		return true
	}
	if rawProviders, ok := root["proxy-providers"].(map[string]any); ok && len(rawProviders) > 0 {
		return true
	}
	return false
}

func tryDecodeBase64Text(raw string) (string, bool) {
	compact := strings.Map(func(r rune) rune {
		switch r {
		case ' ', '\t', '\r', '\n':
			return -1
		default:
			return r
		}
	}, raw)
	if compact == "" {
		return "", false
	}
	encodings := []*base64.Encoding{
		base64.StdEncoding,
		base64.RawStdEncoding,
		base64.URLEncoding,
		base64.RawURLEncoding,
	}
	for _, enc := range encodings {
		if b, err := enc.DecodeString(compact); err == nil && len(b) > 0 {
			return string(b), true
		}
	}
	return "", false
}

func isTruthyQueryFlag(val string) bool {
	switch strings.ToLower(strings.TrimSpace(val)) {
	case "1", "true", "yes":
		return true
	default:
		return false
	}
}

func getQueryCI(query url.Values, keys ...string) string {
	for _, want := range keys {
		if v := strings.TrimSpace(query.Get(want)); v != "" {
			return v
		}
	}
	for _, want := range keys {
		for k, vals := range query {
			if strings.EqualFold(k, want) {
				for _, v := range vals {
					if trimmed := strings.TrimSpace(v); trimmed != "" {
						return trimmed
					}
				}
			}
		}
	}
	return ""
}

// normalizeShareLinkLine converts Shadowrocket-style vless:// and vmess:// URIs
// (e.g. base64(auto:uuid@host:port)?remarks=...&peer=...&tls=1&xtls=2) into standard
// Xray/V2Ray share URIs so Mihomo's ConvertsV2Ray parses userinfo, host, SNI, flow,
// transport, and extra flags cleanly.
func normalizeShareLinkLine(line string) (string, map[string]any) {
	trimmed := strings.TrimSpace(line)
	scheme, rest, found := strings.Cut(trimmed, "://")
	if !found {
		return line, nil
	}
	scheme = strings.ToLower(strings.TrimSpace(scheme))
	if scheme != "vless" && scheme != "vmess" {
		return line, nil
	}

	beforeFrag, rawFragment, _ := strings.Cut(rest, "#")
	authority, rawQuery, _ := strings.Cut(beforeFrag, "?")

	if strings.Contains(authority, "@") {
		lastAt := strings.LastIndex(authority, "@")
		if slashIdx := strings.IndexByte(authority[lastAt+1:], '/'); slashIdx >= 0 {
			authority = authority[:lastAt+1+slashIdx]
		}
	} else if !strings.Contains(authority, ":") {
		decoded, ok := tryDecodeBase64Text(authority)
		if !ok && strings.HasSuffix(authority, "/") {
			decoded, ok = tryDecodeBase64Text(strings.TrimSuffix(authority, "/"))
		}
		if !ok || !strings.Contains(decoded, "@") {
			return line, nil
		}
		authority = strings.TrimSpace(decoded)
	}

	lastAt := strings.LastIndex(authority, "@")
	if lastAt <= 0 || lastAt == len(authority)-1 {
		return line, nil
	}

	userInfo := strings.TrimSpace(authority[:lastAt])
	hostPort := strings.TrimSuffix(strings.TrimSpace(authority[lastAt+1:]), "/")
	if userInfo == "" || hostPort == "" {
		return line, nil
	}

	uuid := userInfo
	cipherPrefix := ""
	if left, right, hasColon := strings.Cut(userInfo, ":"); hasColon && strings.TrimSpace(right) != "" {
		cipherPrefix = strings.TrimSpace(left)
		uuid = strings.TrimSpace(right)
	}

	var query url.Values
	if rawQuery != "" {
		query, _ = url.ParseQuery(rawQuery)
	}
	if query == nil {
		query = url.Values{}
	}

	fragment := rawFragment
	if unescaped, err := url.PathUnescape(rawFragment); err == nil {
		fragment = unescaped
	}
	if strings.TrimSpace(fragment) == "" {
		if remarks := getQueryCI(query, "remarks"); remarks != "" {
			fragment = remarks
		}
	}

	if scheme == "vmess" {
		if encVal := getQueryCI(query, "encryption"); encVal != "" {
			query.Set("encryption", encVal)
		} else if cipherPrefix != "" {
			query.Set("encryption", cipherPrefix)
		}
	} else if encVal := getQueryCI(query, "encryption"); encVal != "" {
		query.Set("encryption", encVal)
	}

	if sniVal := getQueryCI(query, "sni", "peer", "servername"); sniVal != "" {
		query.Set("sni", sniVal)
	}

	if pbk := getQueryCI(query, "pbk"); pbk != "" {
		if strings.Contains(pbk, " ") {
			pbk = strings.ReplaceAll(pbk, " ", "+")
		}
		query.Set("pbk", pbk)
	}
	if sid := getQueryCI(query, "sid"); sid != "" {
		query.Set("sid", sid)
	}

	securityVal := getQueryCI(query, "security")
	if securityVal != "" {
		query.Set("security", securityVal)
	} else if getQueryCI(query, "pbk") != "" {
		securityVal = "reality"
		query.Set("security", securityVal)
	} else if tlsVal := strings.ToLower(getQueryCI(query, "tls")); tlsVal == "1" || tlsVal == "true" {
		securityVal = "tls"
		query.Set("security", securityVal)
	}

	if fpVal := getQueryCI(query, "fp", "utls", "fingerprint"); fpVal != "" {
		query.Set("fp", fpVal)
	}

	if flowVal := getQueryCI(query, "flow"); flowVal != "" {
		query.Set("flow", flowVal)
	} else if scheme == "vless" {
		xtls := strings.ToLower(getQueryCI(query, "xtls"))
		if xtls == "2" {
			query.Set("flow", "xtls-rprx-vision")
		} else if strings.HasPrefix(xtls, "xtls-rprx-vision") {
			query.Set("flow", xtls)
		}
	}

	typeVal := getQueryCI(query, "type")
	if typeVal != "" {
		query.Set("type", typeVal)
	} else {
		switch strings.ToLower(getQueryCI(query, "obfs")) {
		case "none", "tcp":
			typeVal = "tcp"
		case "websocket", "ws":
			typeVal = "ws"
		case "grpc":
			typeVal = "grpc"
		case "http":
			typeVal = "http"
		case "h2":
			typeVal = "h2"
		case "httpupgrade":
			typeVal = "httpupgrade"
		case "xhttp", "splithttp":
			typeVal = "xhttp"
		}
		if typeVal != "" {
			query.Set("type", typeVal)
		}
	}

	if hostVal := getQueryCI(query, "host"); hostVal != "" {
		query.Set("host", hostVal)
	}
	if pathVal := getQueryCI(query, "path"); pathVal != "" {
		query.Set("path", pathVal)
	}
	if svcVal := getQueryCI(query, "serviceName"); svcVal != "" {
		query.Set("serviceName", svcVal)
	}

	if obfsParam := getQueryCI(query, "obfsParam"); obfsParam != "" {
		if strings.HasPrefix(obfsParam, "{") {
			var paramMap map[string]any
			if err := json.Unmarshal([]byte(obfsParam), &paramMap); err == nil {
				for k, v := range paramMap {
					valStr := strings.TrimSpace(asString(v))
					if valStr == "" {
						continue
					}
					switch strings.ToLower(k) {
					case "host":
						if getQueryCI(query, "host") == "" {
							query.Set("host", valStr)
						}
					case "path":
						if getQueryCI(query, "path") == "" {
							query.Set("path", valStr)
						}
					case "servicename":
						if getQueryCI(query, "serviceName") == "" {
							query.Set("serviceName", valStr)
						}
					}
				}
			}
		} else if strings.EqualFold(typeVal, "grpc") && getQueryCI(query, "serviceName") == "" {
			query.Set("serviceName", obfsParam)
		} else if getQueryCI(query, "host") == "" {
			query.Set("host", obfsParam)
		}
	}

	if strings.EqualFold(typeVal, "grpc") && getQueryCI(query, "serviceName") == "" {
		if p := getQueryCI(query, "path"); p != "" {
			query.Set("serviceName", strings.TrimPrefix(p, "/"))
		}
	}

	if _, _, err := net.SplitHostPort(hostPort); err != nil {
		defaultPort := "80"
		if securityVal != "" {
			defaultPort = "443"
		}
		cleanHost := strings.Trim(hostPort, "[]")
		hostPort = net.JoinHostPort(cleanHost, defaultPort)
	}

	var overrides map[string]any
	if isTruthyQueryFlag(getQueryCI(query, "allowInsecure", "insecure")) {
		if overrides == nil {
			overrides = make(map[string]any)
		}
		overrides["skip-cert-verify"] = true
	}
	if isTruthyQueryFlag(getQueryCI(query, "tfo")) {
		if overrides == nil {
			overrides = make(map[string]any)
		}
		overrides["tfo"] = true
	}

	canonical := (&url.URL{
		Scheme:   scheme,
		User:     url.User(uuid),
		Host:     hostPort,
		RawQuery: query.Encode(),
		Fragment: fragment,
	}).String()
	return canonical, overrides
}

func tryConvertShareLinksToClashYAML(raw string, isEn bool) (string, error) {
	normalizedRaw := stripUTF8BOM(raw)
	if !strings.Contains(normalizedRaw, "://") {
		if decoded, ok := tryDecodeBase64Text(normalizedRaw); ok {
			normalizedRaw = stripUTF8BOM(decoded)
		}
	}

	var proxies []map[string]any
	if strings.Contains(normalizedRaw, "://") {
		lines := strings.Split(normalizedRaw, "\n")
		proxies = make([]map[string]any, 0, len(lines))
		for _, rawLine := range lines {
			line := strings.TrimSpace(rawLine)
			if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, "//") {
				continue
			}
			normLine, overrides := normalizeShareLinkLine(line)
			converted, convErr := convert.ConvertsV2Ray([]byte(normLine))
			if convErr != nil || len(converted) == 0 {
				continue
			}
			for _, p := range converted {
				for k, v := range overrides {
					p[k] = v
				}
				proxies = append(proxies, p)
			}
		}
	}

	if len(proxies) == 0 {
		var err error
		proxies, err = convert.ConvertsV2Ray([]byte(raw))
		if err != nil || len(proxies) == 0 {
			if decoded, ok := tryDecodeBase64Text(raw); ok {
				proxies, err = convert.ConvertsV2Ray([]byte(stripUTF8BOM(decoded)))
			}
		}
		if err != nil || len(proxies) == 0 {
			return "", fmt.Errorf("no valid share links decoded")
		}
	}

	usedNames := make(map[string]struct{}, len(proxies))
	proxyNames := make([]string, 0, len(proxies))
	for i := range proxies {
		normalizeProxyItem(proxies[i])
		baseName := strings.TrimSpace(asString(proxies[i]["name"]))
		if baseName == "" {
			baseName = "Node"
		}
		uniqueName := baseName
		suffix := 2
		for {
			if _, exists := usedNames[uniqueName]; !exists {
				break
			}
			uniqueName = fmt.Sprintf("%s %d", baseName, suffix)
			suffix++
		}
		usedNames[uniqueName] = struct{}{}
		proxies[i]["name"] = uniqueName
		proxyNames = append(proxyNames, uniqueName)
	}

	doc := map[string]any{
		"mixed-port": 7890,
		"allow-lan":  false,
		"mode":       "rule",
		"log-level":  "info",
		"proxies":    proxies,
	}

	out, err := yaml.Marshal(doc)
	if err != nil {
		return "", err
	}
	return string(out), nil
}

func extractPreview(root map[string]any, isEn bool) (int, int, map[string]inspectProxyNode, []string, []string) {
	proxiesMap := map[string]inspectProxyNode{
		"DIRECT": {Name: "DIRECT", Type: "Direct"},
		"REJECT": {Name: "REJECT", Type: "Reject"},
	}
	var leafOrder []string

	if rawProxies, ok := root["proxies"].([]any); ok {
		for _, item := range rawProxies {
			m, ok := item.(map[string]any)
			if !ok {
				continue
			}
			normalizeProxyItem(m)
			name := strings.TrimSpace(asString(m["name"]))
			if name == "" {
				continue
			}
			pType := strings.TrimSpace(asString(m["type"]))
			if pType == "" {
				pType = "Unknown"
			}
			udp, _ := m["udp"].(bool)
			server := strings.TrimSpace(asString(m["server"]))
			port := asInt(m["port"])
			proxiesMap[name] = inspectProxyNode{
				Name:   name,
				Type:   pType,
				UDP:    udp,
				Server: server,
				Port:   port,
			}
			leafOrder = append(leafOrder, name)
		}
	}

	var groupOrder []string
	groupCount := 0
	if rawGroups, ok := root["proxy-groups"].([]any); ok {
		for _, item := range rawGroups {
			m, ok := item.(map[string]any)
			if !ok {
				continue
			}
			groupCount++
			name := strings.TrimSpace(asString(m["name"]))
			if name == "" {
				continue
			}
			rawType := strings.ToLower(strings.TrimSpace(asString(m["type"])))
			normalizedType := rawType
			switch rawType {
			case "", "select":
				normalizedType = "Selector"
			case "url-test":
				normalizedType = "URLTest"
			case "fallback":
				normalizedType = "Fallback"
			case "load-balance":
				normalizedType = "LoadBalance"
			case "relay":
				normalizedType = "Relay"
			}

			hidden, _ := m["hidden"].(bool)
			var members []string
			seenMember := make(map[string]struct{})
			if rawMembers, ok := m["proxies"].([]any); ok {
				for _, rm := range rawMembers {
					mn := asString(rm)
					if mn == "" {
						continue
					}
					if _, exists := seenMember[mn]; !exists {
						seenMember[mn] = struct{}{}
						members = append(members, mn)
					}
				}
			}

			if rawUse, ok := m["use"].([]any); ok && len(rawUse) > 0 && len(members) == 0 && len(leafOrder) == 0 {
				for _, p := range rawUse {
					providerName := asString(p)
					label := fmt.Sprintf("Provider: %s (%s)", providerName, localizeText(isEn, "loads on connect", "连接后加载"))
					members = append(members, label)
					proxiesMap[label] = inspectProxyNode{Name: label, Type: "Provider"}
				}
			}

			includeAll := asBool(m["include-all"]) || asBool(m["include-all-proxies"])
			if includeAll {
				var filterRe *regexp.Regexp
				var excludeRe *regexp.Regexp
				if f := asString(m["filter"]); f != "" {
					filterRe, _ = regexp.Compile(f)
				}
				if ef := asString(m["exclude-filter"]); ef != "" {
					excludeRe, _ = regexp.Compile(ef)
				}
				for _, leaf := range leafOrder {
					if filterRe != nil && !filterRe.MatchString(leaf) {
						continue
					}
					if excludeRe != nil && excludeRe.MatchString(leaf) {
						continue
					}
					if _, exists := seenMember[leaf]; !exists {
						seenMember[leaf] = struct{}{}
						members = append(members, leaf)
					}
				}
			}

			now := ""
			if len(members) > 0 {
				now = members[0]
			}
			proxiesMap[name] = inspectProxyNode{
				Name:   name,
				Type:   normalizedType,
				Now:    now,
				All:    members,
				Hidden: hidden,
				Icon:   asString(m["icon"]),
			}
			if !hidden && !strings.EqualFold(name, "GLOBAL") {
				groupOrder = append(groupOrder, name)
			}
		}
	}

	return len(leafOrder), groupCount, proxiesMap, groupOrder, leafOrder
}

func normalizeProxyItem(proxy map[string]any) {
	if proxy == nil {
		return
	}
	if server := strings.TrimSpace(asString(proxy["server"])); strings.Contains(server, "@") {
		if lastAt := strings.LastIndex(server, "@"); lastAt >= 0 && lastAt+1 < len(server) {
			userPart := strings.TrimSpace(server[:lastAt])
			hostPart := strings.TrimSpace(server[lastAt+1:])
			if hostPart != "" {
				proxy["server"] = hostPart
			}
			if strings.TrimSpace(asString(proxy["uuid"])) == "" && userPart != "" {
				if _, right, ok := strings.Cut(userPart, ":"); ok && strings.TrimSpace(right) != "" {
					proxy["uuid"] = strings.TrimSpace(right)
				} else {
					proxy["uuid"] = userPart
				}
			}
		}
	}
	if uuid := strings.TrimSpace(asString(proxy["uuid"])); strings.Contains(uuid, ":") {
		if _, right, ok := strings.Cut(uuid, ":"); ok && strings.TrimSpace(right) != "" {
			proxy["uuid"] = strings.TrimSpace(right)
		}
	}
	if portStr, ok := proxy["port"].(string); ok {
		if p, err := strconv.Atoi(strings.TrimSpace(portStr)); err == nil && p > 0 {
			proxy["port"] = p
		}
	}

	hasReality := false
	if realityOpts, ok := proxy["reality-opts"].(map[string]any); ok && len(realityOpts) > 0 {
		if pubKey := strings.TrimSpace(asString(realityOpts["public-key"])); pubKey != "" || len(realityOpts) > 0 {
			hasReality = true
		}
	}
	hasTransportTLS := hasReality
	for _, key := range []string{"shadow-tls-opts", "restls-opts", "jls-opts"} {
		if m, ok := proxy[key].(map[string]any); ok && len(m) > 0 {
			hasTransportTLS = true
			break
		}
	}

	if hasTransportTLS {
		proxy["tls"] = true
	}
	if hasReality {
		if strings.TrimSpace(asString(proxy["client-fingerprint"])) == "" {
			proxy["client-fingerprint"] = "chrome"
		}
	}
}

func ensureRuntimeGroupsAndRules(root map[string]any, isEn bool) {
	proxyNames := make([]string, 0)
	if rawProxies, ok := root["proxies"].([]any); ok {
		for _, item := range rawProxies {
			m, ok := item.(map[string]any)
			if !ok {
				continue
			}
			normalizeProxyItem(m)
			if name := strings.TrimSpace(asString(m["name"])); name != "" {
				proxyNames = append(proxyNames, name)
			}
		}
	}

	providerNames := make([]string, 0)
	if rawProviders, ok := root["proxy-providers"].(map[string]any); ok {
		for name := range rawProviders {
			trimmed := strings.TrimSpace(name)
			if trimmed != "" {
				providerNames = append(providerNames, trimmed)
			}
		}
	}

	// Ensure a minimal internal routing group exists at runtime when the YAML only defines proxies / providers
	rawGroups, _ := root["proxy-groups"].([]any)
	if len(rawGroups) == 0 && (len(proxyNames) > 0 || len(providerNames) > 0) {
		selectGroupName := localizeText(isEn, "Proxy", "节点选择")
		selectGroup := map[string]any{
			"name": selectGroupName,
			"type": "select",
		}
		if len(proxyNames) > 0 {
			members := make([]string, 0, len(proxyNames))
			members = append(members, proxyNames...)
			selectGroup["proxies"] = members
		} else {
			selectGroup["proxies"] = []string{"DIRECT"}
		}
		if len(providerNames) > 0 {
			selectGroup["use"] = providerNames
		}
		groupList := []any{selectGroup}
		root["proxy-groups"] = groupList
		rawGroups = groupList
	}

	// Ensure default routing rules exist when missing or empty
	if rawRules, _ := root["rules"].([]any); len(rawRules) == 0 {
		primaryGroup := ""
		for _, item := range rawGroups {
			m, ok := item.(map[string]any)
			if !ok {
				continue
			}
			name := strings.TrimSpace(asString(m["name"]))
			hidden, _ := m["hidden"].(bool)
			if name != "" && !hidden && !strings.EqualFold(name, "GLOBAL") {
				primaryGroup = name
				break
			}
		}
		if primaryGroup == "" {
			if len(proxyNames) > 0 {
				primaryGroup = proxyNames[0]
			} else {
				primaryGroup = "DIRECT"
			}
		}
		root["rules"] = []any{
			"IP-CIDR,127.0.0.0/8,DIRECT,no-resolve",
			"IP-CIDR,10.0.0.0/8,DIRECT,no-resolve",
			"IP-CIDR,172.16.0.0/12,DIRECT,no-resolve",
			"IP-CIDR,192.168.0.0/16,DIRECT,no-resolve",
			"GEOIP,CN,DIRECT",
			fmt.Sprintf("MATCH,%s", primaryGroup),
		}
	}
}

func buildRuntimeYAML(rawYaml string, opts runtimeBuildOptions, isEn bool) (string, error) {
	cleaned := strings.TrimSpace(stripUTF8BOM(rawYaml))
	root, err := parseClashYAMLMap(cleaned)
	if err != nil {
		return "", fmt.Errorf("%s", localizeText(isEn, fmt.Sprintf("YAML parse failed: %v", err), fmt.Sprintf("YAML 语法解析失败：%v", err)))
	}
	if !hasValidNodesOrProviders(root) {
		return "", fmt.Errorf("%s", localizeText(isEn, "No valid proxies or proxy-providers found in config", "未在配置中找到有效代理节点（proxies 或 proxy-providers）"))
	}

	mode := strings.ToLower(strings.TrimSpace(opts.Mode))
	if mode != "rule" && mode != "global" && mode != "direct" {
		mode = "rule"
	}
	mixedPort := opts.MixedPort
	if mixedPort < 1024 || mixedPort > 65535 {
		mixedPort = 7890
	}
	dnsMode := strings.ToLower(strings.TrimSpace(opts.DnsEnhancedMode))
	if dnsMode != "redir-host" {
		dnsMode = "fake-ip"
	}

	// 1. Hardened loopback-only API controller & core settings
	root["external-controller"] = opts.ControllerAddress
	root["secret"] = opts.ControllerSecret
	root["allow-lan"] = false
	root["mode"] = mode
	root["log-level"] = "info"
	root["ipv6"] = opts.Ipv6Enabled
	root["unified-delay"] = opts.UnifiedDelay
	root["mixed-port"] = mixedPort
	root["tcp-concurrent"] = true
	root["find-process-mode"] = "off"

	for _, key := range []string{
		"external-ui",
		"external-controller-tls",
		"external-controller-unix",
		"port",
		"socks-port",
		"redir-port",
		"tproxy-port",
	} {
		delete(root, key)
	}

	// 2. Profile persistence & normalize proxies / synthesize missing groups & rules
	root["profile"] = map[string]any{
		"store-selected": true,
		"store-fake-ip":  true,
	}
	ensureRuntimeGroupsAndRules(root, isEn)

	// 3. Geo data memory & auto-update
	if opts.LowMemoryMode {
		root["geodata-loader"] = "memconservative"
		root["geodata-mode"] = false
	} else {
		root["geodata-loader"] = "standard"
	}
	root["geo-auto-update"] = opts.GeoAutoUpdate
	root["geo-update-interval"] = 24

	// 4. Desktop TUN configuration (macOS/Windows use utun/wintun auto-route with mixed stack)
	if opts.DesktopTunMode {
		if opts.TunEnabled {
			tunCfg := map[string]any{
				"enable":                   true,
				"stack":                    "mixed",
				"mtu":                      1500,
				"inet4-address":            []string{"198.18.0.1/30"},
				"dns-hijack":               []string{"any:53", "tcp://any:53"},
				"auto-route":               true,
				"auto-detect-interface":    true,
				"strict-route":             false,
				"endpoint-independent-nat": true,
			}
			if opts.BypassLan {
				tunCfg["route-exclude-address"] = []string{
					"10.0.0.0/8",
					"172.16.0.0/12",
					"192.168.0.0/16",
					"169.254.0.0/16",
					"fc00::/7",
					"fe80::/10",
				}
			}
			if opts.Ipv6Enabled {
				tunCfg["inet6-address"] = []string{"fdfe:dcba:9876::1/126"}
			}
			root["tun"] = tunCfg
		} else {
			root["tun"] = map[string]any{"enable": false}
		}
	} else {
		tunCfg := map[string]any{
			"enable":                opts.TunEnabled,
			"stack":                 "gvisor",
			"mtu":                   9000,
			"inet4-address":         []string{"198.18.0.1/30"},
			"dns-hijack":            []string{"any:53", "tcp://any:53"},
			"auto-route":            false,
			"auto-detect-interface": false,
			"strict-route":          false,
		}
		if opts.Ipv6Enabled {
			tunCfg["inet6-address"] = []string{"fdfe:dcba:9876::1/126"}
		}
		root["tun"] = tunCfg
	}

	// 4.5 Domain Sniffer override
	root["sniffer"] = map[string]any{
		"enable":         opts.SnifferEnabled,
		"parse-pure-ip":  true,
		"sniff": map[string]any{
			"HTTP": map[string]any{
				"ports":                []any{80, "8080-8880"},
				"override-destination": true,
			},
			"TLS": map[string]any{
				"ports": []any{443, 8443},
			},
			"QUIC": map[string]any{
				"ports": []any{443, 8443},
			},
		},
	}

	// 5. DNS hardening
	existingDns, _ := root["dns"].(map[string]any)
	if existingDns == nil || !asBool(existingDns["enable"]) {
		dnsCfg := map[string]any{
			"enable":          true,
			"cache-algorithm": "arc",
			"ipv6":            opts.Ipv6Enabled,
			"enhanced-mode":   dnsMode,
			"fake-ip-range":   "198.18.0.1/16",
			"fake-ip-filter": []string{
				"*.lan",
				"*.local",
				"localhost.ptlogin2.qq.com",
				"+.msftconnecttest.com",
				"+.msftncsi.com",
				"time.*.com",
				"ntp.*.com",
				"+.pool.ntp.org",
			},
			"default-nameserver":      []string{"223.5.5.5", "119.29.29.29"},
			"proxy-server-nameserver": []string{"223.5.5.5", "119.29.29.29"},
			"nameserver":              []string{"223.5.5.5", "119.29.29.29"},
		}
		if dnsMode == "redir-host" {
			dnsCfg["respect-rules"] = true
			dnsCfg["fallback"] = []string{
				"https://1.1.1.1/dns-query",
				"https://8.8.8.8/dns-query",
			}
			dnsCfg["fallback-filter"] = map[string]any{
				"geoip":      true,
				"geoip-code": "CN",
				"ipcidr":     []string{"240.0.0.0/4", "0.0.0.0/32"},
			}
		}
		root["dns"] = dnsCfg
	} else {
		existingDns["ipv6"] = opts.Ipv6Enabled
		existingDns["enhanced-mode"] = dnsMode
		existingDns["fake-ip-range"] = "198.18.0.1/16"
		delete(existingDns, "listen")
		if _, ok := existingDns["cache-algorithm"]; !ok {
			existingDns["cache-algorithm"] = "arc"
		}
		if ns, ok := existingDns["default-nameserver"].([]any); !ok || len(ns) == 0 {
			existingDns["default-nameserver"] = []string{"223.5.5.5", "119.29.29.29"}
		}
		if psns, ok := existingDns["proxy-server-nameserver"].([]any); !ok || len(psns) == 0 {
			existingDns["proxy-server-nameserver"] = []string{"223.5.5.5", "119.29.29.29"}
		}
		fallbackList, _ := existingDns["fallback"].([]any)
		hasFallback := len(fallbackList) > 0
		nsList, _ := existingDns["nameserver"].([]any)
		hasForeignDoH := false
		for _, item := range nsList {
			lower := strings.ToLower(asString(item))
			if strings.Contains(lower, "1.1.1.1") ||
				strings.Contains(lower, "8.8.8.8") ||
				strings.Contains(lower, "8.8.4.4") ||
				strings.Contains(lower, "9.9.9.9") ||
				strings.Contains(lower, "dns.google") ||
				strings.Contains(lower, "cloudflare-dns.com") {
				hasForeignDoH = true
				break
			}
		}
		if (hasFallback || hasForeignDoH) && !asBool(existingDns["respect-rules"]) {
			existingDns["respect-rules"] = true
		}
	}

	// Inject discovered RFC1918 private LAN DNS servers so split-horizon corporate domains
	// resolve to their real internal IPs even in TUN + Fake-IP mode.
	if opts.BypassLan && len(opts.PrivateDNSServers) > 0 {
		if activeDns, ok := root["dns"].(map[string]any); ok && activeDns != nil {
			activeDns["nameserver"] = prependUniqueStrings(activeDns["nameserver"], opts.PrivateDNSServers)
			activeDns["default-nameserver"] = prependUniqueStrings(activeDns["default-nameserver"], opts.PrivateDNSServers)
			activeDns["direct-nameserver"] = prependUniqueStrings(activeDns["direct-nameserver"], opts.PrivateDNSServers)
		}
	}

	adBlockEnabled := opts.AdBlock != nil && opts.AdBlock.Enabled
	if opts.BypassLan || opts.BypassCn || adBlockEnabled {
		updatedRules, hasRules := extractRuleStrings(root["rules"])
		if hasRules || adBlockEnabled {
			modified := false

			if opts.BypassLan {
				hasLanCIDRRule := false
				hasResolvingGeoipLanRule := false
				for _, r := range updatedRules {
					upper := strings.ToUpper(strings.TrimSpace(r))
					if strings.Contains(upper, "IP-CIDR,192.168.0.0/16") {
						hasLanCIDRRule = true
					}
					if strings.HasPrefix(upper, "GEOIP,LAN,") && !strings.Contains(upper, "NO-RESOLVE") {
						hasResolvingGeoipLanRule = true
					}
				}
				if !hasLanCIDRRule {
					lanRules := []string{
						"IP-CIDR,127.0.0.0/8,DIRECT,no-resolve",
						"IP-CIDR,10.0.0.0/8,DIRECT,no-resolve",
						"IP-CIDR,172.16.0.0/12,DIRECT,no-resolve",
						"IP-CIDR,192.168.0.0/16,DIRECT,no-resolve",
					}
					updatedRules = append(lanRules, updatedRules...)
					modified = true
				}
				if !hasResolvingGeoipLanRule {
					insertIdx := len(updatedRules)
					for idx, r := range updatedRules {
						if strings.HasPrefix(strings.ToUpper(strings.TrimSpace(r)), "MATCH,") {
							insertIdx = idx
							break
						}
					}
					tail := append([]string{}, updatedRules[insertIdx:]...)
					updatedRules = append(updatedRules[:insertIdx], append([]string{"GEOIP,LAN,DIRECT"}, tail...)...)
					modified = true
				}
			}

			if opts.BypassCn {
				hasCnRule := false
				for _, r := range updatedRules {
					upper := strings.ToUpper(r)
					if strings.Contains(upper, "GEOIP,CN") ||
						strings.Contains(upper, "GEOSITE,CN") ||
						(strings.Contains(upper, "RULE-SET") &&
							(strings.Contains(upper, "CN") || strings.Contains(upper, "CHINA") || strings.Contains(upper, "DIRECT"))) {
						hasCnRule = true
						break
					}
				}
				if !hasCnRule {
					insertIdx := len(updatedRules)
					matchTarget := ""
					for idx, r := range updatedRules {
						trimmed := strings.TrimSpace(r)
						if strings.HasPrefix(strings.ToUpper(trimmed), "MATCH,") {
							insertIdx = idx
							if commaIdx := strings.IndexByte(trimmed, ','); commaIdx >= 0 && commaIdx+1 < len(trimmed) {
								matchTarget = strings.TrimSpace(trimmed[commaIdx+1:])
							}
							break
						}
					}
					cnRules := []string{
						"DOMAIN-SUFFIX,cn,DIRECT",
						"GEOSITE,cn,DIRECT",
					}
					if matchTarget != "" && !strings.EqualFold(matchTarget, "DIRECT") && !strings.EqualFold(matchTarget, "REJECT") {
						cnRules = append(cnRules, fmt.Sprintf("GEOSITE,geolocation-!cn,%s", matchTarget))
					}
					cnRules = append(cnRules, "GEOIP,CN,DIRECT")

					tail := append([]string{}, updatedRules[insertIdx:]...)
					updatedRules = append(updatedRules[:insertIdx], append(cnRules, tail...)...)
					modified = true
				}
			}

			if adBlockEnabled {
				updatedRules = applyAdBlockToRuntime(root, updatedRules, opts.AdBlock)
				modified = true
			}

			if modified {
				root["rules"] = updatedRules
			}
		}
	}

	outBytes, err := yaml.Marshal(root)
	if err != nil {
		return "", fmt.Errorf("marshal runtime yaml: %w", err)
	}
	return string(outBytes), nil
}

func resolveAdBlockPreset(name string) adBlockPresetSpec {
	key := strings.ToLower(strings.TrimSpace(name))
	if spec, ok := adBlockPresets[key]; ok {
		return spec
	}
	return adBlockPresets[adBlockDefaultPreset]
}

func resolveAdBlockAction(action string) string {
	if strings.EqualFold(strings.TrimSpace(action), "reject-drop") {
		return "REJECT-DROP"
	}
	return "REJECT"
}

func normalizeAdBlockAllowlist(raw []string) []string {
	if len(raw) == 0 {
		return nil
	}
	seen := make(map[string]struct{}, len(raw))
	out := make([]string, 0, len(raw))
	for _, entry := range raw {
		domain, ok := normalizeAdBlockDomain(entry)
		if !ok {
			continue
		}
		if _, exists := seen[domain]; exists {
			continue
		}
		seen[domain] = struct{}{}
		out = append(out, "+."+domain)
	}
	return out
}

func normalizeAdBlockDomain(raw string) (string, bool) {
	s := strings.ToLower(strings.TrimSpace(raw))
	if s == "" {
		return "", false
	}
	for i := 0; i < len(s); i++ {
		if s[i] == ' ' || s[i] == '\t' || s[i] == '\r' || s[i] == '\n' {
			return "", false
		}
	}
	if rest, ok := strings.CutPrefix(s, "https://"); ok {
		s = rest
	} else if rest, ok := strings.CutPrefix(s, "http://"); ok {
		s = rest
	}
	if cut := strings.IndexAny(s, "/?#"); cut >= 0 {
		s = s[:cut]
	}
	if host, port, hasColon := strings.Cut(s, ":"); hasColon {
		if port == "" || !isASCIIAllDigits(port) {
			return "", false
		}
		s = host
	}
	switch {
	case strings.HasPrefix(s, "+."):
		s = strings.TrimPrefix(s, "+.")
	case strings.HasPrefix(s, "*."):
		s = strings.TrimPrefix(s, "*.")
	case strings.HasPrefix(s, "."):
		s = strings.TrimPrefix(s, ".")
	}
	if s == "" || !strings.Contains(s, ".") || strings.HasPrefix(s, ".") || strings.HasSuffix(s, ".") || strings.Contains(s, "..") {
		return "", false
	}
	for i := 0; i < len(s); i++ {
		c := s[i]
		isLower := c >= 'a' && c <= 'z'
		isDigit := c >= '0' && c <= '9'
		if !isLower && !isDigit && c != '.' && c != '-' {
			return "", false
		}
	}
	return s, true
}

func isASCIIAllDigits(s string) bool {
	for i := 0; i < len(s); i++ {
		if s[i] < '0' || s[i] > '9' {
			return false
		}
	}
	return len(s) > 0
}

func isLeadingPrivateLanCIDRRule(rule string) bool {
	parts := strings.Split(rule, ",")
	if len(parts) < 3 {
		return false
	}
	if strings.ToUpper(strings.TrimSpace(parts[0])) != "IP-CIDR" {
		return false
	}
	if strings.ToUpper(strings.TrimSpace(parts[2])) != "DIRECT" {
		return false
	}
	_, ok := privateLanCIDRs[strings.TrimSpace(parts[1])]
	return ok
}

func isPomeloAdBlockRule(rule string) bool {
	lower := strings.ToLower(strings.TrimSpace(rule))
	return strings.HasPrefix(lower, "rule-set,"+adBlockProviderName+",") ||
		strings.Contains(lower, "(rule-set,"+adBlockProviderName+")")
}

func extractRuleStrings(raw any) ([]string, bool) {
	switch v := raw.(type) {
	case []any:
		out := make([]string, 0, len(v)+10)
		for _, r := range v {
			out = append(out, asString(r))
		}
		return out, true
	case []string:
		out := make([]string, len(v), len(v)+10)
		copy(out, v)
		return out, true
	default:
		return nil, false
	}
}

func applyAdBlockToRuntime(root map[string]any, rules []string, opts *adBlockOptions) []string {
	preset := resolveAdBlockPreset(opts.Preset)
	action := resolveAdBlockAction(opts.RejectAction)

	ruleSetURL := strings.TrimSpace(opts.RuleSetURL)
	if ruleSetURL == "" {
		ruleSetURL = preset.URL
	}
	ruleSetPath := strings.TrimSpace(opts.RuleSetPath)
	if ruleSetPath == "" {
		ruleSetPath = preset.Path
	}

	ruleProviders, ok := root["rule-providers"].(map[string]any)
	if !ok || ruleProviders == nil {
		ruleProviders = make(map[string]any)
		root["rule-providers"] = ruleProviders
	}
	ruleProviders[adBlockProviderName] = map[string]any{
		"type":     "http",
		"behavior": "domain",
		"format":   "mrs",
		"url":      ruleSetURL,
		"path":     ruleSetPath,
		"interval": adBlockDefaultInterval,
	}

	allowlist := normalizeAdBlockAllowlist(opts.Allowlist)
	var adBlockRule string
	if len(allowlist) > 0 {
		ruleProviders[adBlockAllowProviderName] = map[string]any{
			"type":     "inline",
			"behavior": "domain",
			"payload":  allowlist,
		}
		adBlockRule = fmt.Sprintf("AND,((RULE-SET,%s),(NOT,((RULE-SET,%s)))),%s", adBlockProviderName, adBlockAllowProviderName, action)
	} else {
		delete(ruleProviders, adBlockAllowProviderName)
		adBlockRule = fmt.Sprintf("RULE-SET,%s,%s", adBlockProviderName, action)
	}

	filtered := make([]string, 0, len(rules)+1)
	for _, r := range rules {
		if isPomeloAdBlockRule(r) {
			continue
		}
		filtered = append(filtered, r)
	}

	insertIdx := 0
	for insertIdx < len(filtered) && isLeadingPrivateLanCIDRRule(filtered[insertIdx]) {
		insertIdx++
	}

	out := make([]string, 0, len(filtered)+1)
	out = append(out, filtered[:insertIdx]...)
	out = append(out, adBlockRule)
	out = append(out, filtered[insertIdx:]...)
	return out
}

func prependUniqueStrings(existing any, items []string) []string {
	seen := make(map[string]struct{})
	out := make([]string, 0, len(items))
	appendUnique := func(raw string) {
		trimmed := strings.TrimSpace(raw)
		if trimmed == "" {
			return
		}
		key := strings.ToLower(trimmed)
		if _, ok := seen[key]; ok {
			return
		}
		seen[key] = struct{}{}
		out = append(out, trimmed)
	}
	for _, s := range items {
		appendUnique(s)
	}
	switch v := existing.(type) {
	case []string:
		for _, s := range v {
			appendUnique(s)
		}
	case []any:
		for _, raw := range v {
			appendUnique(asString(raw))
		}
	}
	return out
}

func asString(v any) string {
	switch x := v.(type) {
	case nil:
		return ""
	case string:
		return x
	case fmt.Stringer:
		return x.String()
	default:
		return fmt.Sprintf("%v", x)
	}
}

func asInt(v any) int {
	switch x := v.(type) {
	case int:
		return x
	case int64:
		return int(x)
	case uint64:
		return int(x)
	case float64:
		return int(x)
	case string:
		n, _ := strconv.Atoi(strings.TrimSpace(x))
		return n
	default:
		return 0
	}
}

func asBool(v any) bool {
	b, ok := v.(bool)
	return ok && b
}
