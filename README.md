# SnipTuck

撮ったスクリーンショットを画面の隅のトレイに残す、macOS のメニューバーアプリ。Mac App Store で配る予定（未公開）。

- macOS の撮影（⇧⌘3・⇧⌘4・⇧⌘5）で保存したスクリーンショットと画面収録を、左下か右下に3枚か5枚まで残す
- クリックでコピー、ドラッグで添付。右クリックで、開く・Finderに表示・トレイから外す・ゴミ箱に入れる
- ポインタを乗せると並び、1枚に乗せると大きく見える
- 束か「5枚まとめて」のドラッグで、全部を渡す
- 使わないときは小さくなる。「トレイをしまう」で隠せる
- 外してもファイルは残る（✕ でゴミ箱に入れる設定もある）。再起動しても中身は戻る
- メニューバーから、最近の6枚をコピー・添付
- option + command を押したままなぞって撮る（初めはオフ。画面収録の許可が要る）
- 通信しない。日本語と英語。macOS 14 以降

クリップボードだけに撮ったもの（⌃ を足した撮影）は出ない。ほかの撮影アプリのものは、出ないことがある。

[Nonet](https://github.com/iam74k4/Apple-Nonet) の開発中の版にあった「撮ったスクショを右下に残す」「最近のスクショ」を、独立したアプリに切り出したものです。

## 動かす

```bash
make run     # ビルドして起動（いつもサンドボックスの中で動く）
make test    # 自動テスト
```

`make run` は `Apple Development` の証明書があればそれで署名します。無ければ ad-hoc 署名になり、ビルドのたびに保存先のフォルダを選び直すことがあります。
`dist/SnipTuck.app` が動いていれば、終了させてから入れ替えます。ほかの場所の SnipTuck は止めません。

確かめるときに使えるもの（デバッグ版だけ）:

| すること | コマンド |
|---|---|
| 初回の設定から試し直す | `open dist/SnipTuck.app --args --reset` |
| 選ぶ画面を通さずにフォルダを渡す | `open -a $PWD/dist/SnipTuck.app <フォルダ>` |
| トレイを撮影に写す（ふだんは写らないようにしてある） | `open dist/SnipTuck.app --args --capturable` |
| 画面を PNG に書き出す | `SNIPTUCK_PREVIEWS=<フォルダ> swift test --filter PreviewTests` |
| App Store の画像を作る | `make store-images` |
| 動きの記録を見る | `/usr/bin/log stream --level debug --predicate 'subsystem == "com.iam74k4.SnipTuck"'` |

## 中身

| ファイル（`Sources/SnipTuck/`） | 役目 |
|---|---|
| `AppDelegate` | 部品をつなぐ。メニューバーとウインドウ |
| `FolderAccess` | 選んだフォルダの許可を覚えて、次の起動でも開く |
| `Screenshots` | フォルダからスクリーンショットを見分ける。新しく撮ったものを見つける |
| `FolderWatcher` | フォルダの変化を見張る |
| `ShelfController`・`ShelfLayout`・`ShelfPanel`・`ShelfView` | トレイ（動き・寸法・窓・見た目） |
| `ShotPreview` | 乗せた1枚を、横に大きく見せる |
| `Trace`・`TraceShade`・`Tracer` | なぞって撮る（始める・やめる・どこを撮るかの決まり、幕と枠、許可と撮影） |
| `ShotThumbnails` | トレイとメニューで使うサムネイル。ファイルが変わったら読み直す |
| `ShotFiles` | ファイルを小さく読む、クリップボードに入れる、なぞって撮ったものを保存する |
| `RecentMenu`・`WelcomeView`・`SettingsView`・`Toast` | ほかの画面 |
| `ClickOrDrag`・`DragAll` | 押すとコピー、引っ張るとドラッグにする（1枚のとき・何枚かまとめて） |
| `Hosted` | メニューとウインドウを、中身の大きさに合わせて出す |
| `FocusReturn` | 画面を閉じたら、前に使っていたアプリに戻す |
| `LaunchAtLogin`・`Preferences` | ログイン時に開く、設定 |
| `AppInfo` | 版と、公開ページのリンク先 |
| `Style`・`Localization`・`Log` | 色とボタン、文言、動きの記録 |

文言は `tr("日本語の原文")` と書き、英語を `bundle/en.lproj/Localizable.strings` に足します。抜けはテストで落ちます。

- App Store に出す手順、審査メモ、サンドボックスで確かめたこと: [docs/app-store.md](docs/app-store.md)
- App Store に載せる文と画像: [docs/store-listing.md](docs/store-listing.md)
- 出す前の確認表: [docs/release-check.md](docs/release-check.md)
- 公開ページに載せるもの: [使い方と問い合わせ](docs/support.md)、[プライバシーポリシー](PRIVACY.md)
- 変更の記録: [CHANGELOG.md](CHANGELOG.md)
