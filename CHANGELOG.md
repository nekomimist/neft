# Changelog

## Unreleased

## 0.2.0 - 2026-09-02

- Fix input methods in the query row: a re-render no longer rebuilds line 1,
  so SKK, mozc, and Quail-based input methods keep their un-committed text,
  overlays, and markers while results refresh.
- Postpone the debounced search while an input method is composing, via the
  new `neft-input-method-composition-variables` and
  `neft-input-method-composing-functions` options.
- Leave `g` and `q` unbound in the query row so they self-insert through the
  active input method; they still refresh and quit from the results area.
  **Breaking:** the `neft-refresh-or-insert` and `neft-quit-or-insert`
  commands are gone; remove any personal binding to them.
- Hand `RET` to the input method while it is composing, so confirm keys
  implemented as advice on `newline` — such as ddskk's `skk-egg-like-newline`
  — work in the query row.  `RET` still reruns the search otherwise.
- Fix automatic binary installation when `neft-binary-directory` uses `~`,
  and prefer the downloaded compatible executable over older copies on `PATH`.

## 0.1.0 - 2026-08-01

- Initial release.
