# Mac App Store に出す

## サンドボックスで確かめたこと（2026-12-26、macOS 27.2.1）

App Store のアプリはサンドボックスが必須なので、開発中もいつも同じ条件（`bundle/SnipShot.entitlements`）で動かす。

| こと | 結果 |
|---|---|
| macOS の撮影の設定（`com.apple.screencapture`）を読む | できない。保存先は利用者に選んでもらう |
| 選ぶ前にフォルダを読む | できない |
| 選んだフォルダの許可を覚え、起動し直しても使う | できる |
| 一覧・スクショの印（拡張属性）・画像・QuickLook のサムネール | できる |
| フォルダの変化を見張る | できる（ファイルが保存されてから約0.4秒でトレイに出る） |
| ゴミ箱に入れる | できる（確認用の小さなアプリで試した） |
| フォルダの名前を変えた・完全に消した | 名前を変えたら動いた先で続ける。消したら選び直しの知らせを出し、15秒ごとに確かめ直す |
| 次のスクリーンショットにトレイが写らないか（`sharingType = .none`） | `screencapture` の範囲の撮影と全画面の撮影では写らない。ほかの版と、ほかの撮影アプリでは確かめていない |

トレイが写らないかの行のほかは、v1.0 に向けて動きを直す前の結果。直した後の動きは、[release-check.md](release-check.md) で確かめ直す。

まだ確かめていないこと（やり方と結果の欄も release-check.md）:

- 本物の「フォルダを選ぶ」画面で選ぶこと（上の結果は、`open -a` でフォルダを渡して確かめた。製品にはこの道が無い）
- 本物の ⇧⌘3・⇧⌘4・⇧⌘5 で撮ること（上の結果は、スクショの印を付けたファイルを置いて確かめた）。画面収録に付く印は、macOS 27.2.1 のプログラムを読んで見つけたもので、本物の収録では見ていない
- デスクトップを選んだときの動きと、フォルダを Finder でゴミ箱に入れたときの動き
- 起動し直した後に、トレイの中身が戻ること（v1.0 で足した）
- 長く放っておいた後の1枚目が、遅れずに出るか
- 画面共有や遠隔操作で見たときに、トレイが見えるか（撮影から外しているので、見えないおそれがある）
- macOS 14〜26 と、Intel の Mac
- なぞって撮る（2026-12-27 に足した）: 本物の許可の画面、本物のポインタとキー、本物の撮影。確かめたのは、始める・やめる決まり（自動テスト）と、サンドボックスの中で画像を選んだフォルダに保存し、印を付け、トレイに積むところまで（見本の画像を使った）
- 何枚かをまとめて引っ張り、サンドボックスの中で動くほかのアプリ（メールなど）に渡すこと

macOS のサムネールは、アプリからは切れない見込み（設定を読めないことは確かめた。書けないことは試していない）。出ている間はファイルが保存されないので、初回の設定と設定画面で切り方を見せている。

## 出すまでに要るもの

1. App Store Connect とデベロッパサイトで
   - 2027-01-01 に、名前を SnipTuck から SnipShot に変えた。バンドル ID は変えられないので、`com.iam74k4.SnipShot` で登録し直した。前の登録（Apple ID `6852795574`）は 2027-01-02 に削除した。SKU とバンドル ID の `com.iam74k4.SnipTuck` は、もう使えない
   - 済み（2027-01-02）: App ID `com.iam74k4.SnipShot`（足した機能は無い）、プロビジョニングプロファイル（2027-08-22 まで）、アプリの登録（Apple ID `6855128173`、SKU `SnipShot`、主な言語は英語）、作品のページ（下の「公開ページ」）、日英の文、画像（日英5枚ずつ）、日本語の動画2本、カテゴリ、年齢区分（4+）、コンテンツの権利、価格（無料）、配信する国（174）、審査の連絡先（AppMixer と同じ）、審査メモ、手動での公開、プライバシーの回答（「データを収集しない」で公開した）、ビルド（TestFlight に出した）
   - 審査: 2027-01-02 に 1.0.0（29980706、タグ `v1.0.0`）を出し、審査が始まる前に取り下げた。落ちるおそれのある所と、トレイが途中で閉じる不具合の直しを、最初の配信から入れるため。同じ日に 1.0.1（29981406、タグ `v1.0.1`）を出した。公開は手動で、通ったら版の画面の「このバージョンをリリース」を押す。[確認表](release-check.md)の 1.0.0 と 1.0.1 の分は済んだ
   - プロビジョニングプロファイルは、デベロッパサイトからダウンロードして、`SnipShot.provisionprofile` の名前でこのフォルダに置く（git には入れない）。証明書は AppMixer と同じ Apple Distribution
   - 名前は「SnipShot: Snap, Copy, Paste」で登録した。「SnipShot」だけでは「すでに使用されています」と断られた。同じ名前の iPhone のアプリが App Store に2つある（[スクショの整理](https://apps.apple.com/us/app/snipshot/id6748581822)と、[写真の傾きを直すもの](https://apps.apple.com/us/app/snipshot-crop-straighten/id6823190713)。2027-01-01 に日米英で確認）。アプリの中の名前は SnipShot のまま。商標は調べていない
2. `develop` を `main` へマージする（Create a merge commit）。`auto-release.yml` が審査に出す版のタグを打つ
   - 版（`bundle/Info.plist`）と CHANGELOG の先頭の見出しが違うときや、番号が飛んだときは、プルリクエストの `version` のチェックで止まる
   - `develop` を通さずに `main` へ入れた直しは、`make check-tag` で確かめて `make tag` で打つ
   - TestFlight で試すだけなら、版もタグも変えない。ビルド番号だけが変わる
3. 審査に出すビルドを決める
   - TestFlight で確かめたビルドのあと、`Sources`・`bundle`・`Package.swift` と組み立ての手順が変わっていなければ、作り直さずにそれを出す（4 は要らない）
   - 変わっていれば、タグを打ったコミットで作り直し、TestFlight で確かめ直す

   ```bash
   make mas MAS_IDENTITY="Apple Distribution: 名前 (TEAMID)" MAS_INSTALLER_IDENTITY="3rd Party Mac Developer Installer: 名前 (TEAMID)" PROVISION_PROFILE=SnipShot.provisionprofile
   ```

   - 証明書・プロファイルが無いか、公開ページが2つとも開けないと、足りないものを全部言って止まる
   - `dist/mas/SnipShot.app` に組み立てる。ふだん使っている `dist/SnipShot.app` には触らない
   - 出来上がりを `scripts/check-app.sh` で調べ、違うところがあれば `.pkg` を作らない。CI も同じ検査をする
   - ビルド番号は、いまの時刻（1970 年からの分）から付く。同じ版を出し直しても重ならない
4. `dist/SnipShot-<版>.pkg` を Transporter で送る。自動で送る仕組みは、AppMixer の `release.yml` と `scripts/asc.py` を持ってこられる
5. `dist/SnipShot-<版>-<ビルド番号>.dSYM.zip` を、`dist` の外に移して取っておく。クラッシュの記録を関数名に直すのに要る。`make clean` で消える
6. 出したら、配信を待たずに `develop` の版と CHANGELOG の見出しを次に上げる。配信が始まったら、そのタグに GitHub Release を作る

リジェクトされて直すときは、版を1つ上げて、新しいタグで出し直す。前のタグは動かさない。版とタグの決まりは、全リポジトリで同じ `scripts/version.sh` が守る（設定は `scripts/version.conf`）。

組み立てで決めていること:

- リリース版は、Apple シリコンと Intel の両方で動く形にする。Xcode 27.3 は Intel 向けに「非推奨」の警告を出す。作れなくなったら外す
- 使った SDK の版を実行ファイルに記録する。macOS はこの版を見て、ボタンなどの見た目を決める。Xcode を上げたら、画面を見直す
- エンタイトルメントは、決めた3つちょうどでなければ止まる。足すときは、下の表に理由を書き、`scripts/check-app.sh` にも足す

## App Store Connect の欄と答え

文と画像の案は [store-listing.md](store-listing.md)。住所・電話・氏名・メールアドレスは、画面にだけ入れて、文書にもリポジトリにも書かない。

| 欄 | 答え | 決まり |
|---|---|---|
| 名前 | SnipShot: Snap, Copy, Paste | 30文字まで。審査に出すまで変えられる |
| バンドル ID | `com.iam74k4.SnipShot` | 1つでもアップロードすると変えられない |
| 主な言語 | 英語。日本語を足す | 訳の無い国では、主な言語の文が出る。アプリの画面も、日本語以外は英語 |
| カテゴリ | 主: 仕事効率化、副: ユーティリティ | 主は `Info.plist` とそろえる |
| 年齢区分 | すべて「なし」「いいえ」。4+ になった | 必須 |
| コンテンツの権利 | ほかの人のコンテンツは含まない | |
| アプリのプライバシー | 「いいえ、このアプリからデータを収集しません」 | Mac の中だけで使うものは、収集にあたらない |
| プライバシーポリシーの URL | `https://opusmeum.dev/apps/item/snipshot/privacy`（英語は末尾に `?lang=en`） | 必須。アプリの中からも開けること（5.1.1(i)） |
| サポート URL | `https://opusmeum.dev/apps/item/snipshot/support`（英語は末尾に `?lang=en`） | 必須。本物の連絡先が載っていること（1.5） |
| EU の事業者（トレーダー）の申告 | アカウントの申告（ノントレーダー）が、そのまま効いている | 事業者なら、住所か私書箱・電話・メールが EU の製品ページに出る |
| アクセシビリティ | 初めは空のままにする。VoiceOver などを確かめてから入れる | 今は任意 |
| 価格 | 無料（2026-12-28 に所有者が決めた） | |
| 配信する国 | 中国本土を除くすべての国と地域（174）。2026-12-28 に所有者が決めた | あとから足せる |
| 中国本土の申告 | 配信しないので出さない | 配信するなら、セキュリティアセスメントの証明と報告書、AI 生成コンテンツの申告が要る（「アプリのコンプライアンス」） |
| 副題・宣伝文・説明文・キーワード・画像 | store-listing.md | 説明文・キーワード・画像は必須 |
| 著作権 | `2026 iam74k4` | 必須。© は自動で付く。`Info.plist` とそろえる |
| 審査の連絡先 | 画面にだけ入れる | 必須。電話は `+81` から書く |
| 審査用のログイン | 要らない | |
| 審査メモ | 下の英文 | 4000バイトまで |
| 公開の方法 | 手動。通った後に製品ページを見てから出す | |
| 暗号 | 答えは要らない見込み（`ITSAppUsesNonExemptEncryption` で申告してある） | |

2つの URL は `Sources/SnipShot/AppInfo.swift` にも入れてあり、設定の「情報」から、画面と同じ言語で開く。

## 公開ページ

OpusMeum の SnipShot の作品に載せる。2026-12-28 に公開した。作品を非公開に戻すと、2つのページは 404 になる。[support.md](support.md) と [PRIVACY.md](../PRIVACY.md) を直したら、サイトにも貼り直す。書き込みは管理画面（<https://opusmeum.dev/admin>）から行う。

| 欄 | 入れるもの |
|---|---|
| 名前・区分・slug | SnipShot、個人開発、`snipshot`（App Store とアプリから指すので、変えない） |
| プラットフォーム・年・状態 | macOS、2026、準備中。配信が始まったら「公開中」にし、App Store へのリンクを足す |
| 説明 | 撮ったスクリーンショットを画面の隅のトレイに残す、メニューバーのアプリ。クリックでコピー、ドラッグで添付する。 |
| タグ | Swift、SwiftUI、AppKit |
| 画像・動画 | `marketing/app-store/ja` の5枚と、`marketing/site` の `copy.mp4`（コピペ、19.2秒）・`mask.mp4`（マスク、14.4秒）。流れは [store-listing.md](store-listing.md) の動画と同じ。動画は git に入れない。2027-01-01 に撮り直し、同じ日にサイトへ載せた。`4-menu` と `5-settings` は 2027-01-02 に差し替えた |
| アイコン | `swift scripts/make-icon.swift <出力>.iconset` の `icon_256x256.png`。サイトは絵の余白のぶん左へ寄せるので、余白の無い `docs/images/icon.png` は使わない |
| 規約とサポート | [support.md](support.md) と [PRIVACY.md](../PRIVACY.md)。連絡先はサイトの設定のものが出る |

## エンタイトルメントの理由

付けるのはこの3つだけ。通信は使わない。なぞって撮るのに要る画面収録の許可は、エンタイトルメントではなく、使う人が macOS の画面で与えるもの（下の「画面収録の許可」）。

| エンタイトルメント | 何のために | 外すと | 使うところ |
|---|---|---|---|
| `app-sandbox` | Mac App Store の必須の条件（2.4.5 (i)） | 出せない | アプリ全体 |
| `files.user-selected.read-write` | 利用者が選んだフォルダの一覧とスクショを読む。書く許可は、ファイルをゴミ箱に入れる（右クリックの「ゴミ箱に入れる」と、設定で選んだときの ✕）のと、なぞって撮ったものと、マスクした写しを保存するため | フォルダを読めない。読むだけにすると、ゴミ箱に入れられず、撮ったものを保存できない | `FolderAccess`、`ShelfController`、`ShotFiles` |
| `files.bookmarks.app-scope` | 選んだフォルダの許可を覚えて、次に開いたときも使う | 開くたびに、フォルダを選び直してもらうことになる | `FolderAccess` |

「外すと」は、Apple の説明から書いた。1つずつ外して試してはいない。

## 画面収録の許可

「option + command でなぞって撮る」だけに使う。設定は初めはオフで、使う人がオンにしたときに初めて求める。オフの間は、画面を撮る命令も、ポインタの見張りも動かない。トレイは、許可が無くてもすべて使える。

- 撮るのは、使う人が2つのキーを押してなぞり、離したときだけ。撮っている間は、画面に幕と枠を出す
- 自分の窓（トレイ・知らせ・幕）は除いて撮る
- アクセシビリティと入力監視の許可は使わない。見るのは、ポインタの位置、修飾キーの今の状態、キーが最後に押された時刻だけ。どのキーかは分からない
- macOS 15 からは、画面収録を許したアプリについて、続けて許すかを macOS が時々たずねる。アプリからは止められない

## 審査メモ（英文）

提出の直前に、出来上がった版でこのとおりに操作して、違うところを直す。

```text
SnipShot keeps the screenshots taken with macOS in a small tray in the corner of the screen. It is a menu bar app, so it has no Dock icon. It starts working after you choose a folder in step 1.

HOW TO TEST
1. Open the app. In the welcome window, click "Choose Folder…". The Desktop, where macOS saves screenshots by default, is already open in the panel. Click "Use This Folder".
2. Press Shift-Command-5, open Options, and uncheck "Show Floating Thumbnail". If you leave it on, macOS saves each file a few seconds later, so the screenshot also reaches the tray a few seconds late.
3. Press Shift-Command-3 two or three times. The screenshots appear in the tray at the bottom right of the screen.
4. Click "Get Started". From here on, the app is in the menu bar.
5. Move the pointer over the tray. The screenshots spread out. Click one to copy it, then paste it into TextEdit or Mail. Drag one into a Mail message to attach it.
6. Point at one screenshot in the spread-out tray to see it larger. Drag "All 3" at the top to attach all of them at once, or click it to copy them all.
7. Leave the tray alone for about 10 seconds. It shrinks into the corner. Point at it to bring it back.
8. Right-click a screenshot for Copy, Mask and Copy…, Open, Show in Finder, Remove from Tray, Hide Tray, and Move to Trash.
9. Click the menu bar icon to see the 6 most recent screenshots and Settings.
10. Optional: in Settings, turn on "Hold option + command to capture" and allow Screen Recording when macOS asks. If macOS asks you to quit and reopen the app, do so. Then hold Option and Command, move the pointer without clicking, and let go. The selected area is saved in the folder you chose and appears in the tray. Click to cancel.

If you closed the welcome window before choosing a folder, open the app again to bring it back.

GOOD TO KNOW
- The tray is excluded from screen captures (NSWindow.sharingType = .none), so that it does not cover the user's next screenshot. It may be missing from your own screenshots, recordings, or screen sharing. It is visible on the Mac's display.
- "Mask and Copy…" (right-click, or the button at the top right of a screenshot you point at) reads the text in that one image on the Mac with the Vision framework and covers details such as email addresses and phone numbers. The user checks and edits the covered areas before copying. A new image is saved next to the original, which is not changed.
- The tray shows the files macOS saves, and it works without the Screen Recording permission. The app captures the screen itself only when the user turns on "Hold option + command to capture" (off by default) and makes the gesture in step 10. While selecting, the screen dims and the area is outlined.
- Only screenshots and screen recordings that macOS saves as files appear in the tray. Those copied only to the clipboard with the Control key do not.

PERMISSIONS
- The app reads only the folder the user chooses (user-selected files). Write access is used to move a file to the Trash (when the user chooses Move to Trash, or clicks ✕ after setting "Clicking ✕" to "Move to Trash" in Settings, off by default) and to save images captured with the gesture in step 10 or made with "Mask and Copy…".
- Screen Recording is requested only when the user turns on "Hold option + command to capture". The app does not use the Accessibility or Input Monitoring permissions. It reads the pointer position, the state of the modifier keys, and the time of the last key press, never which key was pressed.
- A security-scoped bookmark keeps access to that folder after a relaunch.
- "Open at login" is off until the user turns it on.
- The app makes no network connections. There is no account, no in-app purchase, and no data collection.
```

操作の流れは、App Store のアプリプレビューで見られる。

## 審査で見られそうなところ

- ログイン時に開くのは、利用者がオンにしたときだけ。初回の設定のチェックも、初めはオフ（ガイドライン 2.4.5 (iii)）
- 画面を撮るのは、使う人がオンにして、なぞったときだけ。撮っている間は幕と枠で分かるようにしてある（2.5.14）。許可は、使う人がオンにしたときに求める
- 更新は App Store だけ。ライセンスキーは使わない（2.4.5 (vi)(vii)）
- マスクの文字を読むのは、使う人が「マスクしてコピー…」を開いたときの1枚だけ。Mac の中で読み、読んだ文字は残さない。見落としがあることは、選ぶ画面にいつも出している（2.3.1 の言いすぎにならないように、説明文でも「すべて隠す」とは書かない）
- Dock に出ず、フォルダを選ぶまで何も起きない。「動かない」と受け取られないように、審査メモに手順を書く（2.1）
- トレイが審査する人の画面の写しに写らない。審査メモに理由を書く
- 仮の文や、開けない URL を残さない（2.1）

もとにした Apple の説明: [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)、[App information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/)、[Platform version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/)、[App privacy](https://developer.apple.com/app-store/app-privacy-details/)、[EU の事業者の申告](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/)、[アクセシビリティの表示](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels/)
