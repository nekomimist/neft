#!/usr/bin/env bash
# Record the neft demo GIF (and a still PNG) from the fictional notes in
# demo/notes.  Everything it needs lives under demo/, nothing is installed
# system-wide.
#
#   demo/record-demo.sh              # record + render
#   COLS=120 ROWS=32 demo/record-demo.sh
#
# Tools (built once into demo/.tools, git-ignored):
#   asciinema  python3 -m pip install --target demo/.tools/pylib asciinema
#   agg        CARGO_HOME=demo/.tools/cargo cargo install --locked \
#                --root demo/.tools --git https://github.com/asciinema/agg
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

TOOLS=$ROOT/demo/.tools
NOTES=$ROOT/demo/notes
OUTDIR=${OUTDIR:-$ROOT/docs/images}
CAST=$ROOT/demo/demo.cast
GIF=$OUTDIR/neft-demo.gif
PNG=$OUTDIR/neft-demo.png

# 120x32 reads better than 100x28: the result list and its snippets fit
# without scrolling, and the bottom padding stays small.
COLS=${COLS:-120}
ROWS=${ROWS:-32}
FONT=${FONT:-UDEV Gothic JPDOC}
THEME=${THEME:-github-dark}
FONT_SIZE=${FONT_SIZE:-18}
SOCKET=neftdemorec
SESSION=demo

export ASCIINEMA_CONFIG_HOME=$TOOLS/asciinema-config
export PYTHONPATH=$TOOLS/pylib
# Keep the recording self-contained: tmux's socket and asciinema's config
# both live under demo/.tools rather than in $HOME or /tmp.
export TMUX_TMPDIR=$TOOLS/tmux
mkdir -p "$TMUX_TMPDIR"

asciinema() { python3 -m asciinema "$@"; }

[ -x "$TOOLS/bin/agg" ] || { echo "agg not built; see header of $0" >&2; exit 1; }
[ -d "$NOTES" ] || { echo "missing $NOTES; run demo/gen-demo-notes.sh" >&2; exit 1; }
[ -x "$ROOT/bin/neft" ] || make -C "$ROOT" build

mkdir -p "$OUTDIR"
rm -f "$CAST"
tmux -L "$SOCKET" kill-server 2>/dev/null || true

# --- drive the TUI -----------------------------------------------------
# Type a string one character at a time so the GIF shows the result list
# narrowing as the query grows.
type_query() {
  local s=$1 i
  for ((i = 0; i < ${#s}; i++)); do
    tmux -L "$SOCKET" send-keys -t "$SESSION" -l "${s:i:1}"
    sleep "${TYPE_DELAY:-0.11}"
  done
}

key() { tmux -L "$SOCKET" send-keys -t "$SESSION" "$@"; }

drive() {
  sleep 3.0 # emacs start + initial recent-file list (65 notes, newest first)
  type_query "note"; sleep 2.0           # 59 files: over the 50-file
                                         # threshold, so compact snippets
  type_query " se"; sleep 2.0            # 19 files: drops below the
                                         # threshold, snippets turn rich
  type_query "arch"; sleep 1.8           # 5 files
  type_query " index"; sleep 2.4         # 2 files
  key C-c C-k; sleep 1.2                 # clear
  type_query ":emacs:"; sleep 2.4        # tag-only filter, 10 files
  key C-c C-k; sleep 0.8
  type_query "search :emacs:"; sleep 2.4 # text + tag mixed, 3 files
  key C-c C-k; sleep 0.8
  type_query "kensaku"; sleep 3.0        # migemo: romaji matches 検索, 8 files
  key C-Down; sleep 0.7                  # move across results
  key C-Down; sleep 1.8
  key q; sleep 1.0                       # quit restores the layout
  tmux -L "$SOCKET" kill-server 2>/dev/null || true
}

# The whole --eval form is passed inside a single-quoted shell word below, so
# it must not contain a single quote: use (quote neft) / (list ...) instead of
# 'neft / '(...).
EMACS_EVAL="(progn (require (quote neft)) (menu-bar-mode -1) \
(setq neft-program \"$ROOT/bin/neft\") \
(setq neft-directories (list \"$NOTES\")) \
(setq inhibit-startup-screen t))"

tmux -L "$SOCKET" new-session -d -s "$SESSION" -x "$COLS" -y "$ROWS" \
  "emacs -nw -Q -L '$ROOT' --eval '$EMACS_EVAL' -f neft"
sleep 1
tmux -L "$SOCKET" has-session -t "$SESSION" 2>/dev/null ||
  { echo "emacs failed to start under tmux" >&2; exit 1; }
tmux -L "$SOCKET" set-option -g status off
tmux -L "$SOCKET" set-option -g default-terminal xterm-256color

drive &
DRIVER=$!

asciinema rec --cols "$COLS" --rows "$ROWS" --overwrite \
  --command "tmux -L $SOCKET attach -t $SESSION" "$CAST"
wait "$DRIVER" 2>/dev/null || true
tmux -L "$SOCKET" kill-server 2>/dev/null || true

# --- render ------------------------------------------------------------
"$TOOLS/bin/agg" \
  --text-font-family "$FONT" \
  --theme "$THEME" \
  --font-size "$FONT_SIZE" \
  --idle-time-limit 2.5 \
  --last-frame-duration 3 \
  --fps-cap 24 \
  "$CAST" "$GIF"

# Still frame for the top of the README.  The last frame of the recording is
# the post-quit buffer, so pick a moment mid-demo instead: agg --select
# renders a single frame, which convert then flattens to PNG (-coalesce is
# required because agg emits delta frames).
STILL_AT=${STILL_AT:-80%}
"$TOOLS/bin/agg" \
  --text-font-family "$FONT" \
  --theme "$THEME" \
  --font-size "$FONT_SIZE" \
  --idle-time-limit 2.5 \
  --select "$STILL_AT" \
  "$CAST" "$OUTDIR/.still.gif"
convert "$OUTDIR/.still.gif" -coalesce -delete 0--2 "$PNG"
rm -f "$OUTDIR/.still.gif"

echo "cast: $CAST"
echo "gif:  $GIF ($(du -h "$GIF" | cut -f1))"
echo "png:  $PNG"
