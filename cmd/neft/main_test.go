package main

import (
	"bytes"
	"os"
	"path/filepath"
	"strings"
	"testing"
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
	if !strings.Contains(stdout.String(), `"protocol":1`) {
		t.Fatalf("stdout = %q, want protocol field", stdout.String())
	}
}

func writeFile(t *testing.T, path, contents string) {
	t.Helper()
	if err := os.WriteFile(path, []byte(contents), 0o644); err != nil {
		t.Fatal(err)
	}
}
