package main

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/nekomimist/neft/internal/search"
	"github.com/nekomimist/neft/internal/version"
)

func TestRunExitCodes(t *testing.T) {
	orgDir := t.TempDir()
	writeFile(t, filepath.Join(orgDir, "20260101T000000--alpha-note__tag.org"), "needle\n")

	tests := []struct {
		name     string
		args     []string
		wantCode int
	}{
		{
			name:     "no args",
			args:     nil,
			wantCode: 2,
		},
		{
			name:     "unknown subcommand",
			args:     []string{"index"},
			wantCode: 2,
		},
		{
			name:     "unsupported format",
			args:     []string{"search", "--format=yaml", "--root=" + orgDir},
			wantCode: 1,
		},
		{
			name:     "missing root",
			args:     []string{"search", "--query=x"},
			wantCode: 1,
		},
		{
			name:     "unknown flag",
			args:     []string{"search", "--nope=1", "--root=" + orgDir},
			wantCode: 1,
		},
		{
			name:     "valid search",
			args:     []string{"search", "--query=needle", "--root=" + orgDir},
			wantCode: 0,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			var stdout, stderr bytes.Buffer
			code := run(tt.args, &stdout, &stderr)
			if code != tt.wantCode {
				t.Fatalf("run(%v) = %d, want %d (stderr: %s)", tt.args, code, tt.wantCode, stderr.String())
			}
		})
	}
}

func TestRunUnsupportedFormatReportsReason(t *testing.T) {
	orgDir := t.TempDir()
	var stdout, stderr bytes.Buffer
	code := run([]string{"search", "--format=yaml", "--root=" + orgDir}, &stdout, &stderr)
	if code != 1 {
		t.Fatalf("code = %d, want 1", code)
	}
	if !strings.Contains(stderr.String(), "unsupported format") {
		t.Fatalf("stderr = %q, want it to mention unsupported format", stderr.String())
	}
}

func TestRunUnknownSubcommandPrintsUsage(t *testing.T) {
	var stdout, stderr bytes.Buffer
	code := run(nil, &stdout, &stderr)
	if code != 2 {
		t.Fatalf("code = %d, want 2", code)
	}
	if !strings.Contains(stderr.String(), "usage: neft search") {
		t.Fatalf("stderr = %q, want usage text", stderr.String())
	}
}

func TestRunValidSearchWritesJSONToStdout(t *testing.T) {
	orgDir := t.TempDir()
	writeFile(t, filepath.Join(orgDir, "20260101T000000--alpha-note__tag.org"), "needle\n")

	var stdout, stderr bytes.Buffer
	code := run([]string{"search", "--query=needle", "--root=" + orgDir}, &stdout, &stderr)
	if code != 0 {
		t.Fatalf("code = %d, want 0 (stderr: %s)", code, stderr.String())
	}
	if stderr.Len() != 0 {
		t.Fatalf("stderr = %q, want empty", stderr.String())
	}
	if !strings.Contains(stdout.String(), `"protocol":2`) {
		t.Fatalf("stdout = %q, want protocol field", stdout.String())
	}
}

func TestRunVersionTextFormat(t *testing.T) {
	var stdout, stderr bytes.Buffer
	code := run([]string{"version"}, &stdout, &stderr)
	if code != 0 {
		t.Fatalf("code = %d, want 0 (stderr: %s)", code, stderr.String())
	}
	if !strings.Contains(stdout.String(), "neft ") {
		t.Fatalf("stdout = %q, want it to contain %q", stdout.String(), "neft ")
	}
	wantProtocol := "protocol " + strconv.Itoa(search.ProtocolVersion)
	if !strings.Contains(stdout.String(), wantProtocol) {
		t.Fatalf("stdout = %q, want it to contain %q", stdout.String(), wantProtocol)
	}
}

func TestRunVersionJSONFormat(t *testing.T) {
	var stdout, stderr bytes.Buffer
	code := run([]string{"version", "--format=json"}, &stdout, &stderr)
	if code != 0 {
		t.Fatalf("code = %d, want 0 (stderr: %s)", code, stderr.String())
	}
	var got struct {
		Version  string `json:"version"`
		Protocol int    `json:"protocol"`
	}
	if err := json.Unmarshal(stdout.Bytes(), &got); err != nil {
		t.Fatalf("decoding stdout %q: %v", stdout.String(), err)
	}
	if got.Protocol != search.ProtocolVersion {
		t.Fatalf("protocol = %d, want %d", got.Protocol, search.ProtocolVersion)
	}
	if got.Version == "" {
		t.Fatal("version = \"\", want non-empty")
	}
}

func TestRunVersionUnsupportedFormat(t *testing.T) {
	var stdout, stderr bytes.Buffer
	code := run([]string{"version", "--format=xml"}, &stdout, &stderr)
	if code != 1 {
		t.Fatalf("code = %d, want 1", code)
	}
	if !strings.Contains(stderr.String(), "unsupported format") {
		t.Fatalf("stderr = %q, want it to mention unsupported format", stderr.String())
	}
}

func TestRunVersionRespectsInjectedVersion(t *testing.T) {
	orig := version.Version
	defer func() { version.Version = orig }()
	version.Version = "v9.9.9"

	var stdout, stderr bytes.Buffer
	code := run([]string{"version", "--format=json"}, &stdout, &stderr)
	if code != 0 {
		t.Fatalf("code = %d, want 0 (stderr: %s)", code, stderr.String())
	}
	if !strings.Contains(stdout.String(), "v9.9.9") {
		t.Fatalf("stdout = %q, want it to contain %q", stdout.String(), "v9.9.9")
	}
}

func writeFile(t *testing.T, path, contents string) {
	t.Helper()
	if err := os.WriteFile(path, []byte(contents), 0o644); err != nil {
		t.Fatal(err)
	}
}
