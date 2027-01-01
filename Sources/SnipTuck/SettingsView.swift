import SwiftUI

struct SettingsView: View {
    @Bindable var preferences: Preferences
    let access: FolderAccess
    let recent: RecentShots
    let launchAtLogin: LaunchAtLogin
    let permission: ScreenPermission
    let onChooseFolder: () -> Void
    /// 低い画面では、窓の下がはみ出さないように、この高さで止めて中を送る
    var maxHeight = SettingsView.maxHeight(on: NSScreen.main?.visibleFrame.height)
    @State private var showsThumbnailHint = false

    /// 題の帯と、上下の少しの余りを引く
    static func maxHeight(on screenHeight: CGFloat?) -> CGFloat { max((screenHeight ?? 800) - 48, 320) }

    var body: some View {
        Form {
            Section(tr("トレイ")) {
                Toggle(isOn: $preferences.keepsShots) {
                    Text(tr("撮ったスクショをトレイに残す"))
                    Text(tr("オフにするとトレイが空になります。"))
                }
                Toggle(tr("画面収録も残す"), isOn: $preferences.includesVideos)
                Picker(tr("置き場所"), selection: $preferences.corner) {
                    Text(tr("左下")).tag(ShelfCorner.left)
                    Text(tr("右下")).tag(ShelfCorner.right)
                }
                .pickerStyle(.segmented)
                Picker(selection: $preferences.limit) {
                    ForEach(Preferences.limits, id: \.self) { Text(tr("%lld枚", $0)).tag($0) }
                } label: {
                    Text(tr("残す枚数"))
                    Text(tr("古いものから外れます。"))
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $preferences.dropsOld) {
                    Text(tr("1日たったら外す"))
                    Text(tr("ファイルは残ります。"))
                }
                Toggle(isOn: $preferences.shrinksWhenIdle) {
                    Text(tr("使わないときは小さくする"))
                    Text(tr("約10秒で縮み、ポインタを乗せると戻ります。"))
                }
                Picker(selection: $preferences.trashesOnClose) {
                    Text(tr("トレイから外す")).tag(false)
                    Text(tr("ゴミ箱に入れる")).tag(true)
                } label: {
                    Text(tr("✕ を押したとき"))
                    Text(preferences.trashesOnClose ? tr("ファイルもゴミ箱に入ります。") : tr("ファイルは残ります。"))
                }
                .pickerStyle(.segmented)
            }
            Section(tr("撮る")) {
                Toggle(isOn: $preferences.copiesOnCapture) {
                    Text(tr("撮ったスクショをすぐコピーする"))
                    Text(tr("撮るたびに、クリップボードの中身が入れ替わります。"))
                }
                // トレイに届いたことをきっかけにコピーするので、残さない設定では働かない
                .disabled(!preferences.keepsShots)
                Toggle(isOn: Binding(get: { preferences.tracesToCapture }, set: {
                    preferences.tracesToCapture = $0
                    if $0 { permission.ask() }
                })) {
                    Text(tr("option + command でなぞって撮る"))
                    Text(tr("押したままクリックせずになぞり、離すと撮れます。"))
                }
                if preferences.tracesToCapture, !permission.isAllowed {
                    LabeledContent {
                        Button(tr("システム設定を開く"), action: permission.openSystemSettings)
                    } label: {
                        Text(tr("画面収録の許可が必要です"))
                        Text(tr("システム設定で SnipTuck をオンにしてください。始まらないときは、開き直してください。"))
                    }
                }
            }
            Section(tr("スクショの保存先")) {
                LabeledContent {
                    Button(access.folder == nil ? tr("フォルダを選ぶ…") : tr("変更…"), action: onChooseFolder)
                } label: {
                    Text(access.folderName ?? access.loss?.title ?? tr("未選択"))
                    if let loss = access.loss {
                        Text(loss.detail)
                    } else {
                        Text(tr("macOS の保存先（⇧⌘5 →「オプション」）と同じフォルダにします。"))
                        if recent.looksWrong(access) {
                            Text(RecentShots.wrongFolderNote)
                        } else if access.awaitsFirstShot, preferences.keepsShots {
                            Text(tr("まだ届いていません。⇧⌘4 で1枚撮って確かめてください。")).foregroundStyle(.primary)
                        }
                    }
                }
                LabeledContent {
                    Button(tr("手順を見る")) { showsThumbnailHint = true }
                        .popover(isPresented: $showsThumbnailHint, arrowEdge: .trailing) {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(ThumbnailHint.text).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                                ThumbnailHint()
                            }
                            .font(.system(size: 13))
                            .frame(width: 262)
                            .padding(16)
                        }
                } label: {
                    Text(tr("macOS のサムネイル"))
                    Text(tr("オフにすると、撮ってすぐトレイに出ます。"))
                }
            }
            Section(tr("起動")) {
                Toggle(isOn: Binding(get: { launchAtLogin.isOn }, set: { launchAtLogin.set($0) })) {
                    Text(tr("ログイン時に開く"))
                    if launchAtLogin.hasFailed { Text(tr("変更できませんでした。システム設定のログイン項目を確認してください。")) }
                }
                if launchAtLogin.needsApproval {
                    LabeledContent(tr("システム設定で許可してください")) {
                        Button(tr("ログイン項目を開く")) { launchAtLogin.openSystemSettings() }
                    }
                }
            }
            Section(tr("情報")) {
                LabeledContent(tr("バージョン"), value: AppInfo.version)
                if let url = AppInfo.link(AppInfo.supportURL) { Link(tr("使い方と問い合わせ"), destination: url) }
                if let url = AppInfo.link(AppInfo.privacyURL) { Link(tr("プライバシーポリシー"), destination: url) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .frame(maxHeight: maxHeight)
        .fixedSize(horizontal: false, vertical: true)
    }
}
