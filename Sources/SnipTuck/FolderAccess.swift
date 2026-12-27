import AppKit
import Observation

/// スクリーンショットの保存先を読む許可。
/// サンドボックスの中からは、利用者が選んだフォルダしか読めない。選んだフォルダの許可（ブックマーク）を覚えておき、次の起動でも使う
@MainActor
@Observable
final class FolderAccess {
    static let bookmarkKey = "folderBookmark"
    static let awaitingKey = "folderAwaitsFirstShot"

    /// 前に選んだフォルダを開けないわけ
    enum Loss: Equatable {
        /// 動いた・名前が変わった・消えた
        case moved
        /// フォルダのあるディスクがつながっていない（ディスクの名前）
        case disconnected(String)

        var title: String {
            switch self {
            case .moved: tr("保存先のフォルダを開けません")
            case .disconnected(let volume): tr("「%@」がつながっていません", volume)
            }
        }

        var detail: String {
            switch self {
            case .moved: tr("フォルダを選び直してください。")
            case .disconnected: tr("ディスクをつなぐと再開します。")
            }
        }
    }

    /// 読めるフォルダ。まだ選んでいない・読めなくなったときは nil
    private(set) var folder: URL?
    /// 前に選んだフォルダを、開けなくなった
    private(set) var loss: Loss?
    var isLost: Bool { loss != nil }
    /// フォルダを選んでから、まだ1枚も届いていない。macOS の保存先と違うフォルダだと、ずっと届かない（macOS の設定は読めないので、届くまで知らせておく）
    private(set) var awaitsFirstShot: Bool
    /// フォルダが変わった（選び直した・開けなくなった）
    @ObservationIgnored var onChange: (() -> Void)?
    /// 選んだフォルダの許可を覚えられなかった
    @ObservationIgnored var onAdoptFailed: (() -> Void)?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let makeBookmark: (URL) throws -> Data
    @ObservationIgnored private let resolveBookmark: (Data) throws -> (url: URL, isStale: Bool)
    @ObservationIgnored private let isReadable: (URL) -> Bool
    @ObservationIgnored private let canList: (URL) -> Bool
    @ObservationIgnored private let disconnectedVolume: (Data) -> String?
    /// 開けたのに、一覧を読めなかった。読めるようになるまで、開けたとはみなさない（知らせが、確かめるたびに消えて出直すのを防ぐ）
    @ObservationIgnored private var couldNotList = false
    /// startAccessing を呼んで、まだ止めていないフォルダ
    @ObservationIgnored private var accessing: URL?

    init(
        defaults: UserDefaults = .standard,
        makeBookmark: @escaping (URL) throws -> Data = {
            try $0.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
        },
        resolveBookmark: @escaping (Data) throws -> (url: URL, isStale: Bool) = {
            var isStale = false
            // 取り出したディスクを、確かめるたびに勝手につなぎ直さない
            let url = try URL(resolvingBookmarkData: $0, options: [.withSecurityScope, .withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &isStale)
            return (url, isStale)
        },
        isReadable: @escaping (URL) -> Bool = { FileManager.default.isReadableFile(atPath: $0.path(percentEncoded: false)) },
        canList: @escaping (URL) -> Bool = { if case .found = ScreenshotFolder.recent(in: $0, limit: 1) { true } else { false } },
        disconnectedVolume: @escaping (Data) -> String? = FolderAccess.disconnectedVolume
    ) {
        self.defaults = defaults
        self.makeBookmark = makeBookmark
        self.resolveBookmark = resolveBookmark
        self.isReadable = isReadable
        self.canList = canList
        self.disconnectedVolume = disconnectedVolume
        awaitsFirstShot = defaults.bool(forKey: Self.awaitingKey)
    }

    /// 一度でもフォルダを選んだ
    var hasChosen: Bool { defaults.data(forKey: Self.bookmarkKey) != nil }

    var folderName: String? { folder.map { FileManager.default.displayName(atPath: $0.path(percentEncoded: false)) } }

    /// macOS の既定の保存先を選んでいる
    var isDesktop: Bool { folder != nil && folder?.resolvingSymlinksInPath().path == Self.desktop?.resolvingSymlinksInPath().path }

    /// 覚えている許可でフォルダを開き直す（起動したとき・フォルダが動いたとき）。動いたフォルダは、動いた先で開く
    func restore() {
        guard let data = defaults.data(forKey: Self.bookmarkKey) else {
            update(folder: nil, loss: nil)
            return
        }
        do {
            let resolved = try resolveBookmark(data)
            begin(resolved.url)
            let folder = Self.target(of: resolved.url)
            // ゴミ箱に入れたフォルダも、動いた先として開けてしまう
            guard !Self.isInTrash(folder), isReadable(folder), !couldNotList || canList(folder) else {
                lose("unreadable")
                return
            }
            couldNotList = false
            if resolved.isStale {
                do { defaults.set(try makeBookmark(resolved.url), forKey: Self.bookmarkKey) } catch {
                    Log.app.error("許可を覚え直せない \(Log.code(error), privacy: .public)")
                }
            }
            update(folder: folder, loss: nil)
        } catch {
            lose(Log.code(error))
        }
    }

    /// 利用者が選んだフォルダを使い、許可を覚える。リンクなら、指す先を使う（リンクのままでは一覧を読めない）。覚えられなければ false（前のフォルダのまま）
    @discardableResult
    func adopt(_ url: URL) -> Bool {
        do {
            defaults.set(try makeBookmark(url), forKey: Self.bookmarkKey)
        } catch {
            Log.app.error("許可を覚えられない \(Log.code(error), privacy: .public)")
            return false
        }
        begin(url)
        couldNotList = false
        let target = Self.target(of: url)
        if target != folder { setAwaiting(true) }
        update(folder: target, loss: nil)
        return true
    }

    /// 撮ったものが届いた
    func shotArrived() { setAwaiting(false) }

    private func setAwaiting(_ isAwaiting: Bool) {
        guard awaitsFirstShot != isAwaiting else { return }
        awaitsFirstShot = isAwaiting
        defaults.set(isAwaiting, forKey: Self.awaitingKey)
    }

    /// フォルダを読めなかった
    func markLost() {
        couldNotList = true
        lose("listing failed")
    }

    /// 開けているはずのフォルダを読めなかった: 許可から開き直し、同じ場所のままなら、開けないとみなす
    func recheck() {
        let before = folder
        restore()
        if folder != nil, folder == before { markLost() }
    }

    /// フォルダを選ぶ画面を出す。初めは start、無ければ今のフォルダ、それも無ければデスクトップ（macOS の既定の保存先）を開く
    func choose(startingAt start: URL? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = start ?? folder ?? Self.desktop
        panel.message = tr("macOS の保存先（⇧⌘5 →「オプション」）と同じフォルダを選んでください。通常はデスクトップです。")
        panel.prompt = tr("このフォルダを使う")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if !adopt(url) { onAdoptFailed?() }
    }

    /// 本当のデスクトップ（サンドボックスの中の「ホーム」は、アプリのコンテナを指す）
    static var desktop: URL? {
        guard let entry = getpwuid(getuid()), let home = entry.pointee.pw_dir else { return nil }
        return URL(filePath: String(cString: home), directoryHint: .isDirectory).appending(path: "Desktop", directoryHint: .isDirectory)
    }

    private func begin(_ url: URL) {
        accessing?.stopAccessingSecurityScopedResource()
        accessing = url.startAccessingSecurityScopedResource() ? url : nil
    }

    private func lose(_ reason: String) {
        let loss = defaults.data(forKey: Self.bookmarkKey).flatMap(disconnectedVolume).map(Loss.disconnected) ?? .moved
        if loss != self.loss { Log.app.error("フォルダを開けない \(reason, privacy: .public)") }
        update(folder: nil, loss: loss)
    }

    private func update(folder: URL?, loss: Loss?) {
        guard folder != self.folder || loss != self.loss else { return }
        self.folder = folder
        self.loss = loss
        if folder != nil { Log.app.notice("フォルダを開いた") }
        onChange?()
    }

    /// リンクの指す先。書き方をそろえ、同じフォルダを別のものとみなさないようにする（終わりの / の有無が、macOS の版で変わる）
    private static func target(of folder: URL) -> URL {
        URL(filePath: folder.resolvingSymlinksInPath().path(percentEncoded: false), directoryHint: .isDirectory)
    }

    private static func isInTrash(_ url: URL) -> Bool { url.pathComponents.contains { $0 == ".Trash" || $0 == ".Trashes" } }

    /// フォルダのあるディスクがつながっていなければ、その名前（許可に書いてあるものを読む。つなぎには行かない）
    nonisolated static func disconnectedVolume(_ bookmark: Data) -> String? {
        guard let values = URL.resourceValues(forKeys: [.volumeURLKey, .volumeNameKey], fromBookmarkData: bookmark),
              let volume = values.volume, volume.path(percentEncoded: false) != "/",
              !FileManager.default.fileExists(atPath: volume.path(percentEncoded: false)) else { return nil }
        return values.volumeName ?? volume.lastPathComponent
    }
}
