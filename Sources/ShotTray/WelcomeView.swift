import Observation
import SwiftUI

/// 初回の設定の進み具合
@MainActor
@Observable
final class WelcomeProgress {
    /// この画面を開いてから、1枚トレイに届いた
    var hasArrived = false
}

/// 初回の設定。フォルダを選んでもらい、macOS のサムネールの切り方を見せる。下の帯で、撮ったものが届くことを確かめてもらう
struct WelcomeView: View {
    let access: FolderAccess
    let recent: RecentShots
    let progress: WelcomeProgress
    let launchAtLogin: LaunchAtLogin
    let onChooseFolder: () -> Void
    let onStart: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("撮ったスクショを、画面の隅に残します")).font(.system(size: 24, weight: .bold))
                    Text(tr("使う前に、2つだけ設定します。")).font(.system(size: 14)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 36)
            .padding(.top, 12)
            .padding(.bottom, 22)
            Divider()
            step(1, title: tr("スクショの保存先を選ぶ"), detail: recent.looksWrong(access)
                ? RecentShots.wrongFolderNote
                : tr("読むのは、選んだフォルダだけです。変えていなければデスクトップです。")) {
                VStack(alignment: .trailing, spacing: 8) {
                    if let name = access.folderName {
                        Label(name, systemImage: recent.looksWrong(access) ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .lineLimit(1)
                        if recent.looksWrong(access) {
                            Button(tr("フォルダを選び直す…"), action: onChooseFolder).buttonStyle(AccentButtonStyle(height: 34))
                        } else {
                            Button(tr("変更…"), action: onChooseFolder)
                        }
                    } else {
                        Button(tr("フォルダを選ぶ…"), action: onChooseFolder).buttonStyle(AccentButtonStyle(height: 34))
                    }
                }
            }
            Divider()
            step(2, title: tr("macOS のサムネールを切る"), detail: ThumbnailHint.text) { ThumbnailHint() }
            Divider()
            HStack(spacing: 20) {
                status.frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).accessibilityElement(children: .combine)
                VStack(alignment: .leading, spacing: 4) {
                    Toggle(tr("ログイン時に開く"), isOn: Binding(get: { launchAtLogin.isOn }, set: { launchAtLogin.set($0) })).toggleStyle(.checkbox)
                    if launchAtLogin.hasFailed {
                        Text(tr("変えられませんでした。システム設定のログイン項目を確かめてください。"))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 170, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if launchAtLogin.needsApproval {
                        Button(tr("システム設定で許可…")) { launchAtLogin.openSystemSettings() }.controlSize(.small)
                    }
                }
                if recent.looksWrong(access) {
                    // 選び直すほうを勧める（まだ1枚も撮っていないだけかもしれないので、進めなくはしない）
                    Button(tr("はじめる"), action: onStart).controlSize(.large)
                } else {
                    Button(tr("はじめる"), action: onStart)
                        .buttonStyle(AccentButtonStyle(height: 36))
                        .disabled(access.folder == nil)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 16)
        }
        .font(.system(size: 13))
        .frame(width: 760)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 撮ったものが届くまでの案内
    @ViewBuilder private var status: some View {
        if progress.hasArrived {
            VStack(alignment: .leading, spacing: 4) {
                Label(tr("トレイに届きました"), systemImage: "checkmark.circle.fill").font(.system(size: 14, weight: .semibold))
                (Text(tr("クリックでコピー、ドラッグで添付できます。ふだんはメニューバーにいます")) + Text(verbatim: " ") + Text(Image(nsImage: TrayGlyph.menuBarImage)).foregroundStyle(.primary).baselineOffset(-3))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if access.folder != nil {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(tr("⇧⌘4 で、1枚撮ってみてください")).font(.system(size: 14, weight: .semibold))
                    if let newest = recent.items.first {
                        Text(tr("前に撮ったもの: %@", ScreenshotLabel.age(of: newest.date, now: recent.now))).foregroundStyle(.secondary)
                    }
                }
                Text(tr("画面の隅に出てこないときは、⇧⌘5 の「オプション」で保存先を確かめてください。"))
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text(tr("どちらも、あとで設定から見直せます。")).foregroundStyle(.secondary)
        }
    }

    private func step(_ number: Int, title: String, detail: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(verbatim: "\(number)")
                .font(.system(size: 14, weight: .bold))
                .frame(width: 28, height: 28)
                .background(.quaternary, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 16, weight: .semibold)).frame(minHeight: 28)
                Text(detail).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 12)
            control().frame(width: 270, alignment: .trailing)
        }
        .padding(.horizontal, 36)
        .padding(.vertical, 20)
    }
}

/// ⇧⌘5 の「オプション」の、切ってもらう項目の図
struct ThumbnailHint: View {
    static var text: String {
        tr("⇧⌘5 を押して「オプション」を開き、「フローティングサムネールを表示」のチェックを外します。切らないと、トレイに出るのが数秒遅れます。")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("オプション")).font(.system(size: 11.5)).foregroundStyle(.secondary).padding(.vertical, 3).padding(.leading, 24)
            row(tr("フローティングサムネールを表示"), isTarget: true)
            row(tr("最後の選択部分を記憶"), isChecked: true)
            row(tr("マウスポインタを表示"))
        }
        .font(.system(size: 12.5))
        .padding(6)
        .frame(width: 262)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.quaternary))
        .accessibilityHidden(true)
    }

    private func row(_ title: String, isTarget: Bool = false, isChecked: Bool = false) -> some View {
        Text(title)
            .fontWeight(isTarget ? .semibold : .regular)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.leading, 24)
            .padding(.trailing, 8)
            .frame(maxWidth: .infinity, minHeight: 27, alignment: .leading)
            .overlay(alignment: .leading) {
                if isChecked { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).padding(.leading, 7) }
            }
            // 差し色にはしない（押せるボタンに見える）
            .background(Color.primary.opacity(isTarget ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 5))
    }
}
