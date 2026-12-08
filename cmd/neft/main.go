package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"os"

	"github.com/nekomimist/neft/internal/search"
	"github.com/nekomimist/neft/internal/version"
)

const usage = "usage: neft search --query QUERY --root DIR [--root DIR...] [--extension EXT...] [--case-sensitive=true|false] [--use-org-title=true|false] --format json\n       neft search --args-stdin\n       neft version [--format=text|json]"

type versionOutput struct {
	Version   string `json:"version"`
	Protocol  int    `json:"protocol"`
	ArgsStdin bool   `json:"args_stdin"`
}

type repeatedFlags []string

func (r *repeatedFlags) String() string {
	return fmt.Sprint([]string(*r))
}

func (r *repeatedFlags) Set(value string) error {
	*r = append(*r, value)
	return nil
}

func main() {
	os.Exit(run(os.Args[1:], os.Stdout, os.Stderr))
}

// run dispatches argv to the search subcommand and returns the process exit
// code, writing normal output to stdout and diagnostics to stderr.  It is
// separated from main so tests can drive the real argv-to-exit-code and
// argv-to-stdout contract without forking a subprocess.
func run(args []string, stdout, stderr io.Writer) int {
	if len(args) < 1 {
		fmt.Fprintln(stderr, usage)
		return 2
	}
	var err error
	switch args[0] {
	case "search":
		searchArgs := args[1:]
		if len(searchArgs) == 1 && searchArgs[0] == "--args-stdin" {
			if err := json.NewDecoder(os.Stdin).Decode(&searchArgs); err != nil {
				fmt.Fprintf(stderr, "invalid search arguments on stdin: %v\n", err)
				return 1
			}
		}
		err = runSearch(searchArgs, stdout, stderr)
	case "version":
		err = runVersion(args[1:], stdout, stderr)
	default:
		fmt.Fprintln(stderr, usage)
		return 2
	}
	if err != nil {
		fmt.Fprintln(stderr, err)
		return 1
	}
	return 0
}

func runSearch(args []string, stdout, stderr io.Writer) error {
	var roots repeatedFlags
	var extensions repeatedFlags
	var query string
	var format string
	var recursive bool
	var caseSensitive bool
	var useOrgTitle bool
	var manyThreshold int
	var snippetsWhenMany int
	var snippetsWhenFew int
	var maxFiles int

	fs := flag.NewFlagSet("search", flag.ContinueOnError)
	fs.SetOutput(stderr)
	fs.StringVar(&query, "query", "", "search query")
	fs.Var(&roots, "root", "root directory to search")
	fs.Var(&extensions, "extension", "file extension to search")
	fs.StringVar(&format, "format", "json", "output format")
	fs.BoolVar(&recursive, "recursive", true, "search child directories recursively")
	fs.BoolVar(&caseSensitive, "case-sensitive", false, "match case sensitively")
	fs.BoolVar(&useOrgTitle, "use-org-title", true, "prefer #+title metadata over filename-derived titles")
	fs.IntVar(&manyThreshold, "many-threshold", search.DefaultManyThreshold, "file-count threshold for compact snippets")
	fs.IntVar(&snippetsWhenMany, "snippets-when-many", search.DefaultSnippetsWhenMany, "snippets per file for many results")
	fs.IntVar(&snippetsWhenFew, "snippets-when-few", search.DefaultSnippetsWhenFew, "snippets per file for few results")
	fs.IntVar(&maxFiles, "max-files", search.DefaultMaxFiles, "cap on files returned per search (0 = unlimited)")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if format != "json" {
		return fmt.Errorf("unsupported format: %s", format)
	}
	if len(roots) == 0 {
		return fmt.Errorf("at least one --root is required")
	}

	titleSource := search.TitleSourceOrgTitle
	if !useOrgTitle {
		titleSource = search.TitleSourceFilename
	}

	result, err := search.Run(search.Options{
		Query:            query,
		Roots:            []string(roots),
		Extensions:       []string(extensions),
		Recursive:        recursive,
		CaseSensitive:    caseSensitive,
		TitleSource:      titleSource,
		ManyThreshold:    manyThreshold,
		SnippetsWhenMany: snippetsWhenMany,
		SnippetsWhenFew:  snippetsWhenFew,
		MaxFiles:         maxFiles,
	})
	if err != nil {
		return err
	}
	enc := json.NewEncoder(stdout)
	enc.SetEscapeHTML(false)
	return enc.Encode(result)
}

func runVersion(args []string, stdout, stderr io.Writer) error {
	var format string

	fs := flag.NewFlagSet("version", flag.ContinueOnError)
	fs.SetOutput(stderr)
	fs.StringVar(&format, "format", "text", "output format")
	if err := fs.Parse(args); err != nil {
		return err
	}

	switch format {
	case "text":
		fmt.Fprintf(stdout, "neft %s (protocol %d)\n", version.Version, search.ProtocolVersion)
		return nil
	case "json":
		enc := json.NewEncoder(stdout)
		enc.SetEscapeHTML(false)
		return enc.Encode(versionOutput{
			Version:   version.Version,
			Protocol:  search.ProtocolVersion,
			ArgsStdin: true,
		})
	default:
		return fmt.Errorf("unsupported format: %s", format)
	}
}
