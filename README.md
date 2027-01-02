<img src="docs/images/icon.png" width="96" alt="">

# SnipShot

**撮ったスクリーンショットを画面の隅のトレイに残す、macOS のメニューバーアプリ。**

![platform: macOS 14+](https://img.shields.io/badge/platform-macOS%2014%2B-222226?style=flat-square&logo=apple&logoColor=white)
![language: Swift](https://img.shields.io/badge/language-Swift-F05138?style=flat-square&logo=swift&logoColor=white)
![license: All Rights Reserved](https://img.shields.io/badge/license-All%20Rights%20Reserved-555555?style=flat-square)

![広げたトレイに2枚が並び、ポインタを乗せた1枚が横に大きく見えている](docs/images/screen.png)

## 機能

- macOS の撮影（⇧⌘3・⇧⌘4・⇧⌘5）で保存したスクリーンショットと画面収録を、左下か右下に3枚か5枚まで残す
- 撮ったスクショをすぐコピーする（設定でオンにする。初めはオフ）
- クリックでコピー、ドラッグで添付。右クリックで、開く・Finderに表示・トレイから外す・ゴミ箱に入れる
- 名前や連絡先などを黒く塗ってコピー（マスクしてコピー）。元のファイルは残る
- ポインタを乗せると並び、1枚に乗せると大きく見える
- 「5枚まとめて」のクリックかドラッグで、全部を渡す
- 使わないときは小さくなる。「トレイをしまう」で隠せる
- 1日たつと外れる（設定でオフにできる）。再起動しても中身は戻る
- 外してもファイルは残る（✕ でゴミ箱に入れる設定もある）
- メニューバーから、最近の6枚をコピー・添付
- option + command を押したままなぞって撮る（初めはオフ）
- 日本語と英語

## 動作要件

- macOS 14 以降
- なぞって撮るには「画面収録」の許可

## インストール

Mac App Store で公開予定。それまでは[ソースからビルド](#開発)する。

## プライバシー

通信しない。詳しくは [`PRIVACY.md`](PRIVACY.md)。

## 既知の制約

- クリップボードだけに撮ったもの（⌃ を足した撮影）は出ない
- ほかの撮影アプリのものは、出ないことがある

## 開発

```bash
make run     # ビルドして起動（いつもサンドボックスの中で動く）
make test    # 自動テスト
```

確かめるときに使えるコマンドと、ファイルの役目は [docs/development.md](docs/development.md)。

## ドキュメント

| 文書 | 中身 |
|---|---|
| [docs/development.md](docs/development.md) | 動かし方、ファイルの役目、文言の足し方 |
| [docs/app-store.md](docs/app-store.md) | App Store に出す手順、審査メモ、サンドボックスで確かめたこと |
| [docs/store-listing.md](docs/store-listing.md) | App Store に載せる文と画像 |
| [docs/release-check.md](docs/release-check.md) | 出す前の確認表 |
| [docs/support.md](docs/support.md) | 使い方と問い合わせ |
| [CHANGELOG.md](CHANGELOG.md) | 変更の記録 |

## ライセンス

Copyright © 2026 iam74k4. All Rights Reserved. 詳細は [`LICENSE`](LICENSE)。

[Nonet](https://github.com/iam74k4/Apple-Nonet) の開発中の版にあった「撮ったスクショを右下に残す」「最近のスクショ」を切り出したアプリ。
