# SnipShot

撮ったスクリーンショットを画面の隅のトレイに残す macOS アプリ。概要は README.md、ファイルの役目は docs/development.md、App Store とサンドボックスのことは docs/app-store.md。

## 決まり

- `main` はリリースのときだけ進める。作業は `develop` から枝を切り、`develop` へのプルリクエストで入れる
- 版は審査に出すときだけ上げる。`develop` → `main` のマージで、連番のタグ `vX.Y.Z` が1回だけ打たれる（`auto-release.yml`）。頼まれていないのに `main` へマージしない・`make tag` を打たない。ビルド番号は時刻から自動で付く
- コミットは `<type>: <要約>`（feat / fix / docs / chore / refactor / test）
- 動きを変えたらテストを足し、`make test` を通す。本物のアプリでも確かめる（サンドボックスの中だけで起きる違いがある）
- サンドボックスは外さない。エンタイトルメントを足すときは、審査で説明できる理由を docs/app-store.md に書く
- 画面の文言は必ず `tr("…")` を通し、英語も足す
