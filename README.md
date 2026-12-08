# neft

neft is a Deft-inspired Emacs package for searching text note trees, including
Denote directories.  It uses a small external Go executable for fast recursive
search and migemo expansion.

## Demo

![neft searching a tree of notes](docs/images/neft-demo.gif)

Typing narrows the list live (`note` → `note search` → `note search index`),
`:emacs:` filters by tag, `search :emacs:` mixes text with a tag filter, and
`kensaku` — plain romaji — matches the Japanese 検索 through migemo.  A still
frame is at [`docs/images/neft-demo.png`](docs/images/neft-demo.png).

The notes in the recording are fictional; `demo/gen-demo-notes.sh` generates
them and `demo/record-demo.sh` re-records the GIF.

## Inspiration

neft owes its interaction model to
[Deft](https://github.com/jrblevin/deft): the incremental-search-over-notes
UX, with a live-updating result list driven by a query typed at the top of a
dedicated buffer, is Deft's `*Deft*` buffer reworked as neft's `*neft*`
buffer.

neft owes its architecture to [Xeft](https://github.com/casouri/xeft):
pairing an Emacs front end with an external native search engine, rather than
implementing search in Elisp, is the same split Xeft uses (there, a C++
dynamic module wrapping [Xapian](https://xapian.org/); here, a Go executable).

What neft does differently: it is oriented around
[Denote](https://protesilaos.com/emacs/denote) metadata and filename
conventions, preferring `#+title:`/`#+filetags:` front matter (falling back to
Denote's filename-derived title and tags), it adds a `:tag:` filter syntax
mixable with free text, and it expands queries through migemo so romanized
Japanese input can match Japanese text.

## Features

- Dedicated `*neft*` buffer with a query row at the top.
- Full-window search session that restores the previous window layout on quit.
- Read-only result area, with editing limited to the query text.
- Query-row editing commands keep the prompt and result separator intact.
- Input methods work in the query row, including Japanese ones such as SKK,
  mozc, and the Quail-based methods that ship with Emacs.
- `C-<down>` and `C-<up>` move between file results.
- `C-c C-s` toggles case-sensitive searching.
- Result headings show modified dates, note titles, and tags, preferring
  `#+title:` and `#+filetags:` metadata by default; moving point over a result
  shows its file path in the echo area.
- Multiple search roots via `neft-directories`.
- Recursive `.org` search by default, with configurable file extensions.
- Space-separated AND terms.
- Tag filters with `:tag:` syntax, including mixed text-and-tag searches such
  as `needle :work:`.
- Case-insensitive search by default, with an optional sensitive mode.
- Japanese migemo search handled by the external executable.
- Real-time result updates and match highlighting.
- Compact snippets when many files match, richer snippets when results narrow.
- Automatic download of a prebuilt search executable for Linux and Windows (amd64/arm64).

## Installation

neft needs both `neft.el` and its companion `neft` search executable.  There
are two ways to get the executable.

### Prebuilt binary (Linux and Windows)

The release workflow builds Linux and Windows binaries for amd64 and arm64.
For a checkout newer than the latest Windows release, build from source.

1. Add `neft.el` to your `load-path` and `(require 'neft)`.
2. Run `M-x neft`.  If no compatible executable is found, neft prompts to
   download one and, once you agree, installs it into
   `neft-binary-directory` (`~/.emacs.d/neft/bin/` by default).

You can also run `M-x neft-install-binary` directly to download or refresh
the executable without waiting for a search.  The download requires an Emacs
built with GnuTLS (for HTTPS) and a `tar` executable on `exec-path`.
After installation, the downloaded executable is preferred over a `neft`
found on `PATH`; remove older `PATH` copies if you no longer need them.  An
absolute `neft-program` remains an explicit override.

### Build from source

Building from source is required on macOS and CPU architectures
other than amd64/arm64, and is the usual path for development:

```sh
make build
```

Then point `neft-program` at the built executable:

```elisp
(setq neft-program "/path/to/neft/bin/neft")
```

### Windows drives and WSL

In WSL, run `M-x neft-install-binary` to install the backend for your current
roots. Once it is installed, the command offers to install the other build.
With no roots configured, it installs Linux first and offers Windows.
The additional prompt appears when `neft-wsl-windows-program` is enabled.
Automatic downloads during search install only the required backend.

The Windows executable goes into `%LOCALAPPDATA%/neft/bin` using Windows `cmd.exe`
to locate the directory. Alternatively set
`neft-wsl-binary-directory` to a WSL path on a Windows drive.

With the default `neft-program`, WSL Emacs selects the Windows backend when
every root maps to a Windows drive via `wslpath`. Linux and mixed root sets
use the Linux executable. An absolute `neft-program` keeps the native override.
Set `neft-wsl-windows-program` to nil to always search from Linux.

For a source build, run `make build-windows` to build `bin/neft.exe`. The default
architecture matches the Go host. Use `make build-windows WINDOWS_ARCH=arm64`
to target Windows on ARM. Copy the exe to a Windows drive for faster startup.

For example, after copying it to `C:/Tools/neft/neft.exe`, configure WSL Emacs:

```elisp
(setq neft-directories '("/mnt/c/Users/alex/OneDrive/org")
      neft-wsl-windows-program "/mnt/c/Tools/neft/neft.exe")
```

In native Windows Emacs, use Windows paths directly:

```elisp
(setq neft-directories '("C:/Users/alex/OneDrive/org")
      neft-program "C:/Tools/neft/neft.exe")
```

### Configuring Emacs

```elisp
(add-to-list 'load-path "/path/to/neft")
(require 'neft)
(setq neft-directories '("~/notes" "~/work/notes"))
;; Optional: also search plain text notes.
(setq neft-file-extensions '("org" "txt"))
```

Run `M-x neft`.

## Customization

- `neft-directories`: roots or files to search.  Roots that do not exist
  are skipped with a warning above the results.
- `neft-file-extensions`: file extensions to search.
- `neft-recursive`: search child directories.
- `neft-case-sensitive`: match case sensitively by default.
- `neft-use-org-title`: prefer `#+title:` metadata over filename-derived
  titles.
- `neft-program`: an absolute path explicitly selects that executable.
  Otherwise, neft prefers its downloaded executable before resolving this
  name on `PATH`.
- `neft-binary-directory`: directory where a downloaded neft executable is
  installed, defaulting to `~/.emacs.d/neft/bin/`.
- `neft-auto-download-binary`: whether neft downloads a matching executable
  automatically.  `ask` (the default) prompts before downloading, `always`
  downloads without asking, and `never` only warns when no compatible
  executable is available.
- `neft-download-base-url`: base URL used to download prebuilt neft
  executables; override to point at a mirror.
- `neft-many-results-threshold`: switch point for compact snippets.
- `neft-snippets-when-many`: snippets per file for broad matches.
- `neft-snippets-when-few`: snippets per file for narrow matches.
- `neft-max-files`: cap on files returned per search, defaulting to 500; `0`
  means unlimited.  When the cap truncates a response, a notice is shown
  above the results.
- `neft-restore-window-configuration`: restore the previous window layout when
  quitting or killing the neft buffer.
- `neft-show-file-path-in-echo-area`: show the file path in the echo area when
  point moves over a result.
- `neft-compact-result-spacing`: omit blank lines between file results.
- `neft-input-method-composition-variables`: variables that mark an input
  method as mid-composition; see "Input methods" below.
- `neft-input-method-composing-functions`: extra predicates for the same
  purpose.

## Keys

Inside the `*neft*` buffer:

| Key | In the query row | On a result |
| --- | --- | --- |
| Printable characters | inserted into the query, through the active input method | -- |
| `RET` | confirm the input method's composition if one is in progress, otherwise rerun the search | open the file at the snippet line |
| `DEL`, `C-h` | delete backward in the query | -- |
| `g` | inserted as a character | `neft-refresh` |
| `q` | inserted as a character | `neft-quit` |
| `C-c C-k` | clear the query | clear the query |
| `C-c C-s` | toggle case sensitivity | toggle case sensitivity |
| `C-<down>` / `C-<up>` | move to the next/previous file result | same |

`g` and `q` are deliberately left unbound while point is in the query row, so
they reach `self-insert-command` -- and the active input method -- like any
other letter.

## Input methods

The query row is ordinary buffer text on line 1, so `C-\` and any input
method work there: SKK, mozc, and every Quail-based method, Japanese or not.
Three things make that reliable:

- A search re-render never rebuilds the query row.  It replaces only the
  results below it, leaving the row's text, markers, overlays, and point
  exactly as the input method left them.
- While an input method still holds un-committed input, the debounced search
  is postponed rather than run on half-composed text.  It is deferred, never
  dropped: the search happens on the first debounce tick after the text is
  committed.
- `RET` is handed to the input method for as long as it is composing, and only
  reruns the search otherwise.  This matters because an input method may
  implement its confirm key as advice on `newline` instead of as a keybinding:
  ddskk does, which is how `skk-egg-like-newline` works, so `RET` has to reach
  `newline` for a henkan to be confirmed.  With `skk-egg-like-newline` set,
  confirming inserts no newline; without it, the newline that follows is folded
  into a space, as it is for any other multi-line input.

Composition is detected without loading, or even requiring, any input-method
package:

- `neft-input-method-composition-variables` is a list of variable names that
  are non-nil during composition.  It defaults to `quail-translating`,
  `quail-converting`, `skk-henkan-mode`, and `mozc-preedit-in-session-flag`,
  which cover Quail, SKK, and mozc.  Unbound variables are ignored.
- `neft-input-method-composing-functions` is a list of predicates taking no
  arguments, for input methods whose state is not a single variable:

  ```elisp
  (add-to-list 'neft-input-method-composing-functions
               (lambda () (bound-and-true-p my-im-preedit-active)))
  ```

If an input method you use is not covered, adding its flag to either list is
all that is needed; nothing else in neft has to change.

## CLI

The executable can be used directly:

```sh
neft search --query="kensaku memo" --root="$HOME/notes" --extension=org --case-sensitive=false --use-org-title=true --max-files=500 --format=json
```

The output is JSON containing matched files, tags, snippet lines, line numbers,
and match ranges.

Search queries are split on whitespace.  A token like `:tag1:tag2:` filters
files to notes that have all listed tags, case-insensitively.  Text terms and
tag filters can be mixed, so `needle :work:` matches notes tagged `work` that
also contain `needle`.  To search for a literal tag-looking string in text,
escape it with a backslash, for example `\:work:`; use `\\:work:` to search for
a literal `\:work:`.

`neft version` reports the executable's build version and JSON protocol:

```sh
$ neft version
neft dev (protocol 2)
$ neft version --format=json
{"version":"dev","protocol":2,"args_stdin":true}
```

## Compatibility

Every search response carries a `protocol` field.  `neft.el` compares it
against its own expected protocol version and rejects a mismatched response
instead of misreading it, since a JSON schema change between versions could
otherwise be parsed incorrectly rather than failing loudly.

When you use a prebuilt binary, this is resolved automatically: `neft.el`
probes `neft version --format=json` and, on a mismatch, offers to download a
compatible build (see `neft-auto-download-binary` above).  When you build
from source, keep the two in sync by rerunning `make build` after updating
`neft.el`.

## Development

```sh
make build   # build the neft executable into bin/neft
make test    # run Go and ERT tests
make lint    # byte-compile, checkdoc, and package-lint neft.el
```

## Releasing

The version-download URL is derived from `neft.el`'s own `;; Version:`
header, not from the Go module.  Every release — including Go-only fixes —
must bump that header and push a matching `vX.Y.Z` tag together; otherwise
`neft-install-binary` will request a release that does not exist.

1. Bump the `;; Version:` header in `neft.el`.
2. Update `CHANGELOG.md`, moving `## Unreleased` entries under a new
   `## X.Y.Z - YYYY-MM-DD` heading.
3. Commit the changes.
4. Tag and push: `git tag vX.Y.Z && git push --tags`.
5. Verify that the release includes the four
   `neft-vX.Y.Z-<linux|windows>-<amd64|arm64>.tar.gz` archives and their
   matching `.sha256` files.

## License

MIT License.  See `LICENSE`.
