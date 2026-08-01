# Changelog

## Unreleased

## 0.1.0 - 2026-08-01

- Initial neft package with Emacs search UI and Go-based org search executable.
- Add migemo-backed space-separated AND search.
- Add recursive multi-root `.org` discovery and JSON CLI output.
- Add full-window neft sessions that restore the previous window layout on quit.
- Add configurable search file extensions, defaulting to `.org`.
- Fix match highlighting for indented snippet lines.
- Disable completion previews in the neft search buffer.
- Make the search results read-only, limiting editing to the query row.
- Prevent `kill-line` on an empty query from briefly deleting the search row
  newline.
- Add `C-<down>` and `C-<up>` file-result navigation.
- Show only note titles in result headings, with file paths available through
  hover help.
- Show result file paths in the echo area when point moves over a result,
  independent of global idle help settings.
- Match case-insensitively by default, with `C-c C-s` and `--case-sensitive`
  for sensitive searches.
- Prefix result headings with each file's modified date.
- Add `neft-compact-result-spacing` to omit blank lines between file results.
- Prefer `#+title:` metadata for result headings by default, with
  `neft-use-org-title` and `--use-org-title=false` to restore filename-derived
  titles.
- Show note tags in result headings, prefer `#+filetags:` over Denote filename
  tags, and support `:tag:` filters mixed with text search terms.
- Fix result refreshes so point stays on the focused result instead of
  jumping to the top of the buffer; results that disappear move point to
  the query row.
- Show executable stderr in search failure messages, and keep unreadable
  executable output from signaling errors inside the results buffer.
- Add a JSON protocol version to search responses; `neft.el` rejects
  output from a mismatched executable and asks for a rebuild.  Run
  `make build` after updating the package.
- Keep files containing lines longer than 1 MiB in search results; the
  overlong lines are skipped instead of silently dropping the file.
- Skip unreadable search roots with a warning above the results instead
  of failing the whole search.
- Highlight every occurrence of each search term on a matching line,
  not just the first.
- Recognize `#+title:` and `#+filetags:` only within the first 64 lines
  of a note, keeping empty-query listings fast on large notes.
- Flatten multiline text pasted into the query row into a single line,
  and make backward delete at the query start a quiet no-op.
- Render the query prompt as a display-only overlay so no command or click
  can move point in front of it.  **Breaking:** the `neft-move-beginning-of-line`
  command is gone; the standard `move-beginning-of-line` now stops at the query
  start on its own, so remove any personal binding to the old command.
- Fix search process output decoding to always use UTF-8, regardless of the
  locale-derived `default-process-coding-system`, so match highlight offsets
  no longer drift on non-UTF-8 locales.
- Pass every executable flag as `--flag=value` instead of mixing that form
  with two-token `--flag value` invocations.
- Stop blocking on a stderr drain after a successful search, and bound the
  drain with `neft--stderr-drain-timeout` so a stray grandchild process
  holding the stderr pipe open cannot hang the sentinel indefinitely.
- Recognize Go `flag` package parse errors from a stale executable (for
  example, a flag `neft.el` passes that an older binary does not know yet)
  and append the rebuild hint to the failure message instead of showing the
  raw flag error alone.
- Honor an explicit `0` for `--many-threshold`, `--snippets-when-many`, and
  `--snippets-when-few` instead of silently substituting the default; only
  genuinely negative values are clamped now, and clamping adds a warning to
  the response instead of failing silently.
- Add `--max-files`/`neft-max-files` to cap how many files a search response
  carries (default 500, `0` = unlimited); responses now report `total_files`
  and `truncated`, and the Emacs UI shows a "Showing N of M files" notice
  above the results when the cap is hit.  **Breaking:** bumps the JSON
  protocol to 2 — the response no longer has a `query` field, and `tags`/
  `snippets` are now always arrays (`[]`, never `null`).  Run `make build`
  after updating the package.
- Fix non-native JSON decoding so `truncated: false` does not show a false
  truncation notice on Emacs builds without `json-parse-string`.
- Keep the broad- and narrow-result snippet limits independent when
  `neft-snippets-when-many` is greater than `neft-snippets-when-few`.
- Add a `neft version` subcommand, reporting the build version and JSON
  protocol as text or, with `--format=json`, structured output.
- Stamp the build version into the executable at build time via
  `make build` ldflags.
- Publish Linux amd64 and arm64 release binaries with SHA256 checksums
  through a tag-triggered GitHub Actions workflow.
- Automatically download, checksum-verify, and install a matching neft
  executable when none is found or its protocol does not match, with
  `M-x neft-install-binary` and `neft-auto-download-binary` to control
  consent.
- Add docstrings for all internal functions and variables, and add
  `make lint` (byte-compile, checkdoc, and package-lint).
