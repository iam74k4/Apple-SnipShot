import AppKit
import Observation
import SwiftUI

/// メニューバーから開く「最近のスクショ」の中身。開くたびに探し直す
@MainActor
@Observable
final class RecentShots {
    nonisolated static let limit = 6
    private(set) var items: [ScreenshotItem] = []
    let thumbnails: ShotThumbnails
    /// 一度は探し終えた（探している間に「まだありません」を出さない）
    private(set) var hasLoaded = false
    private(set) var now = Date()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var loadedFolder: URL?
    /// フォルダを読めなかった（許可から開き直す）
    @ObservationIgnored var onUnreadable: (() -> Void)?

    init(thumbnails: ShotThumbnails? = nil) { self.thumbnails = thumbnails ?? ShotThumbnails() }

    /// 選んだフォルダが、スクショの保存先ではなさそう（1枚も無く、既定の保存先でもない）。
    /// 本当の保存先はサンドボックスの中から読めないので、これで気づいてもらう
    func looksWrong(_ access: FolderAccess) -> Bool {
        access.folder != nil && hasLoaded && items.isEmpty && !access.isDesktop
    }

    static var wrongFolderNote: String {
        tr("このフォルダに、スクショはありません。保存先を変えていなければ、デスクトップを選んでください。")
    }

    func load(from folder: URL?, includesVideos: Bool) {
        task?.cancel()
        now = Date()
        if folder != loadedFolder {
            loadedFolder = folder
            items = []
            hasLoaded = false
        }
        guard let folder else { return }
        task = Task { [weak self] in
            let listing = await Task.detached(priority: .userInitiated) {
                ScreenshotFolder.recent(in: folder, limit: Self.limit, includesVideos: includesVideos)
            }.value
            guard let self, !Task.isCancelled else { return }
            guard case .found(let found) = listing else {
                self.onUnreadable?()
                return
            }
            self.items = found
            self.hasLoaded = true
            self.thumbnails.show(found, for: .menu)
        }
    }

    #if DEBUG
    /// 見た目の確認用
    func preview(items: [ScreenshotItem], now: Date) { (self.items, self.now, hasLoaded) = (items, now, true) }
    #endif
}

struct RecentMenuActions {
    var copy: (ScreenshotItem) -> Void = { _ in }
    var place: () -> Void = {}
    var toggleTray: () -> Void = {}
    var chooseFolder: () -> Void = {}
    var openFolder: () -> Void = {}
    var openSettings: () -> Void = {}
    var quit: () -> Void = {}
}

struct RecentMenuView: View {
    let recent: RecentShots
    let access: FolderAccess
    let tray: ShelfStore
    @Bindable var preferences: Preferences
    let actions: RecentMenuActions

    static let width: CGFloat = 348
    private static let cell = CGSize(width: 101, height: 63)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("最近のスクショ")).font(.system(size: 13, weight: .semibold))
                Spacer()
                if let name = access.folderName {
                    Text(name).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            content
            Divider()
            Toggle(isOn: $preferences.keepsShots) {
                Text(tr("撮ったスクショをトレイに残す")).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .tint(Style.accent)
            Divider()
            VStack(spacing: 0) {
                if !tray.isUnreachable, !tray.items.isEmpty {
                    MenuRow(title: tray.isPutAway ? tr("しまったトレイを戻す") : tr("トレイをしまう"), action: actions.toggleTray)
                }
                if access.folder != nil {
                    MenuRow(title: tr("フォルダを開く"), action: actions.openFolder)
                }
                MenuRow(title: tr("設定…"), shortcut: "⌘,", action: actions.openSettings).keyboardShortcut(",")
                MenuRow(title: tr("ShotTray を終了"), shortcut: "⌘Q", action: actions.quit).keyboardShortcut("q")
            }
            .padding(.horizontal, -8)
            .padding(.vertical, -4)
        }
        .font(.system(size: 13))
        .padding(14)
        .frame(width: Self.width)
    }

    /// トレイに並ぶのは、残す枚数まで（一覧の6枚すべてではない）
    private var placeTitle: String {
        let count = min(recent.items.count, preferences.limit)
        return count == 1 ? tr("新しい1枚をトレイに並べる") : tr("新しい%lld枚をトレイに並べる", count)
    }

    @ViewBuilder private var content: some View {
        if access.folder == nil {
            VStack(alignment: .leading, spacing: 10) {
                if let loss = access.loss { Text(loss.title).fontWeight(.medium) }
                Text(access.loss?.detail ?? tr("スクショの保存先を選ぶと、ここに並びます。"))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(tr("フォルダを選ぶ…"), action: actions.chooseFolder).buttonStyle(AccentButtonStyle())
            }
        } else if recent.looksWrong(access) {
            VStack(alignment: .leading, spacing: 10) {
                Text(RecentShots.wrongFolderNote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button(tr("フォルダを選び直す…"), action: actions.chooseFolder).buttonStyle(AccentButtonStyle())
            }
        } else if recent.items.isEmpty {
            Text(recent.hasLoaded ? tr("スクリーンショットはまだありません") : tr("探しています…"))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 63)
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.cell.width), spacing: 8), count: 3), alignment: .leading, spacing: 8) {
                ForEach(recent.items) { item in
                    let thumbnail = ShotThumbnail(image: recent.thumbnails.images[item.url], isVideo: item.isVideo, size: Self.cell, radius: 7)
                    VStack(spacing: 4) {
                        thumbnail
                        Text(ScreenshotLabel.text(for: item, now: recent.now))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .clickOrDrag(label: ScreenshotLabel.spoken(for: item, now: recent.now)) {
                        actions.copy(item)
                    } provider: {
                        NSItemProvider(contentsOf: item.url) ?? NSItemProvider()
                    } preview: {
                        thumbnail
                    }
                    .help(item.url.lastPathComponent)
                }
            }
            Button(action: actions.place) {
                Text(placeTitle).frame(maxWidth: .infinity)
            }
            .buttonStyle(AccentButtonStyle())
        }
    }
}

private struct MenuRow: View {
    let title: String
    var shortcut = ""
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Text(verbatim: shortcut).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(isHovered ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
