# SnipTuck

撮ったスクリーンショットを、画面の隅のトレイに残す macOS のメニューバーアプリ。クリックでコピー、ドラッグで添付できます。
Mac App Store で配る予定です（まだ公開していません）。

- macOS の撮影（⇧⌘3・⇧⌘4・⇧⌘5）で保存したスクリーンショットと画面収録を、左下か右下のトレイに積みます
- ポインタを乗せると、1枚ずつ並びます。1枚に乗せると、横に大きく見せます。右クリックで、開く・Finderに表示・トレイから外す・ゴミ箱に入れる
- 束を引っ張るか、広げたときの「5枚まとめて」を引っ張ると、全部をまとめて渡せます（「5枚まとめて」は、押すと全部をコピー）
- 10秒ほど触らないと、隅で小さくなります。設定で、出したままにもできます
- 外すか、残す枚数（3か5）を超えるか、ファイルが無くなるまで残ります。再起動しても戻ります。外しても、ファイルは消えません
- 左上の ✕ は、初めは外すだけです。設定で、ファイルもゴミ箱に入れるように変えられます（✕ が、赤いゴミ箱の印に変わります）
- 邪魔なときは「トレイをしまう」。次に撮ったときか、メニューの「しまったトレイを戻す」で戻ります
- メニューバーから、最近の6枚をコピー・添付できます。トレイが空なら、「新しい5枚をトレイに並べる」で、残す枚数まで並びます
- option + command を押したままポインタを動かし、離すと、その範囲を撮れます（クリックはしない）。設定でオンにしたときだけ動き、画面収録の許可が要ります。撮ったものは、選んだフォルダに保存します
- 通信はしません。読むのは、選んだフォルダだけです。日本語と英語。macOS 14 以降

クリップボードだけに撮ったもの（⌃ を足した撮影）は出ません。ほかの撮影アプリのものは、出ないことがあります。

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
