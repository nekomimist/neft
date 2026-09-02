# Changelog

## Unreleased

- Fix input methods in the query row: a re-render no longer rebuilds line 1,
  so SKK, mozc, and Quail-based input methods keep their un-committed text,
  overlays, and markers while results refresh.
- Postpone the debounced search while an input method is composing, via the
  new `neft-input-method-composition-variables` and
  `neft-input-method-composing-functions` options.
- Fix automatic binary installation when `neft-binary-directory` uses `~`,
  and prefer the downloaded compatible executable over older copies on `PATH`.

## 0.1.0 - 2026-08-01

- Initial release.
