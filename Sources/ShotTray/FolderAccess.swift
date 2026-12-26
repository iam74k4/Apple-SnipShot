import AppKit
import Observation

/// スクリーンショットの保存先を読む許可。
/// サンドボックスの中からは、利用者が選んだフォルダしか読めない。選んだフォルダの許可（ブックマーク）を覚えておき、次の起動でも使う
@MainActor
@Observable
final class FolderAccess {
    static let bookmarkKey = "folderBookmark"

    /// 読めるフォルダ。まだ選んでいない・読めなくなったときは nil
    private(set) var folder: URL?
    /// 前に選んだフォルダを、開けなくなった
    private(set) var isLost = false
    /// フォルダが変わった（選び直した・開けなくなった）
    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let makeBookmark: (URL) throws -> Data
    @ObservationIgnored private let resolveBookmark: (Data) throws -> (url: URL, isStale: Bool)
    @ObservationIgnored private let isReadable: (URL) -> Bool
    /// startAccessing を呼んで、まだ止めていないフォルダ
    @ObservationIgnored private var accessing: URL?

    init(
        defaults: UserDefaults = .standard,
        makeBookmark: @escaping (URL) throws -> Data = {
            try $0.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
        },
        resolveBookmark: @escaping (Data) throws -> (url: URL, isStale: Bool) = {
            var isStale = false
            let url = try URL(resolvingBookmarkData: $0, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &isStale)
            return (url, isStale)
        },
        isReadable: @escaping (URL) -> Bool = { FileManager.default.isReadableFile(atPath: $0.path(percentEncoded: false)) }
    ) {
        self.defaults = defaults
        self.makeBookmark = makeBookmark
        self.resolveBookmark = resolveBookmark
        self.isReadable = isReadable
    }

    /// 一度でもフォルダを選んだ
    var hasChosen: Bool { defaults.data(forKey: Self.bookmarkKey) != nil }

    var folderName: String? { folder.map { FileManager.default.displayName(atPath: $0.path(percentEncoded: false)) } }

    /// macOS の既定の保存先を選んでいる
    var isDesktop: Bool { folder != nil && folder?.standardizedFileURL.path == Self.desktop?.standardizedFileURL.path }

    /// 覚えている許可でフォルダを開き直す（起動したとき・フォルダが動いたとき）。動いたフォルダは、動いた先で開く
    func restore() {
        guard let data = defaults.data(forKey: Self.bookmarkKey) else {
            update(folder: nil, isLost: false)
            return
        }
        guard let resolved = try? resolveBookmark(data) else {
            update(folder: nil, isLost: true)
            return
        }
        begin(resolved.url)
        guard isReadable(resolved.url) else {
            update(folder: nil, isLost: true)
            return
        }
        if resolved.isStale, let fresh = try? makeBookmark(resolved.url) {
            defaults.set(fresh, forKey: Self.bookmarkKey)
        }
        update(folder: resolved.url, isLost: false)
    }

    /// 利用者が選んだフォルダを使い、許可を覚える。覚えられなければ false（前のフォルダのまま）
    @discardableResult
    func adopt(_ url: URL) -> Bool {
        guard let data = try? makeBookmark(url) else { return false }
        defaults.set(data, forKey: Self.bookmarkKey)
        begin(url)
        update(folder: url, isLost: false)
        return true
    }

    /// フォルダを読めなかった
    func markLost() {
        update(folder: nil, isLost: true)
    }

    /// フォルダを選ぶ画面を出す。初めは start、無ければ今のフォルダ、それも無ければデスクトップ（macOS の既定の保存先）を開く
    func choose(startingAt start: URL? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = start ?? folder ?? Self.desktop
        panel.message = tr("スクリーンショットの保存先を選んでください。変えていなければデスクトップです。")
        panel.prompt = tr("このフォルダを使う")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        adopt(url)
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

    private func update(folder: URL?, isLost: Bool) {
        guard folder != self.folder || isLost != self.isLost else { return }
        self.folder = folder
        self.isLost = isLost
        onChange?()
    }
}
