# ShotTray

撮ったスクリーンショットを、画面の隅のトレイに残す macOS のメニューバーアプリ。クリックでコピー、ドラッグで添付できます。
Mac App Store で配る予定です（まだ公開していません）。

- 撮るたびに、右下（か左下）のトレイに積みます。✕ か「すべて消す」で外すまで残ります。外してもファイルは消しません
- ポインタを乗せると広がります。右クリックで Finder で表示・ゴミ箱に入れる
- メニューバーから、最近の6枚を見て、コピーしたりトレイに出したりできます
- 画面の収録も残せます。日本語と英語。macOS 14 以降

[Nonet](https://github.com/iam74k4/Apple-Nonet) の開発中の版にあった「撮ったスクショを右下に残す」「最近のスクショ」を、独立したアプリに切り出したものです。

## 動かす

```bash
make run     # ビルドして起動（いつもサンドボックスの中で動く）
make test    # 自動テスト
```

`make run` は `Apple Development` の証明書があればそれで署名します。無ければ ad-hoc 署名になり、ビルドのたびに保存先のフォルダを選び直すことがあります。

確かめるときに使えるもの（デバッグ版だけ）:

| すること | コマンド |
|---|---|
| 初回の設定から試し直す | `open dist/ShotTray.app --args --reset` |
| 選ぶ画面を通さずにフォルダを渡す | `open -a $PWD/dist/ShotTray.app <フォルダ>` |
| 画面を PNG に書き出す | `SHOTTRAY_PREVIEWS=<フォルダ> swift test --filter PreviewTests` |
| 動きの記録を見る | `/usr/bin/log stream --level debug --predicate 'subsystem == "com.iam74k4.ShotTray"'` |

## 中身

| ファイル（`Sources/ShotTray/`） | 役目 |
|---|---|
| `AppDelegate` | 部品をつなぐ。メニューバーとウインドウ |
| `FolderAccess` | 選んだフォルダの許可を覚えて、次の起動でも開く |
| `Screenshots` | フォルダからスクリーンショットを見分ける。新しく撮ったものを見つける |
| `FolderWatcher` | フォルダの変化を見張る |
| `ShelfController`・`ShelfLayout`・`ShelfPanel`・`ShelfView` | トレイ（動き・寸法・窓・見た目） |
| `RecentMenu`・`WelcomeView`・`SettingsView`・`Toast` | ほかの画面 |
| `ShotFiles` | サムネイル、クリップボード |

文言は `tr("日本語の原文")` と書き、英語を `bundle/en.lproj/Localizable.strings` に足します。抜けはテストで落ちます。

- App Store に出す手順と、サンドボックスで確かめたこと: [docs/app-store.md](docs/app-store.md)
- プライバシーポリシー: [PRIVACY.md](PRIVACY.md)
