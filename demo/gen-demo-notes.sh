#!/usr/bin/env bash
# gen-demo-notes.sh — (re)generate the fictional Denote note tree used for
# neft's README demo GIF.  Idempotent: it wipes demo/notes and rewrites every
# file from the heredocs below, then stamps each file's mtime to match its
# Denote identifier so the result list shows realistic, spread-out dates.
#
# Usage: demo/gen-demo-notes.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NOTES_DIR="$SCRIPT_DIR/notes"

rm -rf "$NOTES_DIR"
mkdir -p "$NOTES_DIR/projects" "$NOTES_DIR/journal"

# write_note <relative/path.org> <YYYYMMDDTHHMMSS> <Title> <tag:tag:...>
# Body comes from stdin (call with a heredoc).  Writes Denote front matter,
# then the body, then stamps the file's mtime to the identifier.
write_note() {
  local relpath="$1" ts="$2" title="$3" filetags="$4"
  local path="$NOTES_DIR/$relpath"
  local date_part="${ts:0:8}" time_part="${ts:9:6}"
  local iso="${date_part:0:4}-${date_part:4:2}-${date_part:6:2} ${time_part:0:2}:${time_part:2:2}:${time_part:4:2}"
  local datestr
  datestr="$(date -d "$iso" +'%Y-%m-%d %a %H:%M')"
  mkdir -p "$(dirname "$path")"
  {
    printf '#+title:      %s\n' "$title"
    printf '#+date:       [%s]\n' "$datestr"
    printf '#+filetags:   :%s:\n' "$filetags"
    printf '#+identifier: %s\n' "$ts"
    printf '\n'
    cat
  } > "$path"
  touch -t "${date_part}${time_part:0:4}.${time_part:4:2}" "$path"
}

# --- demo/notes/ (flat, 18 files: 12 English + 6 Japanese) ---------------

write_note "20250114T093000--emacs-config-cleanup__emacs_config.org" \
  "20250114T093000" "Emacs Config Cleanup" "emacs:config" <<'BODY'
* Goal
This note tracks the cleanup checklist for my init.el file.

* Problems found
- Three different completion frameworks were loaded at once.
- Half of the =use-package= blocks had no =:ensure= or =:defer= keyword.
- A leftover =(require 'cl)= pulled in the deprecated common lisp shim.

* Plan
1. Delete every package that has not been touched in two years.
2. Convert remaining requires to =use-package= with explicit =:defer t=.
3. Move theme and font settings into a dedicated =early-init.el=.

* Snippet worth keeping
#+begin_src emacs-lisp
(use-package which-key
  :defer 1
  :config (which-key-mode))
#+end_src

* Follow-up
- [ ] Benchmark startup time before and after with =emacs -Q --eval=.
- [ ] Write a short note for future me explaining why the native-comp cache
  lives outside the repo.
BODY

write_note "20240912T101500--emacs-org-capture-templates__emacs_config.org" \
  "20240912T101500" "Org Capture Templates" "emacs:config" <<'BODY'
* Why capture templates matter
A good capture template turns a fleeting idea into a permanent note in two
keystrokes.

* Current templates
- ~t~ files a new task into the inbox with a scheduled prompt.
- ~n~ drops a quick note into today's journal entry.
- ~m~ starts a meeting note with attendee and agenda placeholders.

* Meeting template
#+begin_src emacs-lisp
("m" "Meeting" entry (file+headline "meetings.org" "Inbox")
 "* %^{Title}\n:PROPERTIES:\n:DATE: %U\n:END:\n%?")
#+end_src

* Lessons learned
- Keep the prompt list short; a template nobody remembers is a template
  nobody uses.
- Bind capture to a global key so a note never has to wait for the right
  buffer.
- Review the inbox weekly and file every note away or delete it.

* Next step
Add a template for grocery lists that appends to a running note instead of
creating a new heading every time.
BODY

write_note "20241203T081200--emacs-package-management-notes__emacs_config.org" \
  "20241203T081200" "Emacs Package Management Notes" "emacs:config" <<'BODY'
* Two package managers, one config
This note compares package.el with straight.el after running both for a
month.

* package.el
- Ships with Emacs, so there is nothing extra to install.
- Updates are manual unless paired with a helper like paradox.
- Pinning a package to a specific commit is awkward.

* straight.el
- Builds packages from a lockfile, which makes a config reproducible on a
  new machine.
- Bootstrapping needs a short snippet at the top of early-init.el.
- Rebuilds are slower the first time after a fresh checkout.

* Decision
Sticking with straight.el for now because reproducibility across my laptop
and desktop matters more than raw startup speed.

* Reminder
- [ ] Freeze the lockfile before any conference talk that uses this config
  on stage.
- [ ] Keep this note updated whenever a package migration causes trouble.
BODY

write_note "20250406T143000--emacs-search-workflow-notes__emacs.org" \
  "20250406T143000" "Emacs Search Workflow Notes" "emacs" <<'BODY'
* Why neft exists
This note is about how I search my own notes inside Emacs without leaving
the editor.

* The old workflow
- =grep-find= worked but printed too much noise for a quick lookup.
- =helm-swoop= was fast within one buffer but did not cover the whole tree.
- Opening every candidate file by hand did not scale past a few hundred
  notes.

* The new workflow
neft builds a small search index in memory each time the query changes, so
a search across thousands of Denote files still feels instant while typing.

* Habits that help
- Type the query top-down: broad word first, then a tag filter to narrow
  it.
- Use =:emacs:= as a quick filter whenever the result list gets long.
- Press =C-<down>= to walk results instead of reaching for the mouse.

* Open question
Should the search index persist between sessions, or is rebuilding it on
every query fast enough that caching would only add complexity for no real
benefit?
BODY

write_note "20250620T090500--emacs-keybindings-cheatsheet__emacs_config.org" \
  "20250620T090500" "Emacs Keybindings Cheatsheet" "emacs:config" <<'BODY'
* Bindings I always forget
This note is the cheat sheet I check before a live demo so muscle memory
does not fail me on stage.

* Window management
- ~C-x o~ moves point to the other window.
- ~C-x 1~ keeps only the current window, useful right before a screen
  recording.
- ~C-x +~ balances all window sizes evenly.

* Buffer navigation
- ~C-x b~ switches buffers with completion.
- ~C-x C-b~ opens the full buffer list.
- ~M-.~ jumps to a definition; ~M-,~ jumps back.

* Editing
- ~M-^~ joins the current line with the previous one.
- ~C-M-\~ re-indents the marked region.
- ~M-;~ toggles a comment on the current line or region.

* Note to self
Print this cheat sheet on paper before the conference; relying on a second
monitor for it never works out.
BODY

write_note "20241028T173000--emacs-dired-tips__emacs.org" \
  "20241028T173000" "Emacs Dired Tips" "emacs" <<'BODY'
* Dired is underrated
This note collects small dired habits that save real time during a cleanup
pass.

* Marking
- ~% m~ marks every file matching a regular expression, handy before a
  bulk rename.
- ~t~ toggles all marks in the buffer at once.
- ~* .~ marks files by extension, useful when only the =.org= files need
  attention.

* Search inside dired
- ~M-s f C-s~ opens an incremental search that only looks at file names in
  the listing.
- Combine that search with a narrowed directory to find one stray file
  quickly.

* Renaming
- ~C-x C-q~ turns the listing into an editable buffer (=wdired-mode=); edit
  names like text and press ~C-c C-c~ to apply.
- Undo works normally inside wdired, so a bad batch rename is never fatal.

* Reminder
Dired's async operations queue politely, so a big move or copy will not
block editing this note.
BODY

write_note "20250219T110000--golang-full-text-search-tips__golang.org" \
  "20250219T110000" "Go Full-Text Search Tips" "golang" <<'BODY'
* Building a tiny search index in Go
This note is a practical checklist from building a small search index for
a side project.

* Tokenizing
- Lowercase everything before indexing; case-folding at query time is more
  expensive to repeat.
- Split on Unicode word boundaries with =unicode.IsLetter= rather than a
  naive space split.
- Strip a short stopword list only for ranking, never for exact-match
  search.

* Storage
- A map from token to sorted posting list is enough for a single-machine
  search index.
- Store byte offsets alongside doc IDs if snippets need to point back into
  the source file.
- =encoding/gob= is good enough for a cache file; nothing here needs a
  real database.

* Query time
- Intersect posting lists smallest-first to keep an AND query cheap.
- Cache the last few queries; incremental search means most keystrokes
  only add one letter.

* Gotcha
Rebuilding the whole search index on every file save was fine for a
thousand files and painfully slow for a hundred thousand; a debounce timer
fixed it without touching the index format.
BODY

write_note "20250801T160000--shell-ripgrep-vs-grep-notes__shell_cli.org" \
  "20250801T160000" "Ripgrep vs Grep Notes" "shell:cli" <<'BODY'
* Two different philosophies
This note compares plain grep against tools that keep a search index on
disk.

* ripgrep
- Walks the tree fresh every run, respecting =.gitignore= by default.
- No search index to go stale, which matters for a repo that changes
  every few minutes.
- Startup cost is close to zero, so it wins for ad-hoc one-off lookups.

* Indexed search tools
- A background search index (think ctags, or a Xapian-backed engine)
  answers a query before ripgrep would even finish walking the directory
  tree.
- The tradeoff is a stale index right after a bulk file rename, until the
  next rebuild.

* Rule of thumb
- Reach for ripgrep when the tree is small or changes constantly.
- Reach for an indexed search tool once the tree is big enough that a
  fresh walk takes longer than a coffee break.

* Command worth remembering
#+begin_src shell
rg --line-number --smart-case "TODO" .
#+end_src
BODY

write_note "20240715T133000--rust-error-handling-patterns__rust.org" \
  "20240715T133000" "Rust Error Handling Patterns" "rust" <<'BODY'
* Three styles I keep reaching for
This note is a running list of error-handling patterns that held up well
across a few Rust projects.

* thiserror for library code
- Define one enum per error domain and derive =Display= with
  =#[error("...")]=.
- Keep variants small; a caller should be able to match on them without
  guessing.

* anyhow for application code
- =anyhow::Result<T>= at the top of =main= keeps the binary from drowning
  in boilerplate.
- Add context with =.context("loading config")= right where the failure
  happens, not later.

* Option<Result<T, E>> traps
- This shape usually means two different failure modes got merged into
  one type by accident.
- Splitting it into a dedicated enum almost always reads better at the
  call site.

* Testing
- Prefer asserting on the error variant over asserting on the formatted
  message string.
- A formatted message is UI text and will drift; the variant is the
  actual contract.
BODY

write_note "20250509T084500--python-virtualenv-quick-reference__python.org" \
  "20250509T084500" "Python Virtualenv Quick Reference" "python" <<'BODY'
* Commands I look up every time
This note exists so I stop hunting through shell history for the same
three commands every month.

* Creating and activating
#+begin_src shell
python -m venv .venv
source .venv/bin/activate
#+end_src

* Freezing dependencies
- =pip freeze > requirements.txt= after every dependency change, not just
  before a release.
- Pin exact versions in requirements.txt; let a separate constraints file
  stay loose if needed.

* Common mistakes
- Forgetting to activate the venv before installing a package, which
  pollutes the system Python.
- Committing =.venv= to git by accident; add it to =.gitignore= on day one
  of a project.
- Mixing =pip= and =conda= in the same environment; pick one per project
  and stick with it.

* Cleanup
A stale virtualenv is cheap to delete and recreate, so when in doubt,
remove =.venv= and rebuild from =requirements.txt= rather than debugging a
half-broken environment.
BODY

write_note "20241116T192000--reading-notes-atomic-habits__reading.org" \
  "20241116T192000" "Reading Notes: Atomic Habits" "reading" <<'BODY'
* Why I picked this book up
A friend recommended this book after I complained about never finishing my
morning routine.

* Core idea
Habits compound the same way interest does; a one percent improvement each
day looks like nothing in the moment but adds up over a year.

* Ideas worth keeping
- Make the cue for a good habit obvious: leave the book on the pillow, not
  the shelf.
- Make a bad habit invisible instead of relying on willpower to resist it.
- Habit stacking: attach a new habit to an existing one instead of
  scheduling it separately.

* Where I disagree
The book leans hard on identity change as the mechanism, but for a small
habit a plain checklist worked just as well for me without any identity
story attached.

* Action items
- [ ] Stack a two-minute stretch onto the existing coffee routine.
- [ ] Keep a running note of streaks instead of trusting memory.
BODY

write_note "20260214T101000--gardening-balcony-tomatoes__gardening.org" \
  "20260214T101000" "Balcony Tomatoes Log" "gardening" <<'BODY'
* Setup
This note tracks the balcony tomato experiment for the season, mostly so
next year's plan does not repeat this year's mistakes.

* Varieties
- Cherry tomatoes did best in a narrow pot; the vines needed a taller
  stake by midsummer.
- A beefsteak variety struggled with so little direct sun and never fully
  ripened.

* Watering
- Morning watering beat evening watering; the leaves dried out before the
  cooler night air.
- A drip tray under the pot stopped root rot after the first soggy week.

* Pests
- Aphids showed up once basil was planted nearby instead of marigold.
- A diluted soap spray cleared them up within a week without harming the
  plant.

* Next season
- [ ] Skip the beefsteak variety; balcony sun is not enough for it.
- [ ] Start seedlings two weeks earlier than this year.
BODY

write_note "20250327T070000--emacs-nihongo-nyuryoku-settei__emacs_japanese.org" \
  "20250327T070000" "Emacs 日本語入力設定メモ" "emacs:japanese" <<'BODY'
* 目的
このノートは Emacs での日本語入力設定を見直した記録である。

* 現状の設定
- 日本語入力には skk を使っており、辞書は個人用の追加辞書で拡張している。
- ローマ字入力からひらがなへの変換は概ね快適だが、まれに変換候補が出ない語がある。
- キーバインドは C-\ で日本語入力の切り替えを行うよう設定している。

* migemo との組み合わせ
- neft の検索は migemo を使っているため、ローマ字で kensaku と打つだけで
  「検索」という日本語の単語にヒットする。
- この仕組みのおかげで、日本語ノートでも IME を切り替えずに検索語を入力できる。
- 検索対象のノートが増えても、体感の速度はほとんど変わらない。

* 今後の設定変更
- [ ] 辞書登録した専門用語を見直し、不要なものを整理する。
- [ ] 日本語入力のトグルキーをもう一箇所のマシンにも揃える。

* メモ
設定ファイルは init.el の中に日本語入力専用のセクションを作り、他の設定と
混ざらないようにしている。
BODY

write_note "20240822T213000--dokusho-noto-asai-nemuri__reading_japanese.org" \
  "20240822T213000" "読書ノート:『浅い眠り』" "reading:japanese" <<'BODY'
* この本について
架空の小説『浅い眠り』の読書ノートである。夜勤明けの主人公が眠れないまま
街を歩く話。

* 読書メモ
- 前半は淡々とした描写が続くが、後半で時間軸が入れ替わる構成が効いている。
- 主人公の独白が長い章があり、そこだけ読書のペースが落ちた。
- 会話文が少ない分、情景描写を丁寧に読む必要がある小説だった。

* 気に入った一節
「眠りは浅いほうが、夢を覚えていられる」という一文が印象に残った。

* 日本語の表現
- 方言混じりの会話がところどころにあり、標準語に慣れた読書だと最初は戸惑う。
- 漢字の使い方が独特で、あえてひらがなで書かれた語が多い。

* 次の読書リスト
- [ ] 同じ作者の前作を探して読む。
- [ ] 読書メモを月ごとにまとめ直す。
BODY

write_note "20260105T151500--kaihatsu-kankyo-kochiku-memo__golang_japanese.org" \
  "20260105T151500" "開発環境構築メモ" "golang:japanese" <<'BODY'
* 目的
新しいノート PC に開発環境を一から構築した際のメモ。

* インストールしたもの
- Go のツールチェインと gopls を導入し、開発時の補完を有効にした。
- Rust は rustup 経由でインストールし、開発用のツールチェインを stable に
  固定した。
- シェルの設定ファイルに PATH の追加設定をまとめて書いた。

* エディタ設定
- Emacs の設定に lsp-mode を追加し、日本語のコメントも問題なく表示される
  ことを確認した。
- 検索コマンドの設定も見直し、プロジェクト内の全文検索が快適になるように
  した。

* つまずいた点
- 開発環境によって改行コードの設定が違い、最初のコミットで差分が大量に
  出てしまった。
- 検索が遅いと感じたら、まずインデックス関連の設定を疑うとよいと分かった。

* 今後
- [ ] 開発環境の構築手順をスクリプト化して再現性を上げる。
- [ ] 新しいマシンでも同じ設定を素早く適用できるようにする。
BODY

write_note "20251003T124500--kyoto-ryoko-keikaku-memo__travel_japanese.org" \
  "20251003T124500" "京都旅行計画メモ" "travel:japanese" <<'BODY'
* 旅行の概要
秋に京都へ三泊四日で行く計画のメモ。紅葉のピークに合わせて日程を組む。

* 行きたい場所
- 朝一番で人の少ない寺を回り、昼から市街地の店を見る計画にする。
- 二日目は少し足を延ばして郊外の庭園まで行く。
- 三日目は予備日にして、天気を見て予定を入れ替える。

* 宿泊
- 一泊目は駅近くの宿を予約済み。
- 二泊目以降はまだ空室があるか確認が必要。

* 持ち物
- 歩きやすい靴と折りたたみ傘。
- 御朱印帳を忘れずに持っていく。

* 予算メモ
- 交通費と宿泊費でおおよその上限を決めておき、食事は現地で柔軟に決める。

* 次にやること
- [ ] 二泊目の宿を確定する。
- [ ] 拝観時間を事前に調べておく。
BODY

write_note "20250630T183000--miso-shiru-recipe-memo__cooking_japanese.org" \
  "20250630T183000" "味噌汁レシピメモ" "cooking:japanese" <<'BODY'
* 基本の作り方
だしを取ってから味噌を溶き入れる、いつもの味噌汁の手順メモ。

* 材料
- 昆布と鰹節でだしを取る。
- 豆腐、わかめ、長ねぎを具に使うことが多い。
- 味噌は米味噌と麦味噌を半々で合わせると味がまろやかになる。

* 手順
1. 昆布を水に浸けて一晩置く。
2. 弱火にかけて沸騰直前に昆布を取り出す。
3. 鰹節を加えてひと煮立ちさせてから漉す。
4. 具材に火を通してから味噌を溶き入れる。

* コツ
- 味噌は煮立たせすぎると香りが飛ぶので、火を止める直前に入れる。
- 具材は火の通りにくいものから先に鍋に入れる。

* 次に試したいこと
- [ ] 煮干しだしのバージョンも試す。
- [ ] 具に油揚げを足してみる。
BODY

write_note "20260327T093000--niwa-zukuri-memo__gardening_japanese.org" \
  "20260327T093000" "庭づくりメモ" "gardening:japanese" <<'BODY'
* 今年の庭づくり
狭い庭を少しずつ整えている記録。

* やったこと
- 花壇の縁をレンガで囲み、雑草が入り込みにくいようにした。
- 日当たりの良い場所にハーブを植え、日陰には日陰に強い植物を選んだ。

* 失敗した点
- 水はけの悪い場所にラベンダーを植えてしまい、根腐れさせてしまった。
- 剪定の時期を間違えて、花付きが悪くなった木がある。

* 道具
- 剪定ばさみとレーキは新調してよかった。作業効率がかなり上がった。

* 来年の計画
- [ ] 水はけの悪い場所は別の植物に置き換える。
- [ ] 剪定の時期をカレンダーに書いておく。
BODY

# --- demo/notes/projects/ (6 files: 4 English + 2 Japanese) --------------

write_note "projects/20250115T101500--project-nimbus-kickoff-meeting-notes__meeting_project.org" \
  "20250115T101500" "Project Nimbus Kickoff Meeting Notes" "meeting:project" <<'BODY'
* Attendees
Four people from the core team joined the kickoff call for Project Nimbus,
plus one observer from a partner team.

* Goals for the quarter
- Ship a working prototype of the notification pipeline by the end of the
  quarter.
- Agree on a shared vocabulary for the project so status updates stop
  needing translation between teams.
- Decide who owns the weekly status note.

* Decisions
- Weekly sync moves to Tuesday mornings to avoid the Monday backlog
  crunch.
- Status updates go into a shared note instead of a chat thread that
  scrolls away.
- Any scope change needs a short written note before the next sync, not
  just a verbal heads-up.

* Open questions
- Who searches for prior art before the design phase starts?
- What does "done" mean for the prototype milestone?

* Action items
- [ ] Circulate this note to the observer team by Friday.
- [ ] Book the room for the design review two weeks out.
BODY

write_note "projects/20250422T134500--project-nimbus-search-index-design__project.org" \
  "20250422T134500" "Project Nimbus Search Index Design" "project" <<'BODY'
* Problem
Project Nimbus needs to let users find a document across a few hundred
thousand records without waiting more than a second.

* Approach
We are building a small search index per tenant instead of one shared
index, so a noisy tenant cannot slow down anyone else's search.

* Index structure
- Each search index is a set of inverted posting lists keyed by
  normalized token.
- A separate small index holds tag filters, since tag lookups are
  exact-match and do not need the same ranking machinery as free-text
  search.

* Update strategy
- Writes append to a small delta index and merge into the main search
  index nightly.
- Reads check both the delta and the main index and merge results before
  ranking.

* Risks
- A tenant with a huge burst of writes could grow the delta index faster
  than the merge job can keep up; we plan to alert on delta size before
  that becomes a customer problem.

* Next step
- [ ] Prototype the merge job against a synthetic dataset.
- [ ] Write a short note comparing this design against a single shared
  search index.
BODY

write_note "projects/20250910T161000--project-nimbus-roadmap-notes__project.org" \
  "20250910T161000" "Project Nimbus Roadmap Notes" "project" <<'BODY'
* Current quarter
Project Nimbus is past the prototype stage and moving toward a limited
beta with three external teams.

* Milestones
- [X] Notification pipeline prototype shipped and stable for two weeks.
- [ ] Limited beta with three design-partner teams.
- [ ] Public roadmap note published once the beta feedback is in.

* Risks worth tracking
- The beta teams use very different data shapes; the schema may need
  another revision.
- One dependency team has not confirmed their delivery date yet.

* Staffing
Two engineers roll off Project Nimbus at the end of the quarter to join
another project, so onboarding their replacements early matters more than
usual.

* Communication
- A short status note goes out every Friday regardless of how much
  changed that week.
- Big changes still get their own note instead of being buried in the
  weekly summary.

* Next review
Scheduled for the first week of the following quarter, once beta feedback
has had time to settle.
BODY

write_note "projects/20260118T091500--project-nimbus-standup-meeting-notes__meeting_project.org" \
  "20260118T091500" "Project Nimbus Standup Meeting Notes" "meeting:project" <<'BODY'
* Format
A fifteen-minute standup, three questions each: what shipped, what is
next, what is blocking.

* Notes from this week
- The notification pipeline passed its load test at twice the expected
  peak traffic.
- The beta onboarding doc still needs a review pass before it goes out to
  partner teams.
- One blocker: a partner team's staging environment has been down since
  Monday.

* Decisions made in standup
- Move the blocked partner's onboarding call to next week instead of
  waiting on their fix.
- Pull one engineer onto the onboarding doc for the rest of the week.

* Parking lot
Longer discussions get parked here instead of derailing the fifteen
minutes:
- Whether the pipeline needs a dead-letter queue before beta.
- Whether the roadmap note format needs a lighter template.

* Reminder
Keep this note terse; a standup note that reads like a novel defeats the
point of a fifteen-minute meeting.
BODY

write_note "projects/20250705T103000--nimbus-kaihatsu-noto__project_japanese.org" \
  "20250705T103000" "プロジェクト・ニンバス開発ノート" "project:japanese" <<'BODY'
* 概要
Project Nimbus の開発ノート。今週やったことと次にやることをまとめる。

* 今週やったこと
- 通知パイプラインの開発を進め、負荷テストを一通り通した。
- 検索まわりの実装を見直し、タグ絞り込みとの組み合わせを開発チームで
  確認した。
- ベータ版参加チーム向けのドキュメントを日本語版でも用意した。

* わかったこと
- 検索インデックスの再構築が思ったより重く、夜間バッチに寄せる開発判断
  をした。
- 開発環境の設定差異でテストが不安定になっていたことが分かった。

* 来週の予定
- [ ] 検索結果のランキングロジックを開発チームでレビューする。
- [ ] ベータ参加チームからのフィードバックを開発ノートにまとめ直す。

* メモ
このノートは英語版の開発ノートと内容を合わせつつ、日本語話者向けに補足を
加えている。
BODY

write_note "projects/20260222T140000--nimbus-gijiroku-memo__meeting_japanese.org" \
  "20260222T140000" "ニンバス会議議事録" "meeting:japanese" <<'BODY'
* 会議概要
Project Nimbus の定例会議の議事録。参加者は開発チームとベータ参加チーム
の担当者。

* 決定事項
- 通知の初期設定をベータ参加チームごとにカスタマイズできるようにする。
- 会議の頻度を隔週から毎週に変更する。
- 議事録は日本語と英語の両方で残す。

* 議論になった点
- タイムゾーンの設定が原因で通知が意図しない時間に届く不具合が報告された。
- 議事録のフォーマットを簡潔にすべきという意見が出た。

* 宿題
- [ ] 通知設定のデフォルト値を見直す。
- [ ] 次回までにタイムゾーン周りの不具合を修正する。

* 次回
来月上旬に次回会議を予定している。
BODY

# --- demo/notes/journal/ (6 files: 4 English + 2 Japanese) ---------------

write_note "journal/20240605T070000--running-morning-routine-notes__running.org" \
  "20240605T070000" "Morning Running Routine Notes" "running" <<'BODY'
* Why I log this
This note is a running log of sorts, mostly to catch overtraining before
it catches me.

* This week
- Monday: easy 5k, felt sluggish for the first kilometer then settled in.
- Wednesday: interval session, six repeats at a hard pace with a short jog
  between each.
- Saturday: long run, slower than planned because of the heat.

* What is working
- A short warmup walk before running cuts my first-kilometer sluggishness
  almost every time.
- Logging resting heart rate each morning catches fatigue a day before it
  shows up in a run.

* What is not working
- Skipping the cooldown stretch after interval days; my calves complain
  by Thursday.
- Running the same loop every day gets mentally harder than the mileage
  itself would suggest.

* Adjustment for next week
- [ ] Add a second easy route to break up the routine.
- [ ] Do not skip the cooldown stretch, no matter how short the run was.
BODY

write_note "journal/20241220T192500--movie-notes-scifi-marathon__movie.org" \
  "20241220T192500" "Sci-Fi Marathon Notes" "movie" <<'BODY'
* The lineup
A weekend marathon of three lesser-known science fiction films, picked
mostly because none of them had been seen before.

* First film
A slow-burn story about a generation ship losing its navigation records.
The pacing dragged in the middle third but the ending recontextualized
nearly everything before it.

* Second film
A tighter film about a research station cut off from contact. Strong
performances carried a plot that was otherwise fairly predictable.

* Third film
An anthology film with three loosely connected segments. The middle
segment was the strongest by a wide margin; the other two felt like
filler around it.

* Overall notes
- Watching three films back to back is one too many; two would have left
  room to actually discuss each one properly.
- The slow-burn generation ship film is the one worth rewatching.

* Next marathon
- [ ] Pick a tighter theme next time instead of a broad genre.
BODY

write_note "journal/20250514T081500--travel-hokkaido-itinerary-draft__travel.org" \
  "20250514T081500" "Hokkaido Itinerary Draft" "travel" <<'BODY'
* Rough plan
A five-day trip to Hokkaido in early summer, before the lavender season
gets crowded.

* Day by day
- Day 1: arrive, settle in, short walk near the hotel to reset after the
  flight.
- Day 2: rent a car and drive north along the coast, no fixed schedule.
- Day 3: hiking day, weather permitting; a rain backup plan is a museum
  visit.
- Day 4: farm country, flower fields, and a slow lunch somewhere without a
  reservation.
- Day 5: return the car early and spend the last hours near the airport
  town.

* Packing notes
- Layers matter more than warmth; the temperature swing morning to
  afternoon is large.
- Bring a proper rain jacket instead of relying on an umbrella for the
  hiking day.

* Budget
Car rental and fuel are the biggest line items; food is cheaper than
expected once out of the city center.

* Still to confirm
- [ ] Book the rental car before the early-summer rate increase.
- [ ] Check whether the museum backup plan needs advance tickets.
BODY

write_note "journal/20250829T150000--cooking-weekend-ramen-notes__cooking.org" \
  "20250829T150000" "Weekend Ramen Notes" "cooking" <<'BODY'
* The project
Making ramen broth from scratch over a weekend, since the quick versions
never taste quite right.

* Broth
- Roasted the bones before simmering; the color and depth of flavor
  improved noticeably.
- Simmered gently rather than at a rolling boil, which kept the broth
  clearer.
- Skimmed impurities every twenty minutes for the first two hours.

* Tare
- A simple soy-based tare with a little mirin and dried shiitake worked
  better than a more complicated recipe tried the previous month.

* Noodles
Store-bought noodles were fine this round; homemade noodles are a project
for another weekend once the broth process is dialed in.

* Toppings
- Soft-boiled eggs marinated overnight in leftover tare.
- Scallions, a little chili oil, and nothing else; the broth carries the
  bowl.

* Notes for next time
- [ ] Start the broth a day earlier to leave more time for the tare.
- [ ] Try roasting the vegetables along with the bones next time.
BODY

write_note "journal/20240630T221000--dokusho-nikki-natsu__reading_japanese.org" \
  "20240630T221000" "読書日記:夏" "reading:japanese" <<'BODY'
* この夏の読書
図書館の検索システムをよく使った夏だった。読みたい本を先に検索してから
借りに行く習慣がついた。

* 読んだ本
- 短編集を一冊読み終えた。通勤時間に読むにはちょうどいい分量だった。
- 長編小説は途中で一度止まってしまい、読書のペースが崩れた。

* 読書の記録方法
- 読了日と簡単な感想だけをこのノートに残すようにしている。
- 検索しやすいように、本のタイトルは正式名称で書くようにした。

* 気づいたこと
- 読書は静かな時間帯にまとめて読んだほうが集中できる。
- 図書館の予約検索は混んでいる時期を避けるとすぐに順番が回ってくる。

* 来月の予定
- [ ] 読書リストの積読分を減らす。
- [ ] 気になっている新刊を検索して予約する。
BODY

write_note "journal/20260503T113000--kaigi-gijiroku-6gatsu__meeting_japanese.org" \
  "20260503T113000" "会議議事録:6月" "meeting:japanese" <<'BODY'
* 会議の目的
6月の定例会議の議事録。今期の振り返りと来期の設定を話し合った。

* 話し合った内容
- 今期の目標達成状況を各自が簡単に報告した。
- 来期の目標設定について、もう少し具体的な数値を入れることになった。
- 日本語話者向けの資料が不足しているという意見が出た。

* 決定事項
- 来期の目標設定シートを来週までに各自が提出する。
- 資料は日本語と英語の両方で用意する。

* 宿題
- [ ] 目標設定シートのテンプレートを共有する。
- [ ] 日本語資料の担当者を決める。

* 次回予告
次回は来期のキックオフを兼ねる予定。
BODY

# --- demo/notes/ additions, batch 2 (flat, 21 files: 14 English + 7 Japanese) ---

write_note "20240610T090000--docker-local-dev-notes__docker.org" \
  "20240610T090000" "Docker Local Dev Notes" "docker" <<'BODY'
* Why this note exists
This note is a list of container habits that keep local development
calm once more than two containers are involved.

* Service layout
- One compose file per environment, not one giant file with profiles for
  everything.
- Named volumes for anything that should survive a container rebuild;
  bind mounts only for source code.
- Every service gets a healthcheck so dependent services do not start
  against a database that is still booting.

* Networking
- Services talk to each other by service name, never by localhost, since
  each container has its own loopback.
- Only the gateway service publishes a port to the host machine.

* Common mistakes
- Forgetting =depends_on= does not wait for readiness, only for the
  container to start.
- Leaving old volumes around after a schema change and wondering why
  migrations look like they never ran.

* Snippet worth keeping
#+begin_src yaml
healthcheck:
  test: ["CMD", "pg_isready", "-U", "app"]
  interval: 5s
  retries: 10
#+end_src

* Follow-up
- [ ] Add a healthcheck to the queue worker service too.
- [ ] Document the teardown command that also drops volumes.
BODY

write_note "20240705T140000--sql-query-optimization-notes__sql.org" \
  "20240705T140000" "SQL Query Optimization Notes" "sql" <<'BODY'
* Starting point
This note collects the checklist I run through before blaming the
database for a slow page.

* First checks
- Run =EXPLAIN ANALYZE= before changing anything; guessing wastes more
  time than reading the plan.
- Confirm an index actually exists on the join and filter columns before
  assuming the planner is being dumb.
- Check whether statistics are stale after a big bulk load.

* Common fixes
- Replace a correlated subquery with a join when the subquery runs once
  per outer row.
- Add a composite index in the order the query filters, not the order
  columns happen to be defined in the table.
- Paginate with a keyset instead of =OFFSET= once a table gets large;
  offset pagination gets slower the deeper a user paginates.

* Gotcha
A query that looks fine on a laptop with a thousand rows can fall over
in production with ten million rows; always test against a realistic
data size before calling a fix done.

* Follow-up
- [ ] Write a short runbook for the on-call rotation covering these
  checks in order.
- [ ] Add the slow-query log threshold to the deploy checklist.
BODY

write_note "20240801T110000--kagi-shiken-benkyo-noto__study_japanese.org" \
  "20240801T110000" "資格試験勉強ノート" "study:japanese" <<'BODY'
* このノートについて
秋の資格試験に向けた勉強の記録ノートである。

* 勉強方法
- 過去問を検索してまとめたサイトを見つけ、まずそこから解き始めた。
- 参考書の読書を毎朝三十分だけと決めて続けている。
- わからない用語が出るたびに検索して、意味をこのノートに書き足している。

* 進捗
- 過去問は三年分を一周した。二周目は間違えた問題だけに絞る予定。
- 苦手分野がはっきりしてきたので、そこだけ参考書を読み直している。

* 気づいたこと
- 検索してすぐ答えが見つかる問題より、自分の言葉で説明できるかを確認する
  問題のほうが本番で効いてくると感じた。
- 読書のペースを上げすぎると内容が頭に残らないので、今のペースを保つ。

* 今後の予定
- [ ] 苦手分野の過去問をもう一度検索して集め直す。
- [ ] 試験一週間前から総復習のスケジュールを組む。
BODY

write_note "20240918T193000--coffee-brewing-notes__coffee.org" \
  "20240918T193000" "Coffee Brewing Notes" "coffee" <<'BODY'
* Why I keep this log
This note tracks brew ratios and a grind dial that finally taste
consistent from one morning to the next.

* Current setup
- Pour-over with a 1:16 ratio, water just off the boil.
- A slightly coarser grind than the default the grinder ships with; the
  factory setting ran bitter.
- Bloom for thirty seconds before the main pour.

* What changed the most
- Weighing water instead of eyeballing it fixed more inconsistency than
  any change to the grind.
- Rinsing the paper filter first removed a papery taste I had stopped
  noticing until it was gone.

* Beans
- Washed beans give a cleaner, brighter cup; naturals lean heavier and
  fruitier, which is nice for an afternoon cup but not for the first one.

* Next experiment
- [ ] Try a slightly hotter water temperature for darker roasts only.
- [ ] Log grind size numerically instead of by memory.
BODY

write_note "20241005T081500--kare-zukuri-noto__curry_japanese.org" \
  "20241005T081500" "カレー作りノート" "curry:japanese" <<'BODY'
* このノートについて
週末に作るカレーの手順をまとめておくノート。

* 材料
- 玉ねぎは飴色になるまでじっくり炒めることが一番大事だと分かった。
- スパイスはクミン、コリアンダー、ターメリックを基本に、辛さは好みで
  調整する。
- 隠し味にヨーグルトを少し加えると酸味と深みが出る。

* 手順
1. 玉ねぎを弱火で四十分ほど炒める。
2. スパイスを加えて香りが立つまで炒め合わせる。
3. 肉と水を加えて煮込む。
4. 最後にヨーグルトを加えて味を調える。

* うまくいかなかった点
- 玉ねぎを炒める時間を短縮しようとして焦げ付かせてしまったことがある。
- スパイスを入れる順番を変えたら香りが弱くなった。

* 次に試したいこと
- [ ] レシピ本をもう少し読み込んで、豆を使うバージョンも試す。
- [ ] スパイスの配合をノートに数値で残しておく。
BODY

write_note "20241112T153000--home-network-router-notes__networking.org" \
  "20241112T153000" "Home Network Router Notes" "networking" <<'BODY'
* Why this note exists
This note is a running list of everything I had to reconfigure after
swapping the home router for a faster one.

* VLANs
- Guest network sits on its own VLAN with internet access only, no route
  to the printer or the file server.
- IoT devices share a separate VLAN so a compromised light bulb cannot
  reach the laptop on the network.

* DNS
- Local DNS entries point short hostnames at the file server and the
  printer instead of remembering IP addresses.
- Ad-blocking at the router level cuts noise across every device at
  once, phones included.

* Wi-Fi
- Splitting the 2.4GHz and 5GHz networks into separate names made it
  obvious which devices were stuck on the slower band.
- Channel width matters less than channel congestion; a scan of nearby
  networks found a quieter channel than the default.

* Follow-up
- [ ] Write down the VLAN tagging config before I forget it again.
- [ ] Set a reminder to update firmware quarterly.
BODY

write_note "20241225T101500--board-game-night-notes__games.org" \
  "20241225T101500" "Board Game Night Notes" "games" <<'BODY'
* Why keep this log
This note is a running log of table rules invented after every messy
rules dispute at game night.

* Rules that stuck
- Ties in the auction game go to whoever bid first, not whoever shouts
  loudest.
- A player may not table talk about another player's hand once cards are
  drawn for the round.
- New players get a one-round grace period before scoring counts.

* Games in rotation
- A trading game that plays best with exactly four; five turns it into a
  waiting game.
- A cooperative game that lives or dies on whether someone reads the
  rulebook out loud first.
- A quick filler game for when someone has to leave early.

* Lessons learned
- Explaining the whole rulebook up front loses people; teach the first
  round and explain edge cases as they come up.
- Keep score on paper, not memory; every dispute this year came from
  someone misremembering a total.

* Next game night
- [ ] Try the new cooperative game everyone has been asking about.
- [ ] Print house rules and tape them inside the game box lid.
BODY

write_note "20250108T090000--emacs-elisp-package-notes__emacs.org" \
  "20250108T090000" "Emacs Elisp Package Notes" "emacs" <<'BODY'
* Why this note exists
This note tracks what I learned writing a small elisp package from
scratch instead of just editing config files.

* Package structure
- One feature per file, with a clear =provide= at the bottom matching the
  file name.
- Autoloads on the interactive commands only; internal helpers stay
  plain functions.
- A short commentary header at the top explaining what the package does
  in two sentences, no more.

* Testing
- ERT tests live in a separate file and load the package with
  =require=, not by loading source directly.
- Mocking a buffer with =with-temp-buffer= made most tests fast and
  independent of the real editor state.

* Byte-compiling
- =byte-compile-error-on-warn= caught more real bugs than any manual
  review during development.
- A stray free variable warning almost always means a missing
  =defvar= or a genuine typo.

* Checkdoc
Running checkdoc before every commit keeps docstrings honest; it flags
missing periods and mismatched argument names long before a reviewer
would.

* Follow-up
- [ ] Add a changelog entry template for future releases.
- [ ] Package on the usual archive once the API settles down.
BODY

write_note "20250203T173000--yoga-shukan-noto__yoga_japanese.org" \
  "20250203T173000" "ヨガ習慣ノート" "yoga:japanese" <<'BODY'
* このノートについて
毎朝のヨガを習慣にするための記録ノート。

* 今のところの流れ
- 起きてすぐ、着替える前に十分だけマットに座ることにしている。
- 呼吸を整えるポーズから始めて、最後に軽いストレッチで終える。
- 週末は少し長めに、平日は短く、を基本にしている。

* うまくいっていること
- アラームを鳴らす前にマットを敷いておくと、始めるまでの迷いが減る。
- 体調が悪い日は無理せず呼吸だけにする、という基準を決めたら続けやすく
  なった。

* うまくいっていないこと
- 出張中は環境が変わって、ついサボってしまう週がある。
- 新しいポーズの動画を見つけて試すと、逆に続かなくなることがある。

* 来月の目標
- [ ] 出張中でもできる短いルーティンを一つ決めておく。
- [ ] 月末に体の変化をこのノートに書き残す。
BODY

write_note "20250308T121500--spanish-language-learning-notes__language.org" \
  "20250308T121500" "Spanish Language Learning Notes" "language" <<'BODY'
* Why this note exists
This note collects what has actually stuck after a year of casual
Spanish study, as opposed to what I meant to remember.

* What worked
- Ten minutes of spaced repetition every morning beat any weekend
  cramming session by a wide margin.
- Watching shows with Spanish subtitles instead of English ones forced
  me to read faster.
- A short daily journal entry in broken Spanish, corrected later, taught
  more grammar than any workbook chapter.

* What did not work
- Grammar drills in isolation, without a sentence to hang them on, never
  stuck for more than a day.
- Trying to learn vocabulary lists longer than about twenty words at a
  time; recall dropped off a cliff past that point.

* Current focus
- Subjunctive mood, which still trips me up in casual conversation more
  than any other tense.
- Regional vocabulary differences, since the shows I watch use different
  words than the textbook.

* Next steps
- [ ] Find a conversation partner instead of relying on solo study.
- [ ] Keep the daily journal entry going even on days it feels pointless.
BODY

write_note "20250415T091500--puroguramingu-gakushu-noto__study_japanese.org" \
  "20250415T091500" "プログラミング学習ノート" "study:japanese" <<'BODY'
* このノートについて
独学でプログラミングを勉強し直しているときの開発ノート。

* 今やっていること
- 簡単な検索アプリを自作しながら、テストの書き方を学び直している。
- エラーメッセージが日本語で出ないことが多く、英語のまま検索して読む
  習慣がついた。
- 開発環境の設定に思ったより時間がかかったが、一度整えると快適になった。

* 学んだこと
- コードを書く時間より、エラーを検索して原因を理解する時間のほうが
  長いと実感した。
- 読書だけで理解した気になっていた部分も、実際に開発してみると理解が
  浅かったと気づいた。

* つまずいたところ
- 日本語の技術記事は情報が古いことがあり、公式ドキュメントを検索した
  ほうが早い場合が多かった。
- 開発環境をクリーンにしてから、逆に動かなくなった機能があった。

* 次にやること
- [ ] 自作の検索アプリにタグ絞り込み機能を追加する。
- [ ] 学んだことを月に一度この開発ノートにまとめ直す。
BODY

write_note "20250503T160000--book-club-discussion-notes__reading.org" \
  "20250503T160000" "Book Club Discussion Notes" "reading" <<'BODY'
* This month's pick
A slow-burn novel about a lighthouse keeper, chosen mostly because
nobody in the group had read anything by that author before.

* Discussion highlights
- Half the group thought the ending was too abrupt; the other half
  thought it was the whole point.
- The unreliable narrator device split the room more than any book we
  have read this year.
- Someone pointed out a detail in chapter three that recontextualized
  the entire second act, which nobody else had caught.

* Questions that came up
- Did the author intend the ambiguity, or did the ending just run out of
  pages?
- Would this book work as well without the framing device around it?

* Rating
Group average landed around a seven out of ten, with a wide spread from
four to nine.

* Next pick
- [ ] Vote on next month's book by the usual poll.
- [ ] Whoever nominates the winning book writes the first three
  discussion questions.
BODY

write_note "20250517T074500--emacs-org-agenda-notes__emacs.org" \
  "20250517T074500" "Emacs Org Agenda Notes" "emacs" <<'BODY'
* Why this note exists
This note documents the custom agenda views built up over a year of
actually using org-mode for planning instead of just collecting files.

* Custom views
- A daily view that shows only today's scheduled items and anything
  overdue, nothing further out.
- A weekly review view grouped by tag instead of by date, which makes it
  obvious when one project has been neglected.
- A someday view for tasks with no date, reviewed once a month instead
  of every day.

* Todo states
- Three states turned out to be enough: todo, in progress, done. A
  fourth state for blocked items just became a place tasks went to be
  forgotten.
- Logging a timestamp on every state change made the weekly review much
  easier to write.

* Habits that help
- Capture first, file later; deciding where a task belongs while
  capturing it slows everything down.
- Archive done tasks weekly so the agenda buffer stays quick to scan.

* Follow-up
- [ ] Trim the someday list; half of it will never actually happen.
- [ ] Add a monthly view for recurring bills.
BODY

write_note "20250608T133000--hikkoshi-junbi-memo__life_japanese.org" \
  "20250608T133000" "引っ越し準備メモ" "life:japanese" <<'BODY'
* この記録について
来月の引っ越しに向けた準備の覚え書き。

* やること一覧
- 不要な家具を先に処分し、荷物の総量を減らしてから梱包を始める。
- 電気、ガス、水道の手続きは引っ越しの二週間前までに済ませる。
- 郵便物の転送手続きを忘れずに行う。

* 梱包のコツ
- 箱には中身と搬入先の部屋名を大きく書いておくと、荷解きが早くなる。
- 割れ物は新聞紙より緩衝材のほうが安心して包める。

* 業者とのやりとり
- 見積もりは二社に依頼して比較した。荷物の量を正確に伝えると差が出にくい。
- 当日の作業員の人数と到着時間を前日に確認しておく。

* 忘れがちなこと
- 冷蔵庫の中身を計画的に減らしておかないと、直前に慌てることになる。
- 近隣への挨拶を引っ越し当日ではなく前日までに済ませる。

* 直前の確認
- [ ] 荷造りの最終チェックリストを作る。
- [ ] 旧居の掃除道具だけは最後まで箱に入れない。
BODY

write_note "20250714T091500--photography-settings-notes__photography.org" \
  "20250714T091500" "Photography Settings Notes" "photography" <<'BODY'
* Why this note exists
This note collects camera dials worth remembering before the next
shoot instead of relearning them from scratch every time.

* Golden hour
- Shoot in aperture priority around f/4 to keep the background soft
  without losing the subject.
- Auto white balance drifts warm during golden hour; a manual Kelvin
  value keeps skin tones consistent across a series.

* Indoor available light
- Raise ISO before slowing shutter speed below what handheld shots can
  tolerate; a blurry low-ISO shot is worse than a grainy sharp one.
- A wide aperture lens earns its price back the first time a room turns
  out dimmer than expected.

* Post-processing
- Shoot raw, always; a blown highlight in raw often still has detail
  that a jpeg would have thrown away permanently.
- Keep an export preset per lighting condition instead of adjusting
  every photo from a blank slate.

* Gear checklist
- [ ] Charge both batteries the night before, not the morning of.
- [ ] Format cards after backing up, never before.
BODY

write_note "20250722T163000--guitar-practice-notes__music.org" \
  "20250722T163000" "Guitar Practice Notes" "music" <<'BODY'
* Why this note exists
This note is a running record of practice time, mostly to prove to
myself that slow progress is still progress.

* Current routine
- Ten minutes of scales at a metronome tempo slower than feels
  necessary, since speed without accuracy just cements bad habits.
- A short chord-change drill focused on whichever transition felt
  worst yesterday.
- One song worked on end to end, even the parts that are already solid.

* Breakthroughs
- Practicing with a metronome on beat two and four instead of every beat
  exposed timing problems that felt fine before.
- Recording practice on a phone and listening back caught mistakes my
  ears skipped over in the moment.

* Frustrations
- A barre chord that still buzzes no matter how the thumb position
  changes; probably a setup issue with the guitar itself, not technique.

* Next focus
- [ ] Book a setup check with a local shop for the buzzing string.
- [ ] Learn the bridge section of the song properly instead of skipping
  it every time.
BODY

write_note "20250808T101500--kakeibo-noto__life_japanese.org" \
  "20250808T101500" "家計簿ノート" "life:japanese" <<'BODY'
* この記録について
毎月の家計を見直すための記録ノート。

* 固定費
- 家賃と保険料は口座振替にして、払い忘れをなくした。
- サブスクリプションを見直し、使っていないものを二つ解約した。

* 変動費
- 食費は週ごとに予算を決めてから、月の変動が小さくなった。
- 外食が多い月は他の項目を削るようにしている。

* うまくいっていること
- レシートを写真に撮ってその場で記録すると、記入漏れがほとんどなくなる。
- 月末にこのノートを見返す時間を十五分だけ確保するようにしている。

* 課題
- 交際費は月によってばらつきが大きく、平均で予算を組むのが難しい。
- 貯金額の目標を具体的な数字にしていなかったので、来月から設定する。

* 来月の目標
- [ ] 貯金額の目標を具体的な数字で決める。
- [ ] サブスクリプションの棚卸しを半年ごとの習慣にする。
BODY

write_note "20250902T140000--bicycle-maintenance-notes__cycling.org" \
  "20250902T140000" "Bicycle Maintenance Notes" "cycling" <<'BODY'
* Why this note exists
This note is a checklist for the maintenance I keep forgetting between
one seasonal tune-up and the next.

* Drivetrain
- Clean and re-lube the chain every few hundred kilometers, more often
  in wet weather.
- Replace the chain before it stretches enough to wear out the
  cassette; a cheap chain checker tool pays for itself quickly.

* Brakes
- Check pad thickness monthly; a worn pad grinds the rim and turns a
  cheap fix into an expensive one.
- Bleed hydraulic brakes annually even if they still feel fine, since
  the fluid absorbs moisture slowly over time.

* Tires
- Check pressure before every long ride, not just when a tire looks
  soft; a slow leak is easy to miss by eye.
- Rotate tires front to back periodically since the front wears
  differently than the rear.

* Pre-ride checklist
- [ ] Quick brake and shifter check before rolling out the door.
- [ ] Carry a spare tube even on short rides.
BODY

write_note "20250925T091500--onsen-ryoko-noto__travel_japanese.org" \
  "20250925T091500" "温泉旅行ノート" "travel:japanese" <<'BODY'
* このノートについて
紅葉シーズンに合わせた温泉旅行の計画ノート。

* 宿探し
- 日本語のレビューサイトをいくつか検索して、部屋数が少ない宿を優先的に
  候補に入れた。
- 貸切風呂があるかどうかを検索条件に加えたら、候補がかなり絞られた。

* 行程
- 一日目は移動だけにして、到着後はゆっくり温泉に入る予定。
- 二日目は近くの紅葉スポットを歩いて回る。

* 持ち物
- 湯冷めしないように羽織るものを一枚多めに持っていく。
- 宿の浴衣だけでは肌寒い時期なので、薄手のカーディガンも入れる。

* 気になっていること
- 紅葉のピークと宿の空室状況が合うかどうか、もう少し検索して確認したい。
- 日本語が通じる宿かどうかは今回はあまり気にしなくてよさそう。

* 次にやること
- [ ] 候補の宿を三つまで絞って予約する。
- [ ] 行程表をこのノートに書き足す。
BODY

write_note "20251110T163000--static-site-generator-notes__webdev.org" \
  "20251110T163000" "Static Site Generator Notes" "webdev" <<'BODY'
* Why this note exists
This note is a checklist for standing up a static site without a
database or server process to maintain.

* Build pipeline
- Markdown source files compile to plain HTML at build time, so nothing
  runs at request time beyond a file server.
- Images get resized at build time too; shipping full-resolution photos
  to every visitor was the single biggest page-weight mistake.

* Hosting
- A content delivery network in front of the static files handles
  traffic spikes without any capacity planning on my part.
- Cache headers matter more for a static site than almost any other
  performance tweak.

* Content workflow
- Draft posts live in a separate folder excluded from the build until
  ready, instead of a boolean flag in the front matter that is easy to
  forget.
- A short pre-publish checklist catches broken links before a reader
  does.

* Follow-up
- [ ] Add a redirect map for the handful of old URLs still getting
  traffic.
- [ ] Automate the image resize step instead of doing it by hand.
BODY

write_note "20251215T093000--emacs-swiper-isearch-notes__emacs.org" \
  "20251215T093000" "Emacs Swiper And Isearch Notes" "emacs" <<'BODY'
* Why this note exists
This note collects the isearch and swiper habits that make searching my
own writing fast enough that I reach for it constantly.

* Isearch habits
- =C-s= then a partial word beats scrolling every time; commit to the
  incremental search instead of eyeballing the buffer.
- =M-%= for query-replace after an isearch keeps the same search term
  without retyping it.
- Repeating =C-s= cycles forward through every match in the buffer.

* Swiper habits
- Swiper shows every matching line at once, which beats isearch when the
  target line is not obvious from the first few characters.
- Narrowing the swiper candidate list with a second word after a space
  finds the right line even in a long buffer.

* Combining with neft
- Swiper searches the current buffer; neft searches the whole note tree.
  Reaching for the right tool depends on whether I already know which
  file the answer lives in.
- A quick neft search narrows to the right file, then swiper finds the
  exact line inside it.

* Follow-up
- [ ] Bind a key that jumps straight from a neft result into swiper on
  that buffer.
- [ ] Write down the handful of swiper keybindings that never stuck.
BODY

# --- demo/notes/projects/ additions, batch 2 (7 files: 5 English + 2 Japanese) ---

write_note "projects/20250301T101500--project-nimbus-api-design-notes__project.org" \
  "20250301T101500" "Project Nimbus API Design Notes" "project" <<'BODY'
* Scope
Design notes for the public API surface Project Nimbus exposes to
partner teams during the beta.

* Principles
- Every endpoint returns a stable envelope shape even when the payload
  changes between versions.
- Pagination uses an opaque cursor, never a raw offset, so the
  underlying storage can change without breaking clients.
- Errors carry a machine-readable code alongside the human-readable
  message; partner teams asked for this after the first integration
  attempt.

* Versioning
- A version segment in the URL path rather than a header, since partner
  teams found headers easy to forget when writing quick test scripts.
- Old versions stay live for two full quarters after a new version
  ships, announced well ahead of the deprecation date.

* Open questions
- Should webhooks retry with backoff on the partner's behalf, or is that
  the partner's responsibility to implement?
- How much of the internal data model should the API expose directly
  versus project into a simplified partner-facing shape?

* Next step
- [ ] Circulate a draft OpenAPI spec to the beta partner teams for
  comment.
- [ ] Decide the webhook retry policy before the next design review.
BODY

write_note "projects/20250615T143000--project-nimbus-beta-retrospective-notes__project.org" \
  "20250615T143000" "Project Nimbus Beta Retrospective Notes" "project" <<'BODY'
* Format
A standard start-stop-continue retrospective covering the first month
of the limited beta.

* Start
- Start writing a short weekly digest for partner teams instead of
  expecting them to read every status update as it lands.
- Start tracking time-to-first-response on partner support requests.

* Stop
- Stop shipping schema changes without a heads-up message to partner
  teams the day before.
- Stop letting the parking lot from standup carry over silently into the
  next week without a decision.

* Continue
- Continue the Friday status note; partner teams specifically called it
  out as useful during their own check-in.
- Continue pairing a new engineer with someone who was on the project
  from the kickoff.

* Themes
Most friction this month traced back to partner teams not knowing a
change was coming, not to the change itself being wrong.

* Action items
- [ ] Stand up a changelog partner teams can check without waiting for a
  status note.
- [ ] Revisit the schema-change notice process before the next beta
  cohort joins.
BODY

write_note "projects/20250808T091500--project-nimbus-incident-postmortem-notes__project.org" \
  "20250808T091500" "Project Nimbus Incident Postmortem Notes" "project" <<'BODY'
* Summary
A notification delivery delay affected one partner team for roughly
forty minutes during a routine deploy.

* Timeline
- Deploy started, one worker pool failed to pick up the new
  configuration and kept retrying against a stale endpoint.
- Alerting fired on a queue depth threshold twelve minutes in.
- Rollback restored normal delivery within another eight minutes once
  the on-call engineer confirmed which pool was affected.

* Root cause
The deploy script rolled worker pools in sequence but did not verify
each pool picked up the new config before moving to the next, so a
config mismatch went unnoticed until the queue backed up.

* Contributing factors
- The queue depth alert threshold was tuned for steady-state traffic,
  not the temporary spike a deploy causes, so it fired later than
  ideal.
- No single engineer owned the deploy script end to end, so nobody had
  full context when the timeline needed reconstructing.

* Follow-up
- [ ] Add a post-deploy health check per worker pool before the deploy
  script proceeds to the next one.
- [ ] Retune the queue depth alert to account for deploy-time spikes.
- [ ] Assign an owner for the deploy script.
BODY

write_note "projects/20251020T134500--project-nimbus-search-ranking-notes__project.org" \
  "20251020T134500" "Project Nimbus Search Ranking Notes" "project" <<'BODY'
* Problem
This note documents current thinking on how Nimbus ranks search results
across tenants with very different data shapes.

* Signals in play
- Recency weighted against relevance, tuned separately per tenant since
  a support tenant and a catalog tenant want very different balances.
- A small boost for documents a user has previously opened, decayed over
  a few weeks so old habits do not dominate forever.
- Exact phrase matches outrank scattered term matches even when the
  scattered match has a higher raw term frequency.

* Tuning process
- Every ranking change ships behind a flag and gets compared against the
  previous ranking on a held-out set of real partner queries before it
  goes wide.
- A tenant can opt into an early ranking change, which has caught two
  regressions before they reached everyone else.

* Open questions
- Should ranking weights be tenant-configurable, or does that just push
  the tuning problem onto partner teams who are not equipped to solve
  it?
- How much of the ranking logic is safe to explain to partner teams
  asking why a particular result ranked where it did?

* Next step
- [ ] Run the held-out comparison for the exact-phrase boost change.
- [ ] Write a short explainer partner teams can read instead of asking
  support every time.
BODY

write_note "projects/20260210T101500--project-nimbus-onboarding-doc-review-notes__project.org" \
  "20260210T101500" "Project Nimbus Onboarding Doc Review Notes" "project" <<'BODY'
* Purpose
Review pass on the partner onboarding doc before it goes out to the
next beta cohort.

* What worked in the last cohort
- The quickstart section got partner teams to a working integration
  same-day, which was the whole point of rewriting it last quarter.
- Copy-pasteable example requests cut down on setup questions almost
  entirely.

* What needs fixing
- The authentication section still references the old token format;
  nobody caught it because the writer tested against a personal token
  from before the migration.
- Rate limit numbers are out of date after last month's capacity
  increase.

* Structural feedback
- Move the webhook setup section earlier; most partner teams asked
  about it in the first onboarding call regardless of doc order.
- Trim the architecture overview; partner teams skip straight past it to
  the quickstart every time.

* Action items
- [ ] Fix the authentication section before the next cohort's kickoff
  call.
- [ ] Update the rate limit numbers.
- [ ] Move the webhook section up in the doc structure.
BODY

write_note "projects/20250520T160000--nimbus-furikaeri-noto__project_japanese.org" \
  "20250520T160000" "ニンバス振り返りノート" "project:japanese" <<'BODY'
* 概要
Project Nimbus のベータ期間第一ヶ月の振り返りノート。

* うまくいったこと
- 週次の状況共有ノートを続けたことで、ベータ参加チームからの問い合わせが
  減った。
- 開発チーム内でのペア作業が新メンバーの立ち上がりを早めた。

* うまくいかなかったこと
- スキーマ変更を事前連絡なしに行ってしまい、ベータ参加チームを混乱させた
  ことがあった。
- 議事録のフォーマットが定まっておらず、後から読み返しにくい回があった。

* 話し合った改善策
- スキーマ変更は必ず前日までに通知することをチームのルールにする。
- 議事録のテンプレートを開発チームで統一する。

* 宿題
- [ ] 通知ルールをドキュメント化して開発チーム全体に共有する。
- [ ] 議事録テンプレートを次回の会議までに用意する。
BODY

write_note "projects/20251112T093000--nimbus-sekkei-memo__project_japanese.org" \
  "20251112T093000" "ニンバス設計メモ" "project:japanese" <<'BODY'
* 概要
Project Nimbus の検索まわりの設計を開発チームで見直したときのメモ。

* 検討した内容
- テナントごとにデータの形が大きく異なるため、検索のランキングをどこまで
  共通化できるか開発チームで議論した。
- 検索結果の並び順を変更する際は、必ず既存データで比較してから開発を
  進める方針にした。

* 決まったこと
- ランキングの変更は一部のテナントだけに先行して適用し、問題がないか
  確認してから全体に広げる。
- 検索のチューニングに関する判断基準を開発ノートとして残しておく。

* 残っている課題
- テナントごとにランキングを調整できるようにすべきかどうか、開発チーム内
  でもまだ意見が割れている。
- パートナーチームにどこまで検索の仕組みを説明するかも未定。

* 次回までに
- [ ] ランキング比較の結果を開発チームでレビューする。
- [ ] 検索まわりの判断基準を文書にまとめる。
BODY

# --- demo/notes/journal/ additions, batch 2 (7 files: 6 English + 1 Japanese) ---

write_note "journal/20240620T063000--weekend-hiking-notes__hiking.org" \
  "20240620T063000" "Weekend Hiking Notes" "hiking" <<'BODY'
* This weekend's route
A ridge trail chosen mostly for the elevation profile looking gentler on
the map than it turned out to be in person.

* Trail notes
- The first hour climbs steadily through forest with almost no view,
  which makes the ridge opening up feel earned.
- A water crossing near the halfway point needs care after rain; it was
  ankle-deep and fast this time.
- The final descent is steeper than the ascent, which caught a few
  hikers on the trail off guard on the way down.

* Gear that earned its weight
- Trekking poles on the descent saved the knees more than expected.
- A light rain shell, worn briefly during a passing shower, then packed
  away for the rest of the hike.

* Gear that did not
- An extra water bottle that never got touched; the two-liter reservoir
  was plenty for the distance.

* Next hike
- [ ] Check the water crossing report before committing to this route
  again after heavy rain.
- [ ] Try the loop variant instead of the out-and-back.
BODY

write_note "journal/20240815T193000--home-coffee-roasting-notes__coffee.org" \
  "20240815T193000" "Home Coffee Roasting Notes" "coffee" <<'BODY'
* First attempts
Roasting green beans at home in a stovetop popcorn popper, mostly out of
curiosity about how much control it would actually give.

* What happened
- First crack came earlier than expected, around six minutes in rather
  than the eight the guide suggested.
- Stopping right after first crack gave a light roast that tasted sour;
  letting it run another ninety seconds fixed most of that.
- Uneven stirring left a few beans noticeably darker than the rest of
  the batch.

* Adjustments
- Slower, more consistent stirring evened out the roast considerably on
  the second attempt.
- Cooling the beans quickly with a fan stopped the roast from carrying
  past the point I wanted.

* Verdict
Home roasting is louder, smokier, and messier than expected, but the
freshness difference compared to store-bought beans is real enough to
keep doing it.

* Next batch
- [ ] Try a different origin bean now that the timing is more
  predictable.
- [ ] Move the roasting setup outside; the smoke alarm disagreed with
  the indoor attempt.
BODY

write_note "journal/20241010T201500--chess-openings-study-notes__chess.org" \
  "20241010T201500" "Chess Openings Study Notes" "chess" <<'BODY'
* Why this note exists
A log of openings studied this month, mostly to stop losing the same way
in the first ten moves.

* Openings studied
- A solid response to the queen's pawn opening that avoids early
  complications while a repertoire is still thin.
- A sharp gambit line as white, which wins fast against unprepared
  opponents and loses fast against prepared ones.

* Games reviewed
- Lost a game by walking into a well-known trap on move seven; the
  engine flagged the exact moment the position turned losing.
- Won a game on time pressure alone; the position was roughly equal when
  the clock ran out for the opponent.

* Patterns worth remembering
- A pinned knight defending a key square is often worth attacking twice
  before defending anywhere else.
- Trading into an endgame a pawn down is rarely correct just because the
  position looks simpler.

* Next focus
- [ ] Study the losing trap line until it stops being a surprise.
- [ ] Play more slow games instead of only blitz; the blitz habit is
  hurting decision quality in longer games.
BODY

write_note "journal/20241130T071500--journaling-habit-notes__journaling.org" \
  "20241130T071500" "Journaling Habit Notes" "journaling" <<'BODY'
* Why keep a note about journaling
A note about the habit of keeping notes, which feels a little circular
but has been worth doing anyway.

* What keeps the habit alive
- Writing three sentences counts as a full entry on a busy day; the
  all-or-nothing version of this habit died within a month, twice.
- Journaling first thing, before checking a phone, keeps the entry
  honest instead of reactive to whatever showed up overnight.

* What breaks the habit
- Travel breaks the routine almost every time; the fix that finally
  worked was lowering the bar to one sentence while away instead of
  skipping entirely.
- A blank page with no prompt some mornings leads to nothing written at
  all.

* Format that works
A single running file per year, dated headings, no separate app to
open. Friction is the main obstacle for a nightly habit, so it should be
one keystroke away.

* Adjustment for next month
- [ ] Keep a short list of backup prompts for blank-page mornings.
- [ ] Review the whole year's entries once, at the end of December.
BODY

write_note "journal/20250203T200000--woodworking-project-notes__woodworking.org" \
  "20250203T200000" "Woodworking Project Notes" "woodworking" <<'BODY'
* This project
A small shelf, chosen as a first project specifically because the joints
would be forgiving of beginner mistakes.

* Wood choice
- Pine for the first attempt; cheap enough that a ruined board is a
  minor cost rather than a real setback.
- Grain direction mattered more than expected when planing by hand; going
  against the grain tore the surface every time.

* Joinery
- Simple butt joints reinforced with dowels rather than anything more
  ambitious; a first project is not the place to learn a difficult joint
  under time pressure.
- Clamping pressure needs to be even on both sides or the joint dries
  slightly twisted.

* Finish
- Two coats of oil finish, sanded lightly between coats, brought out the
  grain more than expected for such a plain wood.

* Lessons for next time
- [ ] Buy one extra board; a cutting mistake on the last piece meant a
  rushed trip back to the shop.
- [ ] Try a slightly harder wood once the basic joints feel comfortable.
BODY

write_note "journal/20250718T083000--podcast-listening-notes__podcasts.org" \
  "20250718T083000" "Podcast Listening Notes" "podcasts" <<'BODY'
* Current rotation
A short list of shows currently in the rotation, replacing a much longer
list that had quietly turned into background noise.

* Keepers
- A long-form interview show where the host actually lets guests finish
  a thought instead of rushing to the next question.
- A history show doing a single long series this year instead of
  scattered one-off episodes; the depth is worth the commitment.

* Dropped this year
- A news roundup show that started repeating the same takes episode
  after episode once the novelty wore off.
- A comedy show that worked great for commuting but never justified a
  dedicated listening session at home.

* Listening habits
- Commute listening only, no headphones at a desk; podcasts compete
  badly with anything that needs real focus.
- 1.25x speed on interview shows, normal speed on anything with music or
  sound design worth hearing properly.

* Next to try
- [ ] A recommendation from a friend about a science show, still sitting
  unplayed in the queue.
BODY

write_note "journal/20260415T190000--ryori-nikki-aki__cooking_japanese.org" \
  "20260415T190000" "料理日記:秋" "cooking:japanese" <<'BODY'
* このノートについて
秋に作った料理を振り返るための日記ノート。

* 作ったもの
- きのこをたっぷり使った炊き込みご飯を三回作り、水加減をようやく安定
  させられた。
- 根菜の煮物は毎回少しずつ味付けを変えて、自分好みの甘辛さを少しずつ
  探っている。

* 気づいたこと
- 秋は食材そのものの味が濃いので、調味料を控えめにするほうがおいしく
  仕上がると分かった。
- 読書をしながら煮込み料理を作ると、つい火を止め忘れることがあるので
  注意が必要。

* 次に作りたいもの
- 栗ご飯をまだ作っていないので、来週こそ挑戦したい。
- 秋野菜のグラタンも気になっているので、良さそうなレシピを試してみたい。

* メモ
- [ ] 炊き込みご飯の黄金比をこのノートに書き残しておく。
- [ ] 来月分の料理日記ノートを新しく作る。
BODY


count=$(find "$NOTES_DIR" -name '*.org' | wc -l)
echo "Generated $count demo notes under $NOTES_DIR"
