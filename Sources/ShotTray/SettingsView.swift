import SwiftUI

struct SettingsView: View {
    @Bindable var preferences: Preferences
    let access: FolderAccess
    let recent: RecentShots
    let launchAtLogin: LaunchAtLogin
    let onChooseFolder: () -> Void
    @State private var showsThumbnailHint = false

    var body: some View {
        Form {
            Section(tr("トレイ")) {
                Toggle(tr("撮ったスクショをトレイに残す"), isOn: $preferences.keepsShots).tint(Style.accent)
                Toggle(tr("画面収録も残す"), isOn: $preferences.includesVideos).tint(Style.accent)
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
            }
            Section(tr("スクショの保存先")) {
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
                .tint(Style.accent)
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
        .fixedSize(horizontal: false, vertical: true)
    }
}
