package core

import (
	"fmt"
	"os"
	"path/filepath"
	"sync"

	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub"
	"github.com/metacubex/mihomo/hub/executor"
)

var (
	coreMu  sync.Mutex
	running bool
)

// GetVersion returns the embedded mihomo core version string.
func GetVersion() string {
	return constant.Version
}

// IsRunning reports whether the mihomo core is currently active.
func IsRunning() bool {
	coreMu.Lock()
	defer coreMu.Unlock()
	return running
}

// Start initializes and starts the mihomo core.
// If tunFd > 0, it binds mihomo's TUN listener directly to the OS-provided file descriptor
// (from Android VpnService.Builder.establish() or iOS NEPacketTunnelProvider utun).
func Start(homeDir, configPath, controllerAddr, secret string, tunFd int) error {
	coreMu.Lock()
	defer coreMu.Unlock()

	if running {
		executor.Shutdown()
		running = false
	}

	if homeDir == "" {
		return fmt.Errorf("homeDir must not be empty")
	}
	if err := os.MkdirAll(homeDir, 0o755); err != nil {
		return fmt.Errorf("create homeDir failed: %w", err)
	}

	rawBytes, err := os.ReadFile(configPath)
	if err != nil {
		return fmt.Errorf("read config failed: %w", err)
	}

	constant.SetHomeDir(homeDir)
	constant.SetConfig(configPath)

	options := make([]hub.Option, 0, 3)
	if controllerAddr != "" {
		options = append(options, hub.WithExternalController(controllerAddr))
	}
	if secret != "" {
		options = append(options, hub.WithSecret(secret))
	}
	if tunFd > 0 {
		options = append(options, func(cfg *config.Config) {
			if cfg.General != nil {
				cfg.General.Tun.Enable = true
				cfg.General.Tun.FileDescriptor = tunFd
				cfg.General.Tun.AutoRoute = false
				cfg.General.Tun.AutoDetectInterface = false
			}
		})
	}

	if err := hub.Parse(rawBytes, options...); err != nil {
		return fmt.Errorf("mihomo hub.Parse failed: %w", err)
	}

	running = true
	return nil
}

// ReloadConfig hot-reloads a new configuration file while mihomo is running.
func ReloadConfig(configPath string) error {
	coreMu.Lock()
	defer coreMu.Unlock()

	if !running {
		return fmt.Errorf("mihomo core is not running")
	}

	cfg, err := executor.ParseWithPath(configPath)
	if err != nil {
		return fmt.Errorf("parse config failed: %w", err)
	}
	constant.SetConfig(configPath)
	executor.ApplyConfig(cfg, true)
	return nil
}

// Stop gracefully shuts down the mihomo core and releases memory.
func Stop() error {
	coreMu.Lock()
	defer coreMu.Unlock()

	if !running {
		return nil
	}

	executor.Shutdown()
	running = false
	ForceGC()
	return nil
}

// ValidateConfig checks whether a YAML configuration file can be parsed by mihomo.
// Returns an empty string when valid, or an error description when invalid.
func ValidateConfig(homeDir, configPath string) string {
	coreMu.Lock()
	defer coreMu.Unlock()

	if homeDir != "" {
		_ = os.MkdirAll(homeDir, 0o755)
		constant.SetHomeDir(homeDir)
	}

	absPath, err := filepath.Abs(configPath)
	if err != nil {
		return fmt.Sprintf("invalid config path: %v", err)
	}

	rawBytes, err := os.ReadFile(absPath)
	if err != nil {
		return fmt.Sprintf("read config failed: %v", err)
	}

	rawConfig, err := config.UnmarshalRawConfig(rawBytes)
	if err != nil {
		return err.Error()
	}
	rawConfig.Profile.StoreFakeIP = false
	if _, err := config.ParseRawConfig(rawConfig); err != nil {
		return err.Error()
	}
	return ""
}
