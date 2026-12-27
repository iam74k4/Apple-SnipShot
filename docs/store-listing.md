# App Store に載せる文と画像

App Store Connect の欄に、そのまま貼る文案です。**名前は仮**。動きが変わったら、ここも直します。

- 文案は、v1.0 の動きに合わせてある。[release-check.md](release-check.md) で確かめ終わるまでは下書き
- 価格・ほかの会社の製品の名前・「トレイはスクショに写らない」は書かない
- 長さは、下の表の数を超えない（2026-12-26 に Apple の説明で確かめた）

| 欄 | 上限 | 日本語 | 英語 |
|---|---|---|---|
| 名前 | 30文字 | 8 | 8 |
| 副題 | 30文字 | 16 | 28 |
| 宣伝文 | 170文字 | 72 | 147 |
| 説明文 | 4000文字 | 952 | 2082 |
| キーワード | 100バイト（UTF-8。漢字とかなは1字3バイト） | 88 | 89 |

キーワードは、3文字以上の語を `,` だけで区切る。名前・副題・カテゴリにある語は繰り返さない（副題に「スクショ」と screenshots があるので、入れていない）。

## 日本語

### 名前（仮）

```text
ShotTray
```

### 副題

```text
撮ったスクショを、画面の隅に残す
```

### 宣伝文

審査に出さずに、いつでも変えられる欄。

```text
macOS で撮ったスクリーンショットが、画面の隅のトレイに残ります。クリックでコピー、ドラッグで添付。フォルダを開いて探さずに、すぐ使えます。
```

### 説明文

```text
撮ったスクリーンショットを、画面の隅のトレイに残すアプリです。
クリックでコピー、ドラッグでほかのアプリに添付できます。

■ できること
・撮ると、画面の左下か右下のトレイに積まれます
・ポインタを乗せると、1枚ずつ並びます。残す枚数は、3枚か5枚です
・並んだ1枚に乗せると、横に大きく見えます
・何枚かをまとめて、ドラッグで渡したり、コピーしたりできます
・しばらく触らないと、隅で小さくなります。出したままにもできます
・option と command を押したままポインタを動かし、離すと、その範囲を撮れます。クリックは要りません（設定でオンにします）
・右クリックで、開く、Finderに表示、トレイから外す、ゴミ箱に入れる
・✕ を押したときに、トレイから外すだけか、ファイルもゴミ箱に入れるかを選べます
・メニューバーから、最近の6枚を見て、コピーや添付ができます。トレイが空なら、まとめて並べることもできます
・画面収録も残せます。残さない設定にもできます
・使わないときは、中身を持ったまま、トレイをしまえます
・トレイから外すだけなら、ファイルは消えません。アプリを終了しても、Mac を再起動しても、また開けばトレイの中身は戻ります

■ 対象
・macOS の撮影（shift + command + 3、4、5）で、ファイルに保存したスクリーンショットと画面収録です
・control キーを足して、クリップボードだけに撮ったものは出ません
・ほかの撮影アプリで撮ったものは、出ないことがあります

■ 使う前に
1. スクリーンショットの保存先のフォルダを選びます。変えていなければデスクトップです
2. shift + command + 5 の「オプション」で、「フローティングサムネールを表示」を切ります。切らなくても使えますが、トレイに出るのが数秒遅れます

■ しないこと
・画像に書き込む機能はありません
・画面を撮るのは、option と command でなぞったときだけです。この機能を使うときだけ、macOS の画面収録の許可が要ります。ほかは、許可が無くても使えます
・通信はしません。読むのは、選んだフォルダだけです
・アカウントの登録はありません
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

### 名前（仮）

```text
ShotTray
```

### 副題

```text
Keep new screenshots at hand
```

### 宣伝文

```text
New macOS screenshots stay in a small tray in the corner of your screen. Click to copy, drag to attach. No need to open a folder and look for them.
```

### 説明文

```text
ShotTray keeps your new screenshots in a small tray in the corner of the screen.
Click one to copy it, or drag it into another app to attach it.

WHAT YOU CAN DO
- Take a screenshot, and it lands in the tray at the bottom left or bottom right
- Point at the tray to spread your screenshots out. Choose whether to keep up to 3 or up to 5
- Point at one of them to see it larger
- Drag them all out at once, or copy them all with one click
- The tray shrinks into the corner when you're not using it. You can also keep it full size
- Hold option and command, move the pointer over an area, and let go to capture it. No clicking (turn this on in Settings)
- Right-click to open a screenshot, show it in Finder, remove it from the tray, or move it to the Trash
- Choose what ✕ does: only remove the screenshot from the tray, or move the file to the Trash, too
- See your 6 most recent screenshots from the menu bar. Copy them or drag them, or fill an empty tray with the latest ones
- Keep screen recordings too, or leave them out
- Put the tray away when you don't need it. It keeps its contents
- Removing a screenshot from the tray doesn't delete the file. What's in the tray comes back when you reopen the app, even after restarting your Mac

WHAT IT WORKS WITH
- Screenshots and screen recordings that macOS saves as files (Shift-Command-3, 4, or 5)
- Screenshots copied only to the clipboard with the Control key don't appear
- Files from other screenshot apps may not appear

BEFORE YOU START
1. Choose the folder where your screenshots are saved. It's the Desktop unless you changed it
2. Press Shift-Command-5, open Options, and turn off Show Floating Thumbnail. ShotTray also works with it on, but screenshots reach the tray a few seconds late

WHAT IT DOESN'T DO
- It has no markup tools
- It captures the screen only when you hold option and command and move the pointer. Only that feature needs the macOS Screen Recording permission. Everything else works without it
- It makes no network connections, and it reads only the folder you choose
- There is no account to create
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
| 1 | 作業中の画面の右下に、3枚の束 | 撮ったスクショが、画面の隅に残る | New screenshots stay in the corner |
| 2 | 広げたトレイ。ポインタの下の1枚に「クリックでコピー」 | 乗せると並ぶ。クリックでコピー | Point to spread them out. Click to copy |
| 3 | 1枚を、書きかけのメールへドラッグしているところ | ドラッグで、そのまま添付 | Drag one out to attach it |
| 4 | メニューバーから開いた、最近の6枚 | 最近の6枚は、メニューバーから | Your last 6, from the menu bar |
| 5 | 作業中の画面で、範囲をなぞっているところ（幕と枠、押している2つのキーの図） | 押したままなぞって、離すと撮れる | Hold two keys, move, let go |
| 6 | 設定の画面（保存先のフォルダと、残す枚数） | 読むのは、選んだフォルダだけ | Reads only the folder you choose |

## もとにした Apple の説明

- 欄と長さ: [App information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/)、[Platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/)
- 画像の寸法: [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
- キーワードと画像の選び方: [App Store search](https://developer.apple.com/app-store/search/)、[Product page](https://developer.apple.com/app-store/product-page/)
- 書いてはいけないこと: [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) の 2.3
