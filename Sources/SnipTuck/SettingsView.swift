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
                    Text(tr("オフにすると、トレイは空になります。ファイルは残ります。"))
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
                    Text(tr("古いものはトレイから外れます。ファイルは残ります。"))
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $preferences.shrinksWhenIdle) {
                    Text(tr("しばらく使わないときは小さくする"))
                    Text(tr("10秒ほど触らないと、隅で小さくなります。ポインタを乗せると戻ります。"))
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
                Toggle(isOn: Binding(get: { preferences.tracesToCapture }, set: {
                    preferences.tracesToCapture = $0
                    if $0 { permission.ask() }
                })) {
                    Text(tr("option + command でなぞって撮る"))
                    Text(tr("2つのキーを押したままポインタを動かし、離すと、その範囲を撮ります。クリックはしません。"))
                }
                if preferences.tracesToCapture, !permission.isAllowed {
                    LabeledContent {
                        Button(tr("システム設定を開く"), action: permission.openSystemSettings)
                    } label: {
                        Text(tr("画面収録の許可が要ります"))
                        Text(tr("システム設定で SnipTuck をオンにします。撮るときだけに使います。オンにしても始まらなければ、SnipTuck を開き直してください。"))
                    }
                }
            }
            Section(tr("スクショのあるフォルダ")) {
                LabeledContent {
                    Button(access.folder == nil ? tr("フォルダを選ぶ…") : tr("変更…"), action: onChooseFolder)
                } label: {
                    Text(access.folderName ?? access.loss?.title ?? tr("まだ選んでいません"))
                    if let loss = access.loss { Text(loss.detail) }
                    if recent.looksWrong(access) { Text(RecentShots.wrongFolderNote) }
                }
                LabeledContent {
                    Button(tr("切り方を見る")) { showsThumbnailHint = true }
                        .popover(isPresented: $showsThumbnailHint, arrowEdge: .trailing) {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(ThumbnailHint.text).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                                ThumbnailHint()
                                Text(tr("戻すときは、同じ項目にもう一度チェックを入れます。切らなくても、トレイは使えます。"))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.system(size: 13))
                            .frame(width: 262)
                            .padding(16)
                        }
                } label: {
                    Text(tr("macOS のサムネール"))
                    Text(tr("トレイにすぐ出すには、切っておきます。"))
                }
            }
            Section(tr("起動")) {
                Toggle(isOn: Binding(get: { launchAtLogin.isOn }, set: { launchAtLogin.set($0) })) {
                    Text(tr("ログイン時に開く"))
                    if launchAtLogin.hasFailed { Text(tr("変えられませんでした。システム設定のログイン項目を確かめてください。")) }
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
