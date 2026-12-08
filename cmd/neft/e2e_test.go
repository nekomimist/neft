package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"sync"
	"testing"

	"github.com/nekomimist/neft/internal/search"
)

// e2eBinary builds the real neft executable once for the whole package and
// returns its path.  Building "." from this package's own directory (which
// is what `go test` sets as the working directory) compiles cmd/neft without
// having to locate the module root.
var (
	e2eBinaryOnce sync.Once
	e2eBinaryDir  string
	e2eBinaryPath string
	e2eBinaryErr  error
)

func TestMain(m *testing.M) {
	code := m.Run()
	if e2eBinaryDir != "" {
		if err := os.RemoveAll(e2eBinaryDir); err != nil {
			fmt.Fprintf(os.Stderr, "removing e2e binary directory: %v\n", err)
			if code == 0 {
				code = 1
			}
		}
	}
	os.Exit(code)
}

func e2eBinary(t *testing.T) string {
	t.Helper()
	if _, err := exec.LookPath("go"); err != nil {
		t.Skip("go tool not available")
	}
	e2eBinaryOnce.Do(func() {
		dir, err := os.MkdirTemp("", "neft-e2e-bin")
		if err != nil {
			e2eBinaryErr = err
			return
		}
		e2eBinaryDir = dir
		path := filepath.Join(dir, "neft")
		if runtime.GOOS == "windows" {
			path += ".exe"
		}
		cmd := exec.Command("go", "build", "-o", path, ".")
		out, err := cmd.CombinedOutput()
		if err != nil {
			e2eBinaryErr = err
			t.Logf("go build output: %s", out)
			return
		}
		e2eBinaryPath = path
	})
	if e2eBinaryErr != nil {
		t.Fatalf("building neft binary: %v", e2eBinaryErr)
	}
	return e2eBinaryPath
}

// e2eArgs reproduces the exact `=`-joined argv shape neft.el's
// `neft--process-args` builds today, so this test proves the real binary
// accepts what the real Elisp caller sends it.
func e2eArgs(query string, roots []string) []string {
	args := []string{
		"search",
		"--query=" + query,
		"--format=json",
		"--recursive=true",
		"--case-sensitive=false",
		"--use-org-title=true",
		"--many-threshold=50",
		"--snippets-when-many=1",
		"--snippets-when-few=5",
		"--max-files=500",
		"--extension=org",
	}
	for _, root := range roots {
		args = append(args, "--root="+root)
	}
	return args
}

func runE2E(t *testing.T, query string, roots []string) search.Result {
	t.Helper()
	bin := e2eBinary(t)
	cmd := exec.Command(bin, e2eArgs(query, roots)...)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		t.Fatalf("neft binary exited with error: %v (stderr: %s)", err, stderr.String())
	}
	var result search.Result
	if err := json.Unmarshal(stdout.Bytes(), &result); err != nil {
		t.Fatalf("decoding stdout %q: %v", stdout.String(), err)
	}
	return result
}

func TestE2ESearchProducesRealJSONOutput(t *testing.T) {
	root := t.TempDir()
	alphaPath := filepath.Join(root, "20260101T000000--alpha-note__tag.org")
	writeFile(t, alphaPath,
		"#+title: Alpha Note\n#+filetags: :one:two:\nsome text with a needle in it\n")
	writeFile(t, filepath.Join(root, "20260102T000000--beta-note.org"),
		"#+title: Beta Note\nno match here\n")

	result := runE2E(t, "needle", []string{root})

	if result.Protocol != search.ProtocolVersion {
		t.Fatalf("protocol = %d, want %d", result.Protocol, search.ProtocolVersion)
	}
	if len(result.Files) != 1 {
		t.Fatalf("files = %d, want 1: %#v", len(result.Files), result.Files)
	}
	file := result.Files[0]
	wantPath, err := filepath.Abs(alphaPath)
	if err != nil {
		t.Fatal(err)
	}
	if file.Path != wantPath {
		t.Fatalf("path = %q, want %q", file.Path, wantPath)
	}
	if file.Title != "Alpha Note" {
		t.Fatalf("title = %q, want %q", file.Title, "Alpha Note")
	}
	if len(file.Tags) != 2 || file.Tags[0] != "one" || file.Tags[1] != "two" {
		t.Fatalf("tags = %#v, want [one two]", file.Tags)
	}
	if len(file.Snippets) != 1 {
		t.Fatalf("snippets = %d, want 1", len(file.Snippets))
	}
	snippet := file.Snippets[0]
	if len(snippet.Matches) != 1 {
		t.Fatalf("matches = %d, want 1: %#v", len(snippet.Matches), snippet.Matches)
	}
	m := snippet.Matches[0]
	runes := []rune(snippet.Text)
	got := string(runes[m.Start:m.End])
	if got != "needle" {
		t.Fatalf("rune-sliced match = %q, want %q (text=%q, range=%+v)", got, "needle", snippet.Text, m)
	}
}

func TestE2ESearchHandlesMultibyteRuneOffsets(t *testing.T) {
	root := t.TempDir()
	notePath := filepath.Join(root, "20260101T000000--japanese-note.org")
	writeFile(t, notePath, "#+title: Japanese Note\n検索 test\n")
	writeFile(t, filepath.Join(root, "20260102T000000--other-note.org"), "unrelated\n")

	// "kensaku" is the romanized (migemo-style) query for the kanji 検索.
	result := runE2E(t, "kensaku test", []string{root})

	if result.Protocol != search.ProtocolVersion {
		t.Fatalf("protocol = %d, want %d", result.Protocol, search.ProtocolVersion)
	}
	if len(result.Files) != 1 {
		t.Fatalf("files = %d, want 1: %#v", len(result.Files), result.Files)
	}
	file := result.Files[0]
	if len(file.Snippets) != 1 {
		t.Fatalf("snippets = %d, want 1", len(file.Snippets))
	}
	snippet := file.Snippets[0]
	if snippet.Text != "検索 test" {
		t.Fatalf("text = %q, want %q", snippet.Text, "検索 test")
	}
	if len(snippet.Matches) != 2 {
		t.Fatalf("matches = %d, want 2: %#v", len(snippet.Matches), snippet.Matches)
	}
	runes := []rune(snippet.Text)

	kanji := snippet.Matches[0]
	if got := string(runes[kanji.Start:kanji.End]); got != "検索" {
		t.Fatalf("first match rune-sliced = %q, want %q (range=%+v)", got, "検索", kanji)
	}

	ascii := snippet.Matches[1]
	if got := string(runes[ascii.Start:ascii.End]); got != "test" {
		t.Fatalf("second match rune-sliced = %q, want %q (range=%+v)", got, "test", ascii)
	}
}

func TestE2EVersionJSONMatchesProtocolConstant(t *testing.T) {
	bin := e2eBinary(t)
	cmd := exec.Command(bin, "version", "--format=json")
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		t.Fatalf("neft binary exited with error: %v (stderr: %s)", err, stderr.String())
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

func TestE2EMaxFilesTruncatesEmptyQueryResults(t *testing.T) {
	root := t.TempDir()
	for i := range 5 {
		writeFile(t, filepath.Join(root, fmt.Sprintf("%d.org", i)), "note\n")
	}

	bin := e2eBinary(t)
	cmd := exec.Command(bin,
		"search",
		"--query=",
		"--format=json",
		"--max-files=2",
		"--root="+root,
	)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		t.Fatalf("neft binary exited with error: %v (stderr: %s)", err, stderr.String())
	}
	var result search.Result
	if err := json.Unmarshal(stdout.Bytes(), &result); err != nil {
		t.Fatalf("decoding stdout %q: %v", stdout.String(), err)
	}
	if len(result.Files) != 2 {
		t.Fatalf("files = %d, want 2: %#v", len(result.Files), result.Files)
	}
	if result.TotalFiles != 5 {
		t.Fatalf("total_files = %d, want 5", result.TotalFiles)
	}
	if !result.Truncated {
		t.Fatal("truncated = false, want true")
	}
}

func TestSearchArgsStdin(t *testing.T) {
	root := t.TempDir()
	note := filepath.Join(root, "資料 notes.org")
	writeFile(t, note, "検索 🐈\n")
	flags, err := json.Marshal(e2eArgs("検索 🐈", []string{root})[1:])
	if err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command(e2eBinary(t), "search", "--args-stdin")
	cmd.Stdin = bytes.NewReader(flags)
	output, err := cmd.Output()
	if err != nil {
		t.Fatal(err)
	}
	var result search.Result
	if err := json.Unmarshal(output, &result); err != nil {
		t.Fatal(err)
	}
	if len(result.Files) != 1 || result.Files[0].Path != note {
		t.Fatalf("unexpected stdin search result: %+v", result)
	}
}
