# Keifu QuickLook

- macOS の Quick Look で [keifu](https://github.com/taisukey/keifu) の系譜ファイルを見るための拡張
- Finder で `.keifu.json` を選んでスペースキーを押すだけで、アプリを開かずに系譜が見える
- 顔は3つ、パネルの中で切り替える： **Chart**（系譜図）・**Table**（ノードと辺の一覧）・**Cards**（ノードごとのカード）
- 通常の `.json` は従来どおりテキストのプレビュー
- 描画は拡張プロセス内のネイティブ描画のみ（AppKit のみ、WebKit なし、通信なし、追跡なし）

<p align="center">
<img src="docs/images/quicklook-chart.png" alt="Chart の顔 — Quick Look パネルに系譜図" width="32%">
<img src="docs/images/quicklook-table.png" alt="Table の顔 — Quick Look パネルにノードと辺の一覧" width="32%">
<img src="docs/images/quicklook-cards.png" alt="Cards の顔 — Quick Look パネルにノードごとのカード" width="32%">
</p>

## 動作環境

- macOS 14 以降
- ビルドする場合： Xcode（Swift ツールチェイン）

## 導入

- リリース版（公開時）を取得する、または自分でビルドする（下記）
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

## ライセンス

- MIT — [LICENSE](LICENSE) を参照
