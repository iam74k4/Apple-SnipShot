<!--
公開ページ（サポート URL）にそのまま載せる文。日本語と英語は同じ中身にする。
載せる前に: 連絡先を日英とも入れる。下のプライバシーポリシーのリンクを、公開した URL に変える（日英とも）。画面の言葉（「」の中）が、出す版と同じかを見る。
載せたら、同じ URL を Sources/SnipTuck/AppInfo.swift の supportURL と App Store Connect に入れる。
-->

# SnipTuck の使い方と問い合わせ

macOS で撮ったスクリーンショットを、画面の隅のトレイに残すアプリです。

## はじめに

1. SnipTuck を開き、「フォルダを選ぶ…」で、スクリーンショットの保存先を選びます。変えていなければデスクトップです
2. shift + command + 5 を押して「オプション」を開き、「フローティングサムネールを表示」のチェックを外します。切らなくても使えますが、トレイに出るのが数秒遅れます
3. shift + command + 4 で1枚撮ります。画面の隅のトレイに出れば、準備は終わりです

Dock には出ません。ふだんは、メニューバーのアイコンから使います。

## 使い方

| したいこと | すること |
|---|---|
| 並べて見る | トレイにポインタを乗せる |
| 大きく見る | 並んだ1枚にポインタを乗せ、少し待つ |
| コピーする | 1枚をクリックする |
| ほかのアプリに添付する | 1枚をドラッグして、相手のアプリに落とす |
| 全部をまとめて渡す | 広げたトレイの「5枚まとめて」をドラッグする（クリックすると、全部をコピー）。枚数は、トレイにある数に合わせて変わる。広がる前の束をドラッグしても、全部が渡る |
| なぞって撮る | 設定の「option + command でなぞって撮る」をオンにする。2つのキーを押したままポインタを動かし、離すと撮れる。やめるときは、離す前にクリックする |
| 開く、Finderに表示、ゴミ箱に入れる | 1枚を右クリックする |
| 1枚だけ外す | ポインタを乗せて、左上の ✕ を押す |
| ✕ で、ファイルもゴミ箱に入れる | 設定の「✕ を押したとき」を「ゴミ箱に入れる」にする。✕ が、赤いゴミ箱の印に変わる |
| 全部外す | 広げたトレイの「すべて外す」を押す |
| トレイを隠す | 右クリックかメニューバーから「トレイをしまう」を選ぶ。次に撮ったときか、「しまったトレイを戻す」で戻る |
| 前に撮ったものを使う | メニューバーの一覧から、クリックでコピー、ドラッグで添付する。トレイが空なら、「新しい5枚をトレイに並べる」でまとめて並べる（枚数は、残す枚数に合わせて変わる） |
| 小さくせず、出したままにする | 設定の「しばらく使わないときは小さくする」をオフにする |
| 置く隅・残す枚数・画面収録を変える | メニューバーの「設定…」を開く |
| Mac を起動したら自動で開く | 設定の「ログイン時に開く」をオンにする |

トレイから外しても、ファイルは消えません。ファイルがゴミ箱に移るのは、「ゴミ箱に入れる」を選んだときと、設定で ✕ をゴミ箱に入れるように変えて押したときだけです。
トレイの中身は、外すか、残す枚数を超えるか、ファイルが無くなるまで残ります。SnipTuck を終了しても、Mac を再起動しても、また開けば戻ります。
「撮ったスクショをトレイに残す」を切ると、トレイは空になり、入れ直しても戻りません（ファイルは残ります）。切っている間も、メニューバーの「新しい5枚をトレイに並べる」で並べられますが、SnipTuck を終了すると空に戻ります。

## トレイに出ないとき

上から順に確かめてください。

1. **トレイをしまってある。** メニューバーに「しまったトレイを戻す」があれば、押します
2. **「撮ったスクショをトレイに残す」がオフ。** 設定でオンにします。画面収録だけが出ないときは、同じ設定の「画面収録も残す」をオンにします
3. **保存先が違う。** shift + command + 5 →「オプション」の「保存先」と、SnipTuck の設定の「スクショのあるフォルダ」を、同じフォルダにします。「保存先」が「クリップボード」やアプリになっていると、ファイルができないので出ません。画面収録だけが出ないときは、画面収録を選んだ状態でも「保存先」を確かめます（macOS 27 では、別々に覚えていることがあります）
4. **macOS のサムネールが出ている。** 右下のサムネールが消えるまで、ファイルは保存されません。数秒待つか、「はじめに」の2で切ります
5. **control キーを足して撮った。** クリップボードだけに入り、ファイルができないので出ません
6. **ほかの撮影アプリで撮った。** 対象は macOS の撮影だけです。ほかのアプリのものは、出ないことがあります
7. **SnipTuck を開く前に撮った。** 自動では並びません。メニューバーの一覧から、コピーや添付ができます

フォルダの知らせが出たときは:

- 「このフォルダに、スクショはありません」: 保存先と違うフォルダを選んでいるかもしれません。上の3を確かめて、選び直します
- 「保存先のフォルダを開けません」: 「フォルダを選ぶ…」で選び直します
- 「（ディスクの名前）がつながっていません」: ディスクをつなぐと、自動で続きます

## なぞっても撮れないとき

1. **設定がオフ。** 「option + command でなぞって撮る」をオンにします。初めはオフです
2. **画面収録の許可が無い。** 設定に「画面収録の許可が要ります」と出ていれば、「システム設定を開く」を押して、SnipTuck をオンにします。オンにしても始まらなければ、SnipTuck を開き直します
3. **なぞり方が小さいか、短い。** 押してから、少し長めに動かします。細すぎる範囲は撮りません
4. **ほかのキーかボタンを押した。** 途中でほかのキーを押すか、クリックすると、やめます。一度離して、押し直します
5. **フォルダを開けない。** 撮ったものは、選んだフォルダに保存します。フォルダの知らせが出ていれば、先に選び直します

macOS が「SnipTuck が画面にアクセスできます」のように、続けて許すかを時々たずねることがあります。続けて使うときは、許可します。

## スクリーンショットにトレイが写るとき

macOS のバージョンや撮り方によっては、写ることがあります。撮る前に「トレイをしまう」を選んでください。

## やめるとき

1. SnipTuck の設定で、「ログイン時に開く」をオフにします
2. macOS のサムネールを戻します。shift + command + 5 →「オプション」→「フローティングサムネールを表示」にチェックを付けます
3. メニューバーから「SnipTuck を終了」を選びます
4. Finder の「アプリケーション」で、SnipTuck をゴミ箱に入れます

- 撮ったスクリーンショットは、保存先のフォルダに残ります
- 先にアプリを消したときは、「システム設定」→「一般」→「ログイン項目と機能拡張」（macOS 14 では「ログイン項目」）に SnipTuck が残っていないかを見ます
- SnipTuck の設定のファイルは、Mac に残ることがあります。消すときは、Finder で shift + command + G を押し、`~/Library/Containers` を開いて、SnipTuck（`com.iam74k4.SnipTuck`）のフォルダだけをゴミ箱に入れます

## 問い合わせ

連絡先: **（所有者が決める）**

次のことを書いてください。スクリーンショットの中身は、送らなくてかまいません。

- SnipTuck のバージョン（設定のいちばん下の「情報」）と、macOS のバージョン
- したことと、起きたこと

購入と返金は Apple が扱います: <https://reportaproblem.apple.com/>

[プライバシーポリシー](../PRIVACY.md)

---

# SnipTuck Help and Contact

SnipTuck keeps the screenshots you take with macOS in a tray in the corner of the screen.

## Getting started

1. Open SnipTuck, click Choose Folder…, and choose where your screenshots are saved. It’s the Desktop unless you changed it
2. Press Shift-Command-5, open Options, and uncheck Show Floating Thumbnail. SnipTuck also works with it on, but screenshots reach the tray a few seconds late
3. Press Shift-Command-4 and take a screenshot. When it appears in the tray, you’re ready

SnipTuck doesn’t appear in the Dock. Use it from its menu bar icon.

## Using the tray

| To do this | Do this |
|---|---|
| Spread your screenshots out | Point at the tray |
| See one larger | Point at it in the expanded tray and wait a moment |
| Copy | Click a screenshot |
| Attach to another app | Drag a screenshot and drop it in the app |
| Attach them all at once | Drag All 5 at the top of the expanded tray (click it to copy them all). The number follows what’s in the tray. Dragging the pile before it expands also takes them all |
| Capture an area without clicking | Turn on “Hold option + command to capture” in Settings. Hold both keys, move the pointer, and let go. To cancel, click before you let go |
| Open, Show in Finder, Move to Trash | Right-click a screenshot |
| Remove one | Point at it and click ✕ at its top left |
| Move the file to the Trash with ✕ | In Settings, set Clicking ✕ to Move to Trash. The ✕ becomes a red trash can |
| Remove all | Click Clear All in the expanded tray |
| Hide the tray | Choose Hide Tray from the right-click menu or the menu bar. It comes back with your next screenshot, or when you choose Show Tray |
| Use earlier screenshots | Click one in the menu bar list to copy it, or drag it to attach it. When the tray is empty, click Put the Latest 5 in the Tray to fill it (the number follows Screenshots to keep) |
| Keep the tray full size | Turn off “Shrink when not in use” in Settings |
| Change the corner, how many to keep, or screen recordings | Open Settings… from the menu bar |
| Open SnipTuck when your Mac starts | Turn on Open at login in Settings |

Removing a screenshot from the tray doesn’t delete the file. A file goes to the Trash only when you choose Move to Trash, or when you click ✕ after setting it to do so.
Screenshots stay in the tray until you remove them, newer ones take their place, or the file is gone. They come back when you reopen SnipTuck, even after restarting your Mac.
Turning off “Keep screenshots in the tray” empties the tray, and turning it back on doesn’t refill it (your files stay). While it’s off, you can still click Put the Latest 5 in the Tray in the menu bar, but the tray is empty again after you quit SnipTuck.

## If a screenshot doesn’t appear

Check these in order.

1. **The tray is hidden.** If the menu bar shows Show Tray, click it
2. **“Keep screenshots in the tray” is off.** Turn it on in Settings. If only screen recordings are missing, turn on “Include screen recordings” there
3. **The folder is different.** Press Shift-Command-5 and open Options. The “Save to” folder there and the Screenshots Folder in SnipTuck’s settings must be the same. If “Save to” is set to Clipboard or an app, no file is saved, so nothing appears. If only screen recordings are missing, select screen recording and check “Save to” again (macOS 27 can keep a separate folder for recordings)
4. **The macOS thumbnail is showing.** The file isn’t saved until the thumbnail at the bottom right goes away. Wait a few seconds, or turn it off as described in step 2 above
5. **You held the Control key.** The screenshot went only to the clipboard, so there is no file
6. **You used another screenshot app.** SnipTuck is made for macOS screenshots. Files from other apps may not appear
7. **You took it before opening SnipTuck.** Earlier screenshots aren’t added automatically. You can copy or drag them from the list in the menu bar

If you see a message about the folder:

- “There are no screenshots in this folder”: you may have chosen a different folder from the one macOS saves to. Check step 3 above and choose it again
- “Can’t open the screenshots folder”: click Choose Folder… and choose it again
- “(disk name) isn’t connected”: connect the disk, and SnipTuck continues by itself

## If holding option and command doesn’t capture

1. **It’s off.** Turn on “Hold option + command to capture” in Settings. It’s off at first
2. **Screen Recording isn’t allowed.** If Settings shows “Needs Screen Recording permission”, click Open System Settings and turn on SnipTuck. If it still doesn’t start, reopen SnipTuck
3. **The movement was too small or too short.** Move a little farther while holding the keys. Very thin areas aren’t captured
4. **You pressed another key or a button.** Pressing another key or clicking cancels it. Let go and press the two keys again
5. **The folder can’t be opened.** Captures are saved in the folder you chose. If there’s a message about the folder, choose it again first

macOS may ask from time to time whether SnipTuck can keep accessing your screen. Allow it to keep using this feature.

## If the tray shows up in a screenshot

This can happen depending on your macOS version and how you capture the screen. Choose Hide Tray before you take the screenshot.

## If you stop using SnipTuck

1. Turn off Open at login in SnipTuck’s settings
2. Turn the macOS thumbnail back on. Press Shift-Command-5, open Options, and check Show Floating Thumbnail
3. Choose Quit SnipTuck from the menu bar
4. In Finder, open Applications and move SnipTuck to the Trash

- Your screenshots stay in their folder
- If you deleted the app first, look in System Settings > General > Login Items & Extensions (Login Items in macOS 14) and make sure SnipTuck isn’t listed
- SnipTuck’s settings file may stay on your Mac. To delete it, press Shift-Command-G in Finder, go to `~/Library/Containers`, and move only the SnipTuck folder (`com.iam74k4.SnipTuck`) to the Trash

## Contact

Contact: **（所有者が決める / to be decided by the owner）**

Please include the following. You don’t need to send the screenshots themselves.

- Your SnipTuck version (in About, at the bottom of Settings) and your macOS version
- What you did and what happened

Purchases and refunds are handled by Apple: <https://reportaproblem.apple.com/>

[Privacy Policy](../PRIVACY.md)
