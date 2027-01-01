import AppKit
import Observation
import SwiftUI

/// メニューバーから開く「最近のスクショ」の中身。開くたびに探し直す
@MainActor
@Observable
final class RecentShots {
    /// 一覧に見せる数
    private static let limit = 6
    /// 見つけたもの全部（新しい順）。塗った写しがあれば、元のほうは入れない。トレイに並べるものは、見せる6つより後ろからも選ぶことがある
    private(set) var all: [ScreenshotItem] = []
    /// 一覧に見せるもの
    var items: [ScreenshotItem] { Array(all.prefix(Self.limit)) }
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
        tr("このフォルダにスクショがありません。通常はデスクトップにあります。")
    }

    /// 画面収録も出す（「画面収録も残す」は、トレイだけの設定）
    func load(from folder: URL?) {
        task?.cancel()
        now = Date()
        if folder != loadedFolder {
            loadedFolder = folder
            all = []
            hasLoaded = false
        }
        guard let folder else { return }
        task = Task { [weak self] in
            let listing = await Task.detached(priority: .userInitiated) {
                ScreenshotFolder.recent(in: folder)
            }.value
            guard let self, !Task.isCancelled else { return }
            guard case .found(let found) = listing else {
                self.onUnreadable?()
                return
            }
            self.all = ShotFiles.withoutMaskedOriginals(found)
            self.hasLoaded = true
            self.thumbnails.show(self.items, for: .menu)
        }
    }

    #if DEBUG
    /// 見た目の確認用
    func preview(items: [ScreenshotItem], now: Date) { (all, self.now, hasLoaded) = (items, now, true) }
    #endif
}

struct RecentMenuActions {
    let copy: (ScreenshotItem) -> Void
    let place: ([ScreenshotItem]) -> Void
    let toggleTray: () -> Void
    let chooseFolder: () -> Void
    let openFolder: () -> Void
    let openSettings: () -> Void
    let quit: () -> Void
}

struct RecentMenuView: View {
    let recent: RecentShots
    let access: FolderAccess
    let tray: ShelfStore
    let preferences: Preferences
    let actions: RecentMenuActions

    static let width: CGFloat = 348
    private static let cell = CGSize(width: 101, height: 63)
    /// ポインタが乗っている1枚
    @State private var hovered: ScreenshotItem.ID?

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
            VStack(spacing: 0) {
                if tray.loss == nil, !tray.items.isEmpty {
                    MenuRow(title: tray.isPutAway ? tr("しまったトレイを戻す") : tr("トレイをしまう"), action: actions.toggleTray)
                }
                if access.folder != nil {
                    MenuRow(title: tr("フォルダを開く"), action: actions.openFolder)
                }
                MenuRow(title: tr("設定…"), shortcut: "⌘,", action: actions.openSettings).keyboardShortcut(",")
                MenuRow(title: tr("SnipTuck を終了"), shortcut: "⌘Q", action: actions.quit).keyboardShortcut("q")
            }
            .padding(.horizontal, -8)
            .padding(.vertical, -4)
        }
        .font(.system(size: 13))
        .padding(14)
        .frame(width: Self.width)
        // 開き直したときに、前に乗せていた印を残さない（開くたびに now が変わる）
        .onChange(of: recent.now) { hovered = nil }
    }

    /// 「トレイに並べる」で並ぶもの。残す枚数までで、残さない設定の収録は入れない。
    /// トレイが空のときだけ出す（空でなければ、押しても変わらないか、残しておいた1枚を外してしまう）。
    /// 残す設定がオフなら、撮ったものは自動では積まれないので、前に並べた後に撮ったものがあるときにも出す
    var placeable: [ScreenshotItem] {
        let latest = Array(recent.all.lazy.filter { preferences.includesVideos || !$0.isVideo }.prefix(preferences.limit))
        if tray.items.isEmpty { return latest }
        guard !preferences.keepsShots, let newest = latest.first, newest.date > tray.newestPlaced else { return [] }
        return latest
    }

    @ViewBuilder private var content: some View {
        if access.folder == nil {
            VStack(alignment: .leading, spacing: 10) {
                if let loss = access.loss { Text(loss.title).fontWeight(.medium) }
                Text(access.loss?.detail ?? tr("スクショの保存先を選んでください。"))
                    .fixedSize(horizontal: false, vertical: true)
                Button(tr("フォルダを選ぶ…"), action: actions.chooseFolder).buttonStyle(AccentButtonStyle())
            }
        } else if recent.looksWrong(access) {
            VStack(alignment: .leading, spacing: 10) {
                Text(RecentShots.wrongFolderNote).fixedSize(horizontal: false, vertical: true)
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
                    let isHovered = hovered == item.id
                    VStack(spacing: 4) {
                        thumbnail.overlay {
                            if isHovered { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Style.accent, lineWidth: 2) }
                        }
                        // 乗せている間は、押すと何が起きるかを出す（トレイの1枚と同じ）
                        Text(isHovered ? tr("クリックでコピー") : ScreenshotLabel.text(for: item, now: recent.now))
                            .font(.system(size: 11))
                            .foregroundStyle(isHovered ? .primary : .secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .clickOrDrag(label: ScreenshotLabel.spoken(for: item, now: recent.now), help: item.url.lastPathComponent) {
                        actions.copy(item)
                    } begin: { view, event in
                        FileDrag.begin((item, recent.thumbnails.images[item.url]), at: CGRect(origin: .zero, size: Self.cell), radius: 7, from: view, event: event)
                    }
                    .onHover { isInside in
                        if isInside { hovered = item.id } else if hovered == item.id { hovered = nil }
                    }
                    .help(item.url.lastPathComponent)
                }
            }
            let placeable = placeable
            if !placeable.isEmpty {
                Button { actions.place(placeable) } label: {
                    Text(placeable.count == 1 ? tr("新しい1枚をトレイに並べる") : tr("新しい%lld枚をトレイに並べる", placeable.count)).frame(maxWidth: .infinity)
                }
                .buttonStyle(AccentButtonStyle())
            }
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
