# App Store に載せる文と画像

App Store Connect の欄に、そのまま貼る文案です。動きが変わったら、ここも直します。

- 文案は、v1.0 の動きに合わせてある。[release-check.md](release-check.md) で確かめ終わるまでは下書き
- 価格・ほかの会社の製品の名前・「トレイはスクショに写らない」は書かない
- 長さは、下の表の数を超えない（2026-12-26 に Apple の説明で確かめた）

| 欄 | 上限 | 日本語 | 英語 |
|---|---|---|---|
| 名前 | 30文字 | 8 | 8 |
| 副題 | 30文字 | 15 | 28 |
| 宣伝文 | 170文字 | 45 | 91 |
| 説明文 | 4000文字 | 541 | 1159 |
| キーワード | 100バイト（UTF-8。漢字とかなは1字3バイト） | 88 | 89 |

キーワードは、3文字以上の語を `,` だけで区切る。名前・副題・カテゴリにある語は繰り返さない（副題に「スクショ」と screenshots があるので、入れていない）。

## 日本語

### 名前

```text
SnipTuck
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
・メニューバーから、最近の6枚をコピー・添付
・option と command を押したままなぞると、その範囲を撮影（設定でオンにします。macOS の画面収録の許可が必要です）
・使わないときは小さく
・画面収録にも対応
・開く、Finderに表示、ゴミ箱に入れる
・トレイから外しても、ファイルは残ります
・アプリや Mac を再起動しても、トレイの中身は残ります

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
SnipTuck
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
- Copy or attach your 6 most recent screenshots from the menu bar
- Hold option and command and move the pointer to capture an area (turn this on in Settings; needs the macOS Screen Recording permission)
- Shrinks when you're not using it
- Works with screen recordings, too
- Open, Show in Finder, Move to Trash
- Removing a screenshot from the tray doesn't delete the file
- The tray keeps its contents after you restart the app or your Mac

WORKS WITH
- Files saved by macOS screenshots (Shift-Command-3, 4, or 5)
- Screenshots copied only to the clipboard don't appear. Files from other screenshot apps may not appear

BEFORE YOU START
1. Choose where your screenshots are saved (usually the Desktop)
2. Press Shift-Command-5, open Options, and turn off Show Floating Thumbnail. With it on, screenshots reach the tray a few seconds late

SnipTuck makes no network connections.
```

### キーワード

```text
screen capture,screen recording,clipboard,copy,paste,drag,attach,menu bar,shelf,thumbnail
```

### 新機能

```text
This is the first version.
```

## 画像（6枚）

- 2880×1800 の png か jpg。透明は使えない。1枚以上、10枚まで。日本語と英語で1組ずつ
- 背景・配置・字の大きさは skill `app-promo-media` に合わせる。1枚に1つのことだけを見せる
- 画面が決まってから作る。先に作ると撮り直しになる
- トレイは撮影から外してあるので、そのままでは写らない。デバッグ版を `--capturable` で開くか、`PreviewTests` が書き出す PNG を使う
- トレイの中のスクショと、3枚目のメールの画面は、作った見本にする。実在の人・会社・ほかのアプリの画面は入れない
- 検索の結果には、初めの1〜3枚が出る。4枚目か5枚目は、ダークモードの画面にする

| | 見せるもの | 見出し（日本語） | 見出し（英語） |
|---|---|---|---|
| 1 | 作業中の画面の右下に、3枚の束 | 撮ったスクショを画面の隅に残す | New screenshots stay in the corner |
| 2 | 広げたトレイ。ポインタの下の1枚に「クリックでコピー」 | 乗せると並ぶ。クリックでコピー | Point to spread them out. Click to copy |
| 3 | 1枚を、書きかけのメールへドラッグしているところ | ドラッグで添付 | Drag one out to attach it |
| 4 | メニューバーから開いた、最近の6枚 | 最近の6枚をメニューバーから | Your last 6, from the menu bar |
| 5 | 作業中の画面で、範囲をなぞっているところ（幕と枠、押している2つのキーの図） | 押したままなぞって撮る | Hold two keys, move, let go |
| 6 | 設定の画面（保存先のフォルダと、残す枚数） | 置き場所も枚数も選べる | Choose where and how many |

## もとにした Apple の説明

- 欄と長さ: [App information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/)、[Platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/)
- 画像の寸法: [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
- キーワードと画像の選び方: [App Store search](https://developer.apple.com/app-store/search/)、[Product page](https://developer.apple.com/app-store/product-page/)
- 書いてはいけないこと: [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) の 2.3
