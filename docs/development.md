# 開発

## 動かす

```bash
make run     # ビルドして起動（いつもサンドボックスの中で動く）
make test    # 自動テスト
```

`make run` は `Apple Development` の証明書があればそれで署名します。無ければ ad-hoc 署名になり、ビルドのたびに保存先のフォルダを選び直すことがあります。
`dist/SnipShot.app` が動いていれば、終了させてから入れ替えます。ほかの場所の SnipShot は止めません。

確かめるときに使えるもの（デバッグ版だけ）:

| すること | コマンド |
|---|---|
| 初回の設定から試し直す | `open dist/SnipShot.app --args --reset` |
| 選ぶ画面を通さずにフォルダを渡す | `open -a $PWD/dist/SnipShot.app <フォルダ>` |
| トレイを撮影に写す（ふだんは写らないようにしてある） | `open dist/SnipShot.app --args --capturable` |
| 画面を PNG に書き出す | `SNIPSHOT_PREVIEWS=<フォルダ> swift test --filter PreviewTests` |
| 動きの記録を見る | `/usr/bin/log stream --level debug --predicate 'subsystem == "com.iam74k4.SnipShot"'` |

## 中身

| ファイル（`Sources/SnipShot/`） | 役目 |
|---|---|
| `AppDelegate` | 部品をつなぐ。メニューバーとウインドウ |
| `FolderAccess` | 選んだフォルダの許可を覚えて、次の起動でも開く |
| `Screenshots` | フォルダからスクリーンショットを見分ける。新しく撮ったものを見つける |
| `FolderWatcher` | フォルダの変化を見張る |
| `ShelfController`・`ShelfLayout`・`ShelfPanel`・`ShelfView` | トレイ（動き・寸法・窓・見た目） |
| `ShotPreview` | 乗せた1枚を、横に大きく見せる |
| `Trace`・`TraceShade`・`Tracer` | なぞって撮る（始める・やめる・どこを撮るかの決まり、幕と枠、許可と撮影） |
| `ShotThumbnails` | トレイとメニューで使うサムネール。ファイルが変わったら読み直す |
| `ShotFiles` | ファイルを小さく読む、クリップボードに入れる、なぞって撮ったものを保存する |
| `Masker`・`MaskEdit`・`MaskView` | マスクしてコピー（流れ、塗る所を選ぶ決まり、選ぶ画面） |
| `SecretReader`・`SecretRules`・`SecretWords` | 画像の文字を読み、隠したほうがよい所を見つける（読む、見分ける決まり、住所と名前の言葉） |
| `RecentMenu`・`WelcomeView`・`SettingsView`・`Toast` | ほかの画面 |
| `ClickOrDrag`・`FileDrag` | 押すとコピー、引っ張るとドラッグにする（押し方の見分け・ファイルの渡し方） |
| `Hosted` | メニューとウインドウを、中身の大きさに合わせて出す |
| `FocusReturn` | 画面を閉じたら、前に使っていたアプリに戻す |
| `LaunchAtLogin`・`Preferences` | ログイン時に開く、設定 |
| `AppInfo` | 版と、公開ページのリンク先 |
| `Style`・`Localization`・`Log` | 色とボタン、文言、動きの記録 |

文言は `tr("日本語の原文")` と書き、英語を `bundle/en.lproj/Localizable.strings` に足します。抜けはテストで落ちます。
