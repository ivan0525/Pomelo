//go:build !windows && !darwin

package main

// DefaultBypassList matches standard Windows proxy bypass exclusions for local traffic.
const DefaultBypassList = "localhost;127.*;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;172.21.*;172.22.*;172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;172.28.*;172.29.*;172.30.*;172.31.*;192.168.*;<local>"

// SysProxySnapshot captures prior Internet Settings registry values on Windows.
type SysProxySnapshot struct {
	HasEnable     bool
	ProxyEnable   uint32
	HasServer     bool
	ProxyServer   string
	HasOverride   bool
	ProxyOverride string
}

func discoverPrivateDNSServers() []string {
	return nil
}

func isElevated() bool {
	return false
}

func enableSystemProxy(server, bypass string) (*SysProxySnapshot, error) {
	return nil, nil
}

func disableSystemProxy(prev *SysProxySnapshot) error {
	return nil
}

func clearLoopbackSystemProxy() error {
	return nil
}
