---
name: verify
description: Drive the real neft stack (Go binary + Emacs TUI in tmux) to verify changes end-to-end. Use before committing changes to neft.el or internal/search.
---

# Verifying neft end-to-end

The surface is an Emacs TUI backed by the `bin/neft` executable. Drive both
together; `make test` alone is not verification.

## Setup

```sh
make build                              # produces bin/neft
NOTES=$(mktemp -d)                      # Denote-style sample notes
printf '#+title: Alpha Note\n#+filetags: :work:\nneedle first\nsome 検索 text here\n' \
  > "$NOTES/20260101T000000--alpha-note__work.org"
# add more notes, including a subdirectory, for recursion coverage
```

CLI smoke test first (JSON on stdout):

```sh
bin/neft search --query needle --root "$NOTES" --format json
```

## Drive the TUI

```sh
tmux -L neftverify new-session -d -x 100 -y 28 \
  "emacs -nw -Q -L . --eval \"(progn (require 'neft) \
   (setq neft-program \\\"$PWD/bin/neft\\\") \
   (setq neft-directories '(\\\"$NOTES\\\")))\" -f neft"
```

- Type a query: `tmux -L neftverify send-keys "needle"` then `sleep 1`
  (0.15 s debounce + process round trip).
- Capture screen: `tmux -L neftverify capture-pane -p`.
- Cursor position (for point-restore checks):
  `tmux -L neftverify display -p '#{cursor_x},#{cursor_y}'`.
- Useful keys to exercise: `C-n` onto results, `g` (refresh), `RET`
  (open file at snippet line — check the mode line), `C-c C-s` (case
  label flips to `Search[S]`), `C-c C-k` (clear), `q` (quit restores
  the pre-neft window layout), `kensaku` (migemo must match 検索).
- Kill when done: `tmux -L neftverify kill-server`.

## Gotchas

- Empty query renders the recent-files list; that is the expected
  initial screen, not a failure.
- Batch Emacs cannot fire the debounce timer without
  `accept-process-output`; prefer the tmux TUI route.
