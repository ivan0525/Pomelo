//go:build windows

package main

import (
	"fmt"
	"strings"
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

const (
	// DefaultBypassList matches standard Windows proxy bypass exclusions for local traffic.
	DefaultBypassList = "localhost;127.*;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;172.21.*;172.22.*;172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;172.28.*;172.29.*;172.30.*;172.31.*;192.168.*;<local>"

	internetSettingsKeyPath       = `Software\Microsoft\Windows\CurrentVersion\Internet Settings`
	internetOptionSettingsChanged = 39
	internetOptionRefresh         = 37
)

var (
	modWininet            = windows.NewLazySystemDLL("wininet.dll")
	procInternetSetOption = modWininet.NewProc("InternetSetOptionW")
)

// SysProxySnapshot captures prior Internet Settings registry values so they can be restored cleanly.
type SysProxySnapshot struct {
	HasEnable   bool
	ProxyEnable uint32

	HasServer   bool
	ProxyServer string

	HasOverride   bool
	ProxyOverride string
}

func discoverPrivateDNSServers() []string {
	return nil
}

func isElevated() bool {
	var token windows.Token
	err := windows.OpenProcessToken(windows.CurrentProcess(), windows.TOKEN_QUERY, &token)
	if err != nil {
		return false
	}
	defer token.Close()
	return token.IsElevated()
}

func notifyInternetSettingsChanged() {
	if err := modWininet.Load(); err != nil {
		return
	}
	_, _, _ = procInternetSetOption.Call(0, uintptr(internetOptionSettingsChanged), 0, 0)
	_, _, _ = procInternetSetOption.Call(0, uintptr(internetOptionRefresh), 0, 0)
	// Also ignore syscall.Errno return; WinINet returns TRUE on success.
	_ = unsafe.Sizeof(syscall.Handle(0))
}

func readSysProxySnapshot(k registry.Key) *SysProxySnapshot {
	snap := &SysProxySnapshot{}
	if v, _, err := k.GetIntegerValue("ProxyEnable"); err == nil {
		snap.HasEnable = true
		snap.ProxyEnable = uint32(v)
	}
	if v, _, err := k.GetStringValue("ProxyServer"); err == nil {
		snap.HasServer = true
		snap.ProxyServer = v
	}
	if v, _, err := k.GetStringValue("ProxyOverride"); err == nil {
		snap.HasOverride = true
		snap.ProxyOverride = v
	}
	return snap
}

func enableSystemProxy(server, bypass string) (*SysProxySnapshot, error) {
	if server == "" {
		return nil, fmt.Errorf("system proxy server address must not be empty")
	}
	if bypass == "" {
		bypass = DefaultBypassList
	}

	k, _, err := registry.CreateKey(
		registry.CURRENT_USER,
		internetSettingsKeyPath,
		registry.QUERY_VALUE|registry.SET_VALUE,
	)
	if err != nil {
		return nil, fmt.Errorf("open Internet Settings registry key: %w", err)
	}
	defer k.Close()

	prev := readSysProxySnapshot(k)

	if err := k.SetDWordValue("ProxyEnable", 1); err != nil {
		return nil, fmt.Errorf("set ProxyEnable: %w", err)
	}
	if err := k.SetStringValue("ProxyServer", server); err != nil {
		return nil, fmt.Errorf("set ProxyServer: %w", err)
	}
	if err := k.SetStringValue("ProxyOverride", bypass); err != nil {
		return nil, fmt.Errorf("set ProxyOverride: %w", err)
	}

	notifyInternetSettingsChanged()
	return prev, nil
}

func disableSystemProxy(prev *SysProxySnapshot) error {
	k, err := registry.OpenKey(
		registry.CURRENT_USER,
		internetSettingsKeyPath,
		registry.QUERY_VALUE|registry.SET_VALUE,
	)
	if err != nil {
		return fmt.Errorf("open Internet Settings registry key: %w", err)
	}
	defer k.Close()

	if prev == nil {
		if err := k.SetDWordValue("ProxyEnable", 0); err != nil {
			return fmt.Errorf("clear ProxyEnable: %w", err)
		}
		notifyInternetSettingsChanged()
		return nil
	}

	if prev.HasEnable {
		if err := k.SetDWordValue("ProxyEnable", prev.ProxyEnable); err != nil {
			return fmt.Errorf("restore ProxyEnable: %w", err)
		}
	} else {
		_ = k.DeleteValue("ProxyEnable")
	}

	if prev.HasServer {
		if err := k.SetStringValue("ProxyServer", prev.ProxyServer); err != nil {
			return fmt.Errorf("restore ProxyServer: %w", err)
		}
	} else {
		_ = k.DeleteValue("ProxyServer")
	}

	if prev.HasOverride {
		if err := k.SetStringValue("ProxyOverride", prev.ProxyOverride); err != nil {
			return fmt.Errorf("restore ProxyOverride: %w", err)
		}
	} else {
		_ = k.DeleteValue("ProxyOverride")
	}

	notifyInternetSettingsChanged()
	return nil
}

func clearLoopbackSystemProxy() error {
	k, err := registry.OpenKey(
		registry.CURRENT_USER,
		internetSettingsKeyPath,
		registry.QUERY_VALUE|registry.SET_VALUE,
	)
	if err != nil {
		return nil
	}
	defer k.Close()

	enabled, _, err := k.GetIntegerValue("ProxyEnable")
	if err != nil || enabled == 0 {
		return nil
	}
	server, _, err := k.GetStringValue("ProxyServer")
	if err != nil {
		return nil
	}
	lower := strings.ToLower(strings.TrimSpace(server))
	if strings.Contains(lower, "127.0.0.1") || strings.Contains(lower, "localhost") {
		if err := k.SetDWordValue("ProxyEnable", 0); err != nil {
			return fmt.Errorf("clear loopback ProxyEnable: %w", err)
		}
		notifyInternetSettingsChanged()
	}
	return nil
}
