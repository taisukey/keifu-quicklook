# Keifu QuickLook

<p align="center"><img src="docs/images/app-icon.png" alt="Keifu QuickLook app icon" width="128"></p>

<p align="center">
  <a href="README.md">English</a> · <b>日本語</b>
</p>


- macOS の Quick Look で [keifu](https://github.com/taisukey/keifu) の系譜ファイルを見るための拡張
- Finder で `.keifu.json` を選んでスペースキーを押すだけで、アプリを開かずに系譜が見える
- 顔は3つ、パネルの中で切り替える： **Chart**（系譜図）・**Table**（ノードと辺の一覧）・**Cards**（ノードごとのカード）
- 通常の `.json` は従来どおりテキストのプレビュー
- 描画は拡張プロセス内のネイティブ描画のみ（AppKit のみ、WebKit なし、通信なし、追跡なし）
- 一家の棚： [taisukey.github.io](https://taisukey.github.io/)

<p align="center">
<img src="docs/images/quicklook-chart.png" alt="Chart の顔 — Quick Look パネルに系譜図" width="32%">
<img src="docs/images/quicklook-table.png" alt="Table の顔 — Quick Look パネルにノードと辺の一覧" width="32%">
<img src="docs/images/quicklook-cards.png" alt="Cards の顔 — Quick Look パネルにノードごとのカード" width="32%">
</p>

## 動作環境

- macOS 14 以降
- ビルドする場合： Xcode（Swift ツールチェイン）

## 導入

- Homebrew で： `brew install --cask taisukey/tap/keifu-quicklook`
- またはリリース版を取得する、または自分でビルドする（下記）
- `KeifuQuickLook.app` を `~/Applications` へ置き、1回起動する
- プレビューが出ない場合： システム設定 → 一般 → ログイン項目と拡張機能 → Quick Look で **Keifu QuickLook** を有効にする

## 試す

- ビルドして導入し（下記）、Finder で `examples/sample.keifu.json` にスペースキーを押す

## ビルド

```sh
./scripts/build-install.sh
```

- `xcodebuild` でアプリと Quick Look 拡張をビルドし（ad-hoc 署名）、`~/Applications` へ導入して拡張を登録する
- 署名付きで作る場合は、Xcode で自分の開発チームを設定し、`KeifuQuickLook` スキームを Release でビルドする

## 仕組み

- `*.keifu.json` のファイル型は `public.json` のままなので、拡張は `public.json` を掲げてファイル名で振り分ける： `.keifu.json` で終わる名前は keifu の顔、それ以外はファイル自身のテキスト
- エラーを返してもシステムのプレビューへ引き継がれない（実測）ため、対象外のファイルは拡張自身がテキストを出す
- 数量は keifu の文法どおり： qty が 0・1・無記載の辺には印を付けず、qty > 1 は `xN`、欠け（missing）の印がある辺は `x?`、辺のラベルがあればそれを出す

## 限界

- 描画は最大でノード600件・辺3,000件まで。何か落とした場合は題の下に全体の件数を注記する
- 非常に深いグラフは深さを抑えて並べる。循環するデータでもプレビューは止まらないが、循環の戻り辺は図を横切ることがある
- ノードの `id` / `label` / `kind` 以外の項目（`group`、`day`、`meta` 等）は受け入れるが描画しない
- プレビューのみで、Finder のサムネイルは提供しない

## 出自

- chatmap（チャットのスレッドを地図にする Muse スキル）の下で動くビューアとして始まりました
- 2026-11-26 に独立した部品として切り出され、後に [keifu](https://github.com/taisukey/keifu) 自身の置き場所へ移りました
- ノードとエッジで書けるものなら何でも描きます — 部品表、サイトの木、家系図 —。chatmap は今もここから使っています

## 家族

- 文法は1つ、役割ごとに描く道具が1つずつ：
- [keifu](https://github.com/taisukey/keifu) — ブラウザで 2D、読むため
- [keifu-3d](https://github.com/taisukey/keifu-3d) — 3D、眺めるため
- [keifu-tui](https://github.com/taisukey/keifu-tui) — ターミナル、シェルから確かめるため
- [keifu-mcp](https://github.com/taisukey/keifu-mcp) — MCP、エージェントが系譜へ質問するため
- [keifu-balloon](https://github.com/taisukey/keifu-balloon) — 吹き出しの表現層、流すため
- [ohgi](https://github.com/taisukey/ohgi) — 同じ木のサンバースト／アイシクル表示
- [holon](https://github.com/taisukey/holon) — どの部品も全体にして潜れるツリー探索
- [chatmap](https://github.com/taisukey/chatmap) — チャットのスレッドを地図にするスキル
- keifu-quicklook — Finder の Quick Look、ひと目で見るため（この置き場所）
- 文法そのもの：[keifu 文法 1](https://taisukey.github.io/keifu/grammar.ja.md) — 言葉での仕様。JSON Schema と適合の案内もここから辿れます。

## ライセンス

- MIT — [LICENSE](LICENSE) を参照
- 保守は [Studio Tico](https://studiotico.com/) が行っています
