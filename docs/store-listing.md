# App Store に載せる文と画像

App Store Connect の欄に、そのまま貼る文案です。動きが変わったら、ここも直します。

- 文案は、v1.0 の動きに合わせてある。[release-check.md](release-check.md) で確かめ終わるまでは下書き
- 価格・ほかの会社の製品の名前・「トレイはスクショに写らない」は書かない
- 長さは、下の表の数を超えない（2026-12-26 に Apple の説明で確かめた）

| 欄 | 上限 | 日本語 | 英語 |
|---|---|---|---|
| 名前 | 30文字 | 25 | 25 |
| 副題 | 30文字 | 15 | 28 |
| 宣伝文 | 170文字 | 45 | 91 |
| 説明文 | 4000文字 | 636 | 1387 |
| キーワード | 100バイト（UTF-8。漢字とかなは1字3バイト） | 88 | 89 |

キーワードは、3文字以上の語を `,` だけで区切る。名前・副題・カテゴリにある語は繰り返さない（副題に「スクショ」と screenshots があるので、入れていない）。

## 日本語

### 名前

```text
SnipShot: Screenshot Tray
```

### 副題

```text
撮ったスクショを画面の隅に残す
```

### 宣伝文

審査に出さずに、いつでも変えられる欄。

```text
撮ったスクリーンショットが、画面の隅のトレイに残ります。クリックでコピー、ドラッグで添付。
```

### 説明文

```text
撮ったスクリーンショットが、画面の隅のトレイに残ります。
クリックでコピー、ドラッグで添付できます。

■ 機能
・画面の左下か右下に、最大5枚
・ポインタを乗せると1枚ずつ並び、並んだ1枚に乗せると大きく見えます
・まとめてコピー、まとめて添付
・撮ると同時にコピー（設定でオンにします）
・名前や連絡先などを黒く塗ってコピー（塗る所は、コピーする前に確かめて直せます）
・メニューバーから、最近の6枚をコピー・添付
・option と command を押したままなぞると、その範囲を撮影（設定でオンにします。macOS の画面収録の許可が必要です）
・使わないときは小さく
・画面収録にも対応
・開く、Finderに表示、ゴミ箱に入れる
・トレイから外しても、ファイルは残ります
・アプリや Mac を再起動しても、トレイの中身は残ります
・1日たったものは、トレイから外れます（設定でオフにできます）

■ 対象
・macOS の撮影（shift + command + 3、4、5）でファイルに保存したもの
・クリップボードだけに撮ったものは出ません。ほかの撮影アプリのものは、出ないことがあります

■ 使う前に
1. スクリーンショットの保存先を選びます（通常はデスクトップ）
2. shift + command + 5 の「オプション」で「フローティングサムネールを表示」をオフにします。オンのままだと、トレイに出るのが数秒遅れます

通信は行いません。
```

### キーワード

```text
スクリーンショット,画面収録,キャプチャ,クリップボード,コピー
```

### 新機能

最初の版では、この欄は出ない（2つ目の版から必須）。次の版からは、[CHANGELOG.md](../CHANGELOG.md) のその版の節を貼る。欄が出たときは、次の1行にする。

```text
最初のバージョンです。
```

## 英語

### 名前

```text
SnipShot: Screenshot Tray
```

### 副題

```text
Keep new screenshots at hand
```

### 宣伝文

```text
New screenshots stay in a tray in the corner of your screen. Click to copy, drag to attach.
```

### 説明文

```text
Your new screenshots stay in a small tray in the corner of the screen.
Click to copy, drag to attach.

FEATURES
- Up to 5 screenshots at the bottom left or bottom right
- Point at the tray to spread them out, and at one of them to see it larger
- Copy or attach them all at once
- Copy each screenshot as soon as you take it (turn this on in Settings)
- Mask names, contact details, and more, then copy (check and change what's masked first)
- Copy or attach your 6 most recent screenshots from the menu bar
- Hold option and command and move the pointer to capture an area (turn this on in Settings; needs the macOS Screen Recording permission)
- Shrinks when you're not using it
- Works with screen recordings, too
- Open, Show in Finder, Move to Trash
- Removing a screenshot from the tray doesn't delete the file
- The tray keeps its contents after you restart the app or your Mac
- Screenshots leave the tray after a day (you can turn this off)

WORKS WITH
- Files saved by macOS screenshots (Shift-Command-3, 4, or 5)
- Screenshots copied only to the clipboard don't appear. Files from other screenshot apps may not appear

BEFORE YOU START
1. Choose where your screenshots are saved (usually the Desktop)
2. Press Shift-Command-5, open Options, and turn off Show Floating Thumbnail. With it on, screenshots reach the tray a few seconds late

SnipShot makes no network connections.
```

### キーワード

```text
screen capture,screen recording,clipboard,copy,paste,drag,attach,menu bar,shelf,thumbnail
```

### 新機能

```text
This is the first version.
```

## 動画と画像

2027-01-01 に、新しい配色の版を macOS の既定の壁紙の上で撮り直した。`4-menu` と `5-settings` には前の名前（SnipTuck）が写っているので、撮り直してから App Store Connect に入れる。撮り方の決まりは skill `app-promo-media`。

- 置き場は `marketing/app-store/ja` と `en`。動画は大きいので git に入れない
- トレイは撮影に写らない。デバッグ版を `--capturable` で開いて撮る
- Safari とテキストエディットは、必ず新しいウインドウで開く。写すのは Apple の Mac のページ（<https://www.apple.com/jp/mac/>、英語は <https://www.apple.com/mac/>）と、撮影用のメモだけ。メモの連絡先は架空のもの
- 画面の見た目や文言を変えたら撮り直す

動画は2本。1920×1080、30fps、無音の音声つき。表の順に入れる。英語版は撮っていない。

| | 長さ | 流れ |
|---|---|---|
| `preview-copy.mp4` | 19.4秒 | 範囲を撮る → トレイに届く → 広げて大きく見る → クリックでコピーしてメモに貼る → もう1枚をメモへドラッグ |
| `preview-mask.mp4` | 15.5秒 | 連絡先の入った1枚で目のボタンを押す → 名前・電話・メールが黒く塗られる → コピーして案内文に貼る |

画像は1440×900 の JPEG。文字は入れない。番号の順に入れる。

| | 見せるもの |
|---|---|
| `1-corner` | 画面の右下に残った束 |
| `2-large` | 広げたトレイと、横に大きく見せた1枚 |
| `3-drag` | 1枚を、書きかけのメモへドラッグしているところ |
| `4-menu` | メニューバーから開いた、最近の6枚 |
| `5-settings` | 設定 |

## もとにした Apple の説明

- 欄と長さ: [App information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/)、[Platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/)
- 画像の寸法: [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
- キーワードと画像の選び方: [App Store search](https://developer.apple.com/app-store/search/)、[Product page](https://developer.apple.com/app-store/product-page/)
- 書いてはいけないこと: [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) の 2.3
