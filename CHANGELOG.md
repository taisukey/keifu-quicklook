# Changelog

Notable changes to Keifu QuickLook, newest first.

## 1.0.0 — 2026-12-21

- First tagged release (the app was first published on 2026-12-19), also distributed via Homebrew — see the README.
- Quick Look preview for `.keifu.json` files in Finder: select the
  file, press Space, and see the lineage — no app to open.
- Three faces, switched in the panel: Chart (the lineage graph),
  Table (nodes and edges) and Cards (one card per node).
- Plain `.json` files keep a plain text preview, rendered by the
  extension itself — returning an error does not hand the file back
  to the system preview (measured).
- Everything is drawn natively in the extension process: AppKit
  only, no WebKit, no network, no tracking.
- Quantities follow the keifu grammar: no badge for a stated qty of
  0 or 1 or an unstated qty, `xN` for qty > 1, `x?` for the
  missing-qty marker, and the edge label when one is set.
- Limits: at most 600 nodes and 3,000 edges are drawn, with a note
  under the title when anything was left out. Very deep graphs are
  laid out to a clamped depth, and cyclic data cannot hang the
  preview, though back edges in a cycle may cross the chart.
- Node fields beyond `id` / `label` / `kind` (such as `group`,
  `day`, `meta`) are accepted but not rendered.
- Preview only — no Finder thumbnail is provided.
