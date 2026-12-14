package main

import (
	"bufio"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"strings"
	"sync"
	"syscall"

	"github.com/pomelo/core"
)

type coreEvent struct {
	Event      string `json:"event"`
	Version    string `json:"version,omitempty"`
	Controller string `json:"controller,omitempty"`
	Message    string `json:"message,omitempty"`
	Enabled    *bool  `json:"enabled,omitempty"`
}

type coreCommand struct {
	Cmd    string `json:"cmd"`
	Enable bool   `json:"enable,omitempty"`
	Server string `json:"server,omitempty"`
	Bypass string `json:"bypass,omitempty"`
	Config string `json:"config,omitempty"`
}

var stdoutMu sync.Mutex

func emitJSON(v any) {
	data, err := json.Marshal(v)
	if err != nil {
		return
	}
	stdoutMu.Lock()
	defer stdoutMu.Unlock()
	_, _ = os.Stdout.Write(data)
	_, _ = os.Stdout.WriteString("\n")
}

func emitEvent(ev coreEvent) {
	emitJSON(ev)
}

func parseCommandLine(line string) (coreCommand, error) {
	var cmd coreCommand
	trimmed := strings.TrimSpace(line)
	if trimmed == "" {
		return cmd, fmt.Errorf("empty command line")
	}
	if err := json.Unmarshal([]byte(trimmed), &cmd); err != nil {
		return cmd, err
	}
	cmd.Cmd = strings.ToLower(strings.TrimSpace(cmd.Cmd))
	return cmd, nil
}

type sysProxyManager struct {
	mu       sync.Mutex
	active   bool
	snapshot *SysProxySnapshot
}

func (m *sysProxyManager) enable(server, bypass string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.active {
		_ = disableSystemProxy(m.snapshot)
		m.active = false
		m.snapshot = nil
	}
	snap, err := enableSystemProxy(server, bypass)
	if err != nil {
		return err
	}
	m.snapshot = snap
	m.active = true
	return nil
}

func (m *sysProxyManager) disable() error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if !m.active {
		return nil
	}
	err := disableSystemProxy(m.snapshot)
	m.snapshot = nil
	m.active = false
	return err
}

func main() {
	os.Exit(runCLI(os.Args[1:], os.Stdin))
}

func runCLI(args []string, stdin io.Reader) int {
	if len(args) == 0 {
		fmt.Fprintln(os.Stderr, "usage: pomelo-core <version|is-admin|validate|inspect-config|build-runtime|sysproxy|run> [flags]")
		return 2
	}

	sub := args[0]
	rest := args[1:]

	switch sub {
	case "version":
		emitJSON(map[string]string{"version": core.GetVersion()})
		return 0

	case "is-admin":
		emitJSON(map[string]bool{"isAdmin": isElevated()})
		return 0

	case "validate":
		return cmdValidate(rest)

	case "inspect-config":
		return cmdInspectConfig(rest, stdin)

	case "build-runtime":
		return cmdBuildRuntime(rest)

	case "sysproxy":
		return cmdSysProxy(rest)

	case "run":
		return cmdRun(rest, stdin)

	default:
		fmt.Fprintf(os.Stderr, "unknown subcommand %q\n", sub)
		return 2
	}
}

func cmdValidate(args []string) int {
	fs := flag.NewFlagSet("validate", flag.ContinueOnError)
	home := fs.String("home", "", "mihomo home directory")
	configPath := fs.String("config", "", "YAML config file path")
	if err := fs.Parse(args); err != nil {
		return 2
	}
	if strings.TrimSpace(*configPath) == "" {
		fmt.Fprintln(os.Stderr, "--config is required")
		return 2
	}
	if errMsg := core.ValidateConfig(*home, *configPath); errMsg != "" {
		fmt.Fprintln(os.Stderr, errMsg)
		return 1
	}
	return 0
}

func cmdSysProxy(args []string) int {
	if len(args) == 0 {
		fmt.Fprintln(os.Stderr, "usage: pomelo-core sysproxy <set|clear> [flags]")
		return 2
	}
	action := args[0]
	rest := args[1:]

	switch action {
	case "set":
		fs := flag.NewFlagSet("sysproxy set", flag.ContinueOnError)
		server := fs.String("server", "", "proxy host:port")
		bypass := fs.String("bypass", DefaultBypassList, "proxy bypass list")
		if err := fs.Parse(rest); err != nil {
			return 2
		}
		if _, err := enableSystemProxy(*server, *bypass); err != nil {
			fmt.Fprintln(os.Stderr, err)
			return 1
		}
		return 0

	case "clear":
		fs := flag.NewFlagSet("sysproxy clear", flag.ContinueOnError)
		onlyLoopback := fs.Bool("only-loopback", false, "only clear active proxies pointing to loopback addresses")
		if err := fs.Parse(rest); err != nil {
			return 2
		}
		var clearErr error
		if *onlyLoopback {
			clearErr = clearLoopbackSystemProxy()
		} else {
			clearErr = disableSystemProxy(nil)
		}
		if clearErr != nil {
			fmt.Fprintln(os.Stderr, clearErr)
			return 1
		}
		return 0

	default:
		fmt.Fprintf(os.Stderr, "unknown sysproxy action %q\n", action)
		return 2
	}
}

func cmdRun(args []string, stdin io.Reader) int {
	fs := flag.NewFlagSet("run", flag.ContinueOnError)
	home := fs.String("home", "", "mihomo home directory")
	configPath := fs.String("config", "", "runtime YAML config path")
	controller := fs.String("controller", "", "external-controller address")
	secret := fs.String("secret", "", "external-controller secret")
	sysProxyAddr := fs.String("sysproxy", "", "system proxy host:port to enable on start")
	sysProxyBypass := fs.String("sysproxy-bypass", DefaultBypassList, "system proxy bypass list")
	watchStdin := fs.Bool("watch-stdin", false, "exit cleanly when stdin reaches EOF and accept JSON commands")

	if err := fs.Parse(args); err != nil {
		return 2
	}
	if strings.TrimSpace(*home) == "" || strings.TrimSpace(*configPath) == "" {
		emitEvent(coreEvent{Event: "error", Message: "--home and --config are required"})
		return 2
	}

	if err := core.Start(*home, *configPath, *controller, *secret, 0); err != nil {
		emitEvent(coreEvent{Event: "error", Message: err.Error()})
		return 1
	}

	proxyMgr := &sysProxyManager{}
	defer func() {
		_ = core.Stop()
		_ = proxyMgr.disable()
	}()

	if strings.TrimSpace(*sysProxyAddr) != "" {
		if err := proxyMgr.enable(strings.TrimSpace(*sysProxyAddr), *sysProxyBypass); err != nil {
			emitEvent(coreEvent{Event: "error", Message: err.Error()})
			return 1
		}
	}

	emitEvent(coreEvent{
		Event:      "connected",
		Version:    core.GetVersion(),
		Controller: *controller,
	})

	sigCh := make(chan os.Signal, 2)
	signal.Notify(sigCh, os.Interrupt, syscall.SIGTERM)
	defer signal.Stop(sigCh)

	doneCh := make(chan struct{})
	if *watchStdin && stdin != nil {
		go func() {
			defer close(doneCh)
			scanner := bufio.NewScanner(stdin)
			scanner.Buffer(make([]byte, 0, 4096), 64*1024)
			for scanner.Scan() {
				line := strings.TrimSpace(scanner.Text())
				if line == "" {
					continue
				}
				cmd, err := parseCommandLine(line)
				if err != nil {
					emitEvent(coreEvent{Event: "error", Message: fmt.Sprintf("invalid command: %v", err)})
					continue
				}
				switch cmd.Cmd {
				case "stop":
					return
				case "sysproxy":
					if cmd.Enable {
						bypass := cmd.Bypass
						if bypass == "" {
							bypass = *sysProxyBypass
						}
						if err := proxyMgr.enable(strings.TrimSpace(cmd.Server), bypass); err != nil {
							emitEvent(coreEvent{Event: "error", Message: err.Error()})
							continue
						}
					} else {
						if err := proxyMgr.disable(); err != nil {
							emitEvent(coreEvent{Event: "error", Message: err.Error()})
							continue
						}
					}
					enabled := cmd.Enable
					emitEvent(coreEvent{Event: "sysproxy", Enabled: &enabled})
				case "reload":
					if strings.TrimSpace(cmd.Config) == "" {
						emitEvent(coreEvent{Event: "reload_error", Message: "reload command requires config path"})
						continue
					}
					if err := core.ReloadConfig(cmd.Config); err != nil {
						emitEvent(coreEvent{Event: "reload_error", Message: err.Error()})
						continue
					}
					emitEvent(coreEvent{Event: "reloaded"})
				default:
					emitEvent(coreEvent{Event: "error", Message: fmt.Sprintf("unknown command %q", cmd.Cmd)})
				}
			}
		}()
	}

	select {
	case <-sigCh:
	case <-doneCh:
	}

	_ = core.Stop()
	_ = proxyMgr.disable()
	emitEvent(coreEvent{Event: "stopped"})
	return 0
}
