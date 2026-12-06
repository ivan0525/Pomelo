package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestParseCommandLine(t *testing.T) {
	cmd, err := parseCommandLine(`{"cmd":"SYSPROXY","enable":true,"server":"127.0.0.1:7890"}`)
	if err != nil {
		t.Fatalf("unexpected parse error: %v", err)
	}
	if cmd.Cmd != "sysproxy" || !cmd.Enable || cmd.Server != "127.0.0.1:7890" {
		t.Fatalf("unexpected parsed command: %+v", cmd)
	}

	if _, err := parseCommandLine("   "); err == nil {
		t.Fatal("expected error for blank line")
	}
	if _, err := parseCommandLine("{bad json"); err == nil {
		t.Fatal("expected error for invalid json")
	}
}

func TestDefaultBypassListContainsLocalRanges(t *testing.T) {
	for _, token := range []string{"localhost", "127.*", "192.168.*", "<local>"} {
		if !strings.Contains(DefaultBypassList, token) {
			t.Fatalf("DefaultBypassList missing %q: %s", token, DefaultBypassList)
		}
	}
}

func TestValidateCommand(t *testing.T) {
	dir := t.TempDir()
	validPath := filepath.Join(dir, "valid.yaml")
	validYAML := `
mixed-port: 7890
mode: rule
proxies:
  - name: "test"
    type: ss
    server: 1.2.3.4
    port: 443
    cipher: aes-128-gcm
    password: pass
rules:
  - MATCH,DIRECT
`
	if err := os.WriteFile(validPath, []byte(validYAML), 0o600); err != nil {
		t.Fatalf("write valid yaml: %v", err)
	}
	if code := cmdValidate([]string{"--home", dir, "--config", validPath}); code != 0 {
		t.Fatalf("expected exit code 0 for valid yaml, got %d", code)
	}

	invalidPath := filepath.Join(dir, "invalid.yaml")
	if err := os.WriteFile(invalidPath, []byte(":\n\t[invalid"), 0o600); err != nil {
		t.Fatalf("write invalid yaml: %v", err)
	}
	if code := cmdValidate([]string{"--home", dir, "--config", invalidPath}); code == 0 {
		t.Fatalf("expected non-zero exit code for invalid yaml")
	}

	if code := cmdValidate([]string{"--home", dir}); code != 2 {
		t.Fatalf("expected exit code 2 when --config missing, got %d", code)
	}
}
