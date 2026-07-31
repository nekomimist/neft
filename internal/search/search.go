package search

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/koron/gomigemo/embedict"
	"github.com/koron/gomigemo/migemo"
)

// maxLineBytes bounds how much of one line is kept in memory.  Longer
// lines are skipped instead of failing the whole file.
const maxLineBytes = 1024 * 1024

// metadataLineLimit bounds how far into a file #+title: and #+filetags:
// keywords are recognized.  Org metadata lives at the top of a note;
// without the cap an empty query reads every note in full.
const metadataLineLimit = 64

type Options struct {
	Query            string
	Roots            []string
	Extensions       []string
	Recursive        bool
	CaseSensitive    bool
	TitleSource      TitleSource
	ManyThreshold    int
	SnippetsWhenMany int
	SnippetsWhenFew  int
	MaxFiles         int
}

// DefaultManyThreshold, DefaultSnippetsWhenMany, and DefaultSnippetsWhenFew
// are the built-in defaults substituted when the corresponding Options field
// is negative (an unset field is zero, and zero is now a valid, honored
// value rather than a stand-in for "use the default"; see normalizeOptions).
// cmd/neft's flag defaults reference these same constants so the values are
// only hand-copied in one further place: the neft.el defcustoms, which have
// no way to import a Go constant.
const (
	DefaultManyThreshold    = 50
	DefaultSnippetsWhenMany = 1
	DefaultSnippetsWhenFew  = 5
)

// DefaultMaxFiles is the built-in cap on how many files a search response
// carries.  Unlike the snippet-count defaults above, 0 is not "unset" here:
// it is the documented sentinel for "unlimited".  Only a negative MaxFiles
// is invalid and gets clamped to this default (with a warning); see
// normalizeOptions and applyMaxFiles.
const DefaultMaxFiles = 500

type TitleSource int

const (
	TitleSourceOrgTitle TitleSource = iota
	TitleSourceFilename
)

// ProtocolVersion identifies the JSON output contract between the
// executable and neft.el.  Bump it whenever the schema or field
// semantics change so a stale executable is rejected instead of
// silently misread.
const ProtocolVersion = 2

type Result struct {
	Protocol   int         `json:"protocol"`
	Files      []FileMatch `json:"files"`
	TotalFiles int         `json:"total_files"`
	Truncated  bool        `json:"truncated"`
	Warnings   []string    `json:"warnings,omitempty"`
}

type FileMatch struct {
	Path       string        `json:"path"`
	Title      string        `json:"title"`
	Tags       []string      `json:"tags"`
	Modified   time.Time     `json:"modified"`
	MatchCount int           `json:"match_count"`
	Snippets   []LineSnippet `json:"snippets"`
}

// MarshalJSON guarantees Tags and Snippets encode as [] rather than null
// when nil.  Both fields are plain Go slices that are nil until something
// is appended to them (an untagged note, or a file with fewer matches than
// the snippet limit), so without this override the JSON contract would wobble
// between [] and null depending on incidental internal state that carries no
// meaning of its own.  A single MarshalJSON here covers every construction
// site (recentFiles, the main match-path loop, and any future one) instead
// of requiring each call site to remember the nil check.
func (f FileMatch) MarshalJSON() ([]byte, error) {
	type alias FileMatch
	out := alias(f)
	if out.Tags == nil {
		out.Tags = []string{}
	}
	if out.Snippets == nil {
		out.Snippets = []LineSnippet{}
	}
	return json.Marshal(out)
}

type LineSnippet struct {
	Line    int     `json:"line"`
	Text    string  `json:"text"`
	Matches []Range `json:"matches"`
}

type Range struct {
	Start int `json:"start"`
	End   int `json:"end"`
}

type candidate struct {
	path     string
	title    string
	tags     []string
	modified time.Time
}

type fileScan struct {
	candidate
	snippets []LineSnippet
	count    int
}

func Run(opts Options) (Result, error) {
	opts, optionWarnings := normalizeOptions(opts)
	candidates, warnings, err := collectCandidates(opts.Roots, opts.Recursive, opts.Extensions)
	if err != nil {
		return Result{}, err
	}
	warnings = append(optionWarnings, warnings...)
	query := parseQuery(opts.Query)
	if query.empty() {
		candidates = readCandidateMetadata(candidates, opts.TitleSource)
		files, total, truncated := applyMaxFiles(recentFiles(candidates), opts.MaxFiles)
		return Result{
			Protocol:   ProtocolVersion,
			Files:      files,
			TotalFiles: total,
			Truncated:  truncated,
			Warnings:   warnings,
		}, nil
	}

	var matchers []*regexp.Regexp
	if len(query.textTerms) > 0 {
		matchers, err = compileMatchers(query.textTerms, opts.CaseSensitive)
		if err != nil {
			return Result{}, err
		}
	}
	scanSnippetLimit := max(opts.SnippetsWhenMany, opts.SnippetsWhenFew)
	scans := make([]fileScan, 0)
	for _, c := range candidates {
		if len(query.tagTerms) > 0 {
			c = readCandidateMetadataForCandidate(c, opts.TitleSource)
			if !matchesTags(c.tags, query.tagTerms) {
				continue
			}
		}
		if len(matchers) == 0 {
			scans = append(scans, fileScan{candidate: c})
			continue
		}
		scan, err := scanFile(c, matchers, scanSnippetLimit, opts.TitleSource)
		if err != nil {
			continue
		}
		if scan.count > 0 {
			scans = append(scans, scan)
		}
	}
	sort.Slice(scans, func(i, j int) bool {
		if scans[i].modified.Equal(scans[j].modified) {
			return scans[i].path < scans[j].path
		}
		return scans[i].modified.After(scans[j].modified)
	})

	limit := opts.SnippetsWhenFew
	if len(scans) >= opts.ManyThreshold {
		limit = opts.SnippetsWhenMany
	}
	files := make([]FileMatch, 0, len(scans))
	for _, scan := range scans {
		snippets := scan.snippets
		if len(snippets) > limit {
			snippets = snippets[:limit]
		}
		files = append(files, FileMatch{
			Path:       scan.path,
			Title:      scan.title,
			Tags:       scan.tags,
			Modified:   scan.modified,
			MatchCount: scan.count,
			Snippets:   snippets,
		})
	}
	files, total, truncated := applyMaxFiles(files, opts.MaxFiles)
	return Result{
		Protocol:   ProtocolVersion,
		Files:      files,
		TotalFiles: total,
		Truncated:  truncated,
		Warnings:   warnings,
	}, nil
}

// applyMaxFiles caps files to at most maxFiles entries, the single place
// that implements the cap so both the empty-query and main match paths
// share identical truncation behavior.  maxFiles <= 0 means unlimited (0 is
// the documented sentinel; normalizeOptions already rejects negative
// values before this is ever called with one).  total is the pre-cap count
// and truncated reports whether files were dropped.
func applyMaxFiles(files []FileMatch, maxFiles int) (capped []FileMatch, total int, truncated bool) {
	total = len(files)
	if maxFiles <= 0 || total <= maxFiles {
		return files, total, false
	}
	return files[:maxFiles], total, true
}

// normalizeOptions fills in derived defaults and validates the numeric
// tuning fields.  Zero is a legitimate, honored value for ManyThreshold,
// SnippetsWhenMany, and SnippetsWhenFew (0 snippets means the file heading
// and match_count only; ManyThreshold 0 means always use the compact "many"
// snippet mode).  Only genuinely negative values are invalid; those are
// clamped to the exported defaults and reported through the returned
// warnings so the client is not left silently guessing.
func normalizeOptions(opts Options) (Options, []string) {
	opts.Extensions = normalizeExtensions(opts.Extensions)
	var warnings []string
	if opts.ManyThreshold < 0 {
		warnings = append(warnings, fmt.Sprintf(
			"many-threshold %d is negative; using default %d",
			opts.ManyThreshold, DefaultManyThreshold))
		opts.ManyThreshold = DefaultManyThreshold
	}
	if opts.SnippetsWhenMany < 0 {
		warnings = append(warnings, fmt.Sprintf(
			"snippets-when-many %d is negative; using default %d",
			opts.SnippetsWhenMany, DefaultSnippetsWhenMany))
		opts.SnippetsWhenMany = DefaultSnippetsWhenMany
	}
	if opts.SnippetsWhenFew < 0 {
		warnings = append(warnings, fmt.Sprintf(
			"snippets-when-few %d is negative; using default %d",
			opts.SnippetsWhenFew, DefaultSnippetsWhenFew))
		opts.SnippetsWhenFew = DefaultSnippetsWhenFew
	}
	if opts.MaxFiles < 0 {
		warnings = append(warnings, fmt.Sprintf(
			"max-files %d is negative; using default %d",
			opts.MaxFiles, DefaultMaxFiles))
		opts.MaxFiles = DefaultMaxFiles
	}
	return opts, warnings
}

func normalizeExtensions(extensions []string) []string {
	if len(extensions) == 0 {
		extensions = []string{"org"}
	}
	seen := map[string]bool{}
	normalized := make([]string, 0, len(extensions))
	for _, ext := range extensions {
		ext = strings.TrimSpace(ext)
		ext = strings.TrimPrefix(ext, ".")
		ext = strings.ToLower(ext)
		if ext == "" || seen[ext] {
			continue
		}
		seen[ext] = true
		normalized = append(normalized, ext)
	}
	if len(normalized) == 0 {
		return []string{"org"}
	}
	return normalized
}

func collectCandidates(roots []string, recursive bool, extensions []string) ([]candidate, []string, error) {
	allowedExtensions := extensionSet(extensions)
	seen := map[string]bool{}
	var candidates []candidate
	var warnings []string
	for _, root := range roots {
		root = filepath.Clean(root)
		info, err := os.Stat(root)
		if err != nil {
			warnings = append(warnings, "skipping root: "+err.Error())
			continue
		}
		if !info.IsDir() {
			if matchesExtension(root, allowedExtensions) {
				candidates = appendCandidate(candidates, seen, root, info)
			}
			continue
		}
		if recursive {
			err = filepath.WalkDir(root, func(path string, entry fs.DirEntry, err error) error {
				if err != nil {
					return nil
				}
				if entry.IsDir() {
					return nil
				}
				if !matchesExtension(path, allowedExtensions) {
					return nil
				}
				info, err := entry.Info()
				if err != nil {
					return nil
				}
				candidates = appendCandidate(candidates, seen, path, info)
				return nil
			})
		} else {
			entries, readErr := os.ReadDir(root)
			if readErr != nil {
				return nil, nil, readErr
			}
			for _, entry := range entries {
				if entry.IsDir() || !matchesExtension(entry.Name(), allowedExtensions) {
					continue
				}
				path := filepath.Join(root, entry.Name())
				info, err := entry.Info()
				if err != nil {
					continue
				}
				candidates = appendCandidate(candidates, seen, path, info)
			}
			err = nil
		}
		if err != nil {
			return nil, nil, err
		}
	}
	sort.Slice(candidates, func(i, j int) bool {
		return candidates[i].path < candidates[j].path
	})
	return candidates, warnings, nil
}

func extensionSet(extensions []string) map[string]bool {
	allowed := map[string]bool{}
	for _, ext := range normalizeExtensions(extensions) {
		allowed[ext] = true
	}
	return allowed
}

func matchesExtension(path string, allowed map[string]bool) bool {
	ext := strings.TrimPrefix(filepath.Ext(path), ".")
	ext = strings.ToLower(ext)
	return allowed[ext]
}

func appendCandidate(candidates []candidate, seen map[string]bool, path string, info os.FileInfo) []candidate {
	abs, err := filepath.Abs(path)
	if err != nil {
		abs = path
	}
	if seen[abs] {
		return candidates
	}
	seen[abs] = true
	return append(candidates, candidate{
		path:     abs,
		title:    displayTitle(abs),
		tags:     displayTags(abs),
		modified: info.ModTime(),
	})
}

func recentFiles(candidates []candidate) []FileMatch {
	sort.Slice(candidates, func(i, j int) bool {
		if candidates[i].modified.Equal(candidates[j].modified) {
			return candidates[i].path < candidates[j].path
		}
		return candidates[i].modified.After(candidates[j].modified)
	})
	files := make([]FileMatch, 0, len(candidates))
	for _, c := range candidates {
		files = append(files, FileMatch{
			Path:     c.path,
			Title:    c.title,
			Tags:     c.tags,
			Modified: c.modified,
		})
	}
	return files
}

func compileMatchers(terms []string, caseSensitive bool) ([]*regexp.Regexp, error) {
	if len(terms) == 0 {
		return nil, errors.New("query has no terms")
	}
	dict, err := embedict.Load()
	if err != nil {
		return nil, err
	}
	matchers := make([]*regexp.Regexp, 0, len(terms))
	for _, term := range terms {
		re, err := migemo.Compile(dict, term)
		if err != nil {
			return nil, err
		}
		if !caseSensitive {
			re, err = regexp.Compile("(?i:" + re.String() + ")")
			if err != nil {
				return nil, err
			}
		}
		matchers = append(matchers, re)
	}
	return matchers, nil
}

// forEachLine calls fn for every line read from r.  Lines longer than
// maxLineBytes are delivered with tooLong=true and empty text so that
// callers keep accurate line numbers.  fn returns false to stop early.
func forEachLine(r io.Reader, fn func(text string, tooLong bool) bool) error {
	reader := bufio.NewReaderSize(r, 64*1024)
	var line []byte
	tooLong := false
	for {
		chunk, isPrefix, err := reader.ReadLine()
		if err == io.EOF {
			if len(line) > 0 || tooLong {
				fn(string(line), tooLong)
			}
			return nil
		}
		if err != nil {
			return err
		}
		if !tooLong {
			if len(line)+len(chunk) > maxLineBytes {
				tooLong = true
				line = line[:0]
			} else {
				line = append(line, chunk...)
			}
		}
		if isPrefix {
			continue
		}
		if !fn(string(line), tooLong) {
			return nil
		}
		line = line[:0]
		tooLong = false
	}
}

func scanFile(c candidate, matchers []*regexp.Regexp, maxSnippets int, titleSource TitleSource) (fileScan, error) {
	file, err := os.Open(c.path)
	if err != nil {
		return fileScan{}, err
	}
	defer file.Close()

	lineNumber := 0
	count := 0
	var snippets []LineSnippet
	title := c.title
	tags := c.tags
	foundTitle := false
	foundFileTags := false
	err = forEachLine(file, func(text string, tooLong bool) bool {
		lineNumber++
		if tooLong {
			return true
		}
		if lineNumber <= metadataLineLimit {
			if titleSource == TitleSourceOrgTitle && !foundTitle {
				if orgTitle, ok := orgTitleFromLine(text); ok {
					title = orgTitle
					foundTitle = true
				}
			}
			if !foundFileTags {
				if fileTags, ok := orgFileTagsFromLine(text); ok {
					tags = fileTags
					foundFileTags = true
				}
			}
		}
		ranges, ok := matchLine(text, matchers)
		if !ok {
			return true
		}
		count++
		if len(snippets) < maxSnippets {
			snippets = append(snippets, LineSnippet{
				Line:    lineNumber,
				Text:    text,
				Matches: ranges,
			})
		}
		return true
	})
	if err != nil {
		return fileScan{}, err
	}
	c.title = title
	c.tags = tags
	return fileScan{candidate: c, snippets: snippets, count: count}, nil
}

func readCandidateMetadata(candidates []candidate, titleSource TitleSource) []candidate {
	for i := range candidates {
		candidates[i] = readCandidateMetadataForCandidate(candidates[i], titleSource)
	}
	return candidates
}

func readCandidateMetadataForCandidate(c candidate, titleSource TitleSource) candidate {
	file, err := os.Open(c.path)
	if err != nil {
		return c
	}
	defer file.Close()

	foundTitle := false
	foundFileTags := false
	lineNumber := 0
	_ = forEachLine(file, func(text string, tooLong bool) bool {
		lineNumber++
		if lineNumber > metadataLineLimit {
			return false
		}
		if tooLong {
			return true
		}
		if titleSource == TitleSourceOrgTitle && !foundTitle {
			if title, ok := orgTitleFromLine(text); ok {
				c.title = title
				foundTitle = true
			}
		}
		if !foundFileTags {
			if tags, ok := orgFileTagsFromLine(text); ok {
				c.tags = tags
				foundFileTags = true
			}
		}
		return !((titleSource == TitleSourceFilename || foundTitle) && foundFileTags)
	})
	return c
}

func matchLine(text string, matchers []*regexp.Regexp) ([]Range, bool) {
	var byteRanges [][2]int
	for _, re := range matchers {
		locs := re.FindAllStringIndex(text, -1)
		if len(locs) == 0 {
			return nil, false
		}
		for _, loc := range locs {
			byteRanges = append(byteRanges, [2]int{loc[0], loc[1]})
		}
	}
	sort.Slice(byteRanges, func(i, j int) bool {
		if byteRanges[i][0] == byteRanges[j][0] {
			return byteRanges[i][1] < byteRanges[j][1]
		}
		return byteRanges[i][0] < byteRanges[j][0]
	})
	deduped := byteRanges[:0]
	for i, br := range byteRanges {
		if i == 0 || br != byteRanges[i-1] {
			deduped = append(deduped, br)
		}
	}
	return runeRanges(text, deduped), true
}

// runeRanges converts byte offset pairs into rune offsets with a single
// pass over text instead of recounting from the start for every offset.
func runeRanges(text string, byteRanges [][2]int) []Range {
	needed := make(map[int]int, len(byteRanges)*2)
	for _, br := range byteRanges {
		needed[br[0]] = 0
		needed[br[1]] = 0
	}
	offsets := make([]int, 0, len(needed))
	for offset := range needed {
		offsets = append(offsets, offset)
	}
	sort.Ints(offsets)
	runeCount := 0
	previous := 0
	for _, offset := range offsets {
		runeCount += utf8.RuneCountInString(text[previous:offset])
		needed[offset] = runeCount
		previous = offset
	}
	ranges := make([]Range, 0, len(byteRanges))
	for _, br := range byteRanges {
		ranges = append(ranges, Range{Start: needed[br[0]], End: needed[br[1]]})
	}
	return ranges
}

func displayTitle(path string) string {
	titlePart, _ := displayMetadata(path)
	return strings.ReplaceAll(titlePart, "-", " ")
}

func displayTags(path string) []string {
	_, tags := displayMetadata(path)
	return tags
}

func displayMetadata(path string) (string, []string) {
	base := strings.TrimSuffix(filepath.Base(path), filepath.Ext(path))
	parts := strings.Split(base, "--")
	titlePart := base
	if len(parts) > 1 && parts[1] != "" {
		titlePart = parts[1]
	}
	if before, after, ok := strings.Cut(titlePart, "__"); ok {
		return before, uniqueTags(strings.Split(after, "_"))
	}
	return titlePart, nil
}

func orgTitleFromLine(line string) (string, bool) {
	trimmed := strings.TrimLeft(line, " \t")
	if !strings.HasPrefix(strings.ToLower(trimmed), "#+title:") {
		return "", false
	}
	title := strings.TrimSpace(trimmed[len("#+title:"):])
	if title == "" {
		return "", false
	}
	return title, true
}

func orgFileTagsFromLine(line string) ([]string, bool) {
	trimmed := strings.TrimLeft(line, " \t")
	if !strings.HasPrefix(strings.ToLower(trimmed), "#+filetags:") {
		return nil, false
	}
	value := strings.TrimSpace(trimmed[len("#+filetags:"):])
	tags, ok := parseColonTags(value)
	if !ok {
		return nil, false
	}
	return tags, true
}

type parsedQuery struct {
	textTerms []string
	tagTerms  []string
}

func (q parsedQuery) empty() bool {
	return len(q.textTerms) == 0 && len(q.tagTerms) == 0
}

func parseQuery(query string) parsedQuery {
	var parsed parsedQuery
	for field := range strings.FieldsSeq(query) {
		if tags, ok := parseColonTags(field); ok && !strings.HasPrefix(field, `\`) {
			parsed.tagTerms = append(parsed.tagTerms, tags...)
			continue
		}
		parsed.textTerms = append(parsed.textTerms, unescapeQueryTerm(field))
	}
	parsed.tagTerms = uniqueTags(parsed.tagTerms)
	return parsed
}

func parseColonTags(value string) ([]string, bool) {
	if len(value) < 3 || !strings.HasPrefix(value, ":") || !strings.HasSuffix(value, ":") {
		return nil, false
	}
	rawTags := strings.Split(strings.Trim(value, ":"), ":")
	tags := uniqueTags(rawTags)
	if len(tags) == 0 {
		return nil, false
	}
	return tags, true
}

func uniqueTags(tags []string) []string {
	seen := map[string]bool{}
	unique := make([]string, 0, len(tags))
	for _, tag := range tags {
		tag = strings.TrimSpace(tag)
		if tag == "" {
			continue
		}
		key := strings.ToLower(tag)
		if seen[key] {
			continue
		}
		seen[key] = true
		unique = append(unique, tag)
	}
	return unique
}

func unescapeQueryTerm(term string) string {
	var builder strings.Builder
	for i := 0; i < len(term); i++ {
		if term[i] == '\\' && i+1 < len(term) && (term[i+1] == ':' || term[i+1] == '\\') {
			i++
		}
		builder.WriteByte(term[i])
	}
	return builder.String()
}

func matchesTags(fileTags []string, queryTags []string) bool {
	if len(queryTags) == 0 {
		return true
	}
	fileTagSet := map[string]bool{}
	for _, tag := range fileTags {
		fileTagSet[strings.ToLower(tag)] = true
	}
	for _, tag := range queryTags {
		if !fileTagSet[strings.ToLower(tag)] {
			return false
		}
	}
	return true
}
