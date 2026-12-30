# Keifu QuickLook

<p align="center"><img src="docs/images/app-icon.png" alt="Keifu QuickLook app icon" width="128"></p>

<p align="center">
  <b>English</b> · <a href="README.ja.md">日本語</a>
</p>


- Quick Look preview for [keifu](https://github.com/taisukey/keifu) lineage files on macOS
- Select a `.keifu.json` file in Finder, press Space, and see the lineage — no app to open
- Three faces, switched in the panel: **Chart** (lineage graph) · **Table** (nodes and edges) · **Cards** (one card per node)
- Plain `.json` files keep a plain text preview, as before
- Everything is drawn natively in the extension process (AppKit only, no WebKit, no network, no tracking)
- The family shelf: [taisukey.github.io](https://taisukey.github.io/)

<p align="center">
<img src="docs/images/quicklook-chart.png" alt="Chart face — the lineage graph in the Quick Look panel" width="32%">
<img src="docs/images/quicklook-table.png" alt="Table face — nodes and edges listed in the Quick Look panel" width="32%">
<img src="docs/images/quicklook-cards.png" alt="Cards face — one card per node in the Quick Look panel" width="32%">
</p>

## Requirements

- macOS 14 or later
- To build: Xcode with a Swift toolchain

## Install

- With Homebrew: `brew install --cask taisukey/tap/keifu-quicklook`
- Or download a release build, or build it yourself (below)
- Move `KeifuQuickLook.app` to `~/Applications` and launch it once
- If the preview does not appear: System Settings → General → Login Items & Extensions → Quick Look → enable **Keifu QuickLook**

## Try it

- Build and install (below), then press Space on `examples/sample.keifu.json` in Finder

## Build

```sh
./scripts/build-install.sh
```

- Builds the app and its Quick Look extension with `xcodebuild` (ad-hoc signing), installs to `~/Applications`, and registers the extension
- For a signed build, set your own development team in Xcode and build the `KeifuQuickLook` scheme in Release

## How it works

- A `*.keifu.json` file keeps the `public.json` type, so the extension offers `public.json` and routes by file name: names ending in `.keifu.json` get the keifu faces, everything else gets its own text
- Returning an error does not hand the file back to the system preview (measured), so non-keifu files are shown as text by the extension itself
- Quantities follow the keifu grammar: no badge for a stated qty of 0 or 1 or an unstated qty, `xN` for qty > 1, `x?` for the missing-qty marker, and the edge label when one is set

## Limits

- At most 600 nodes and 3,000 edges are drawn; a note under the title states the full counts when anything was left out
- Very deep graphs are laid out to a clamped depth; cyclic data cannot hang the preview, though back edges in a cycle may cross the chart
- Node fields beyond `id` / `label` / `kind` (such as `group`, `day`, `meta`) are accepted but not rendered
- Preview only — no Finder thumbnail is provided

## Where it comes from

- Began as the viewer underneath [chatmap](https://github.com/taisukey/chatmap), a Muse skill that maps chat threads
- Extracted as a standalone component on 2026-11-26, and later moved into a repository of its own: [keifu](https://github.com/taisukey/keifu)
- Draws anything with nodes and edges — a bill of materials, a site tree, a family tree — and chatmap keeps using it from here

## The family

- One grammar, a renderer for each role:
- [keifu](https://github.com/taisukey/keifu) — 2D in the browser, to read
- [keifu-3d](https://github.com/taisukey/keifu-3d) — 3D, to look at
- [keifu-tui](https://github.com/taisukey/keifu-tui) — the terminal, to check from a shell
- [keifu-mcp](https://github.com/taisukey/keifu-mcp) — MCP, for agents to ask the lineage
- [keifu-balloon](https://github.com/taisukey/keifu-balloon) — the expression layer, to play back
- [ohgi](https://github.com/taisukey/ohgi) — sunburst / icicle views of the same trees
- [holon](https://github.com/taisukey/holon) — tree exploration where every part can become the whole
- [chatmap](https://github.com/taisukey/chatmap) — a skill that maps chat threads
- keifu-quicklook — Quick Look in Finder, to glance (this repository)
- The grammar itself: [keifu grammar 1](https://taisukey.github.io/keifu/grammar.md) — the spec in words, with the JSON Schema and the conformance guide.

## License

- MIT — see [LICENSE](LICENSE)
- Maintained by [Studio Tico](https://studiotico.com/)
