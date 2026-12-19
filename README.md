# Keifu QuickLook

- Quick Look preview for [keifu](https://github.com/taisukey/keifu) lineage files on macOS
- Select a `.keifu.json` file in Finder, press Space, and see the lineage — no app to open
- Three faces, switched in the panel: **Chart** (lineage graph) · **Table** (nodes and edges) · **Cards** (one card per node)
- Plain `.json` files keep a plain text preview, as before
- Everything is drawn natively in the extension process (AppKit only, no WebKit, no network, no tracking)

<p align="center">
<img src="docs/images/quicklook-chart.png" alt="Chart face — the lineage graph in the Quick Look panel" width="32%">
<img src="docs/images/quicklook-table.png" alt="Table face — nodes and edges listed in the Quick Look panel" width="32%">
<img src="docs/images/quicklook-cards.png" alt="Cards face — one card per node in the Quick Look panel" width="32%">
</p>

## Requirements

- macOS 14 or later
- To build: Xcode with a Swift toolchain

## Install

- Download a release build (when available), or build it yourself (below)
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

## License

- MIT — see [LICENSE](LICENSE)
