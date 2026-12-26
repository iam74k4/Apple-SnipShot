import Darwin
import Foundation

/// 見つけたスクリーンショット（か画面の収録）1つ
struct ScreenshotItem: Equatable, Sendable, Identifiable {
    var url: URL
    /// 撮った時刻（ファイルを作った時刻。読めなければ変更した時刻）
    var date: Date

    var id: URL { url }

    /// 画面の収録（動画）
    var isVideo: Bool { ScreenshotFolder.videoExtensions.contains(url.pathExtension.lowercased()) }
}

/// 探した結果
enum ScreenshotListing: Equatable, Sendable {
    /// 新しい順（空なら、フォルダにスクリーンショットが無い）
    case found([ScreenshotItem])
    /// フォルダを読めない（許可が無い・消えた・名前が変わった）
    case unreadable
}

/// 選んだフォルダから、スクリーンショットを探す。ファイルの一覧と印を読むだけで、中身は読まない
enum ScreenshotFolder {
    /// macOS が撮ったスクリーンショットと収録に付ける印（拡張属性。Spotlight の kMDItemIsScreenCapture）
    static let screenCaptureAttribute = "com.apple.metadata:kMDItemIsScreenCapture"
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "bmp"]
    static let videoExtensions: Set<String> = ["mov", "mp4", "m4v"]
    /// 印が無いファイルを見分ける、ファイル名の頭（macOS の言語で変わる）。
    /// サンドボックスの中からは macOS の設定（com.apple.screencapture の name）を読めないので、変えた名前は印で見分ける
    static let namePrefixes = ["Screenshot", "Screen Shot", "スクリーンショット", "Screen Recording", "画面収録"]

    /// 新しい順に limit 個まで。スクリーンショットとみなすのは、画像（か動画）の拡張子で、macOS の印があるか、
    /// 名前が namePrefixes で始まるもの。隠しファイル（書き終わっていない一時ファイルも）は外す
    static func recent(
        in folder: URL,
        limit: Int,
        includesVideos: Bool = true,
        fileManager: FileManager = .default,
        isScreenCapture: (URL) -> Bool = hasScreenCaptureMark
    ) -> ScreenshotListing {
        let keys: [URLResourceKey] = [.isRegularFileKey, .creationDateKey, .contentModificationDateKey]
        guard let contents = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            return .unreadable
        }
        var items: [ScreenshotItem] = []
        for url in contents {
            let ext = url.pathExtension.lowercased()
            guard imageExtensions.contains(ext) || (includesVideos && videoExtensions.contains(ext)) else { continue }
            let values = try? url.resourceValues(forKeys: Set(keys))
            guard values?.isRegularFile ?? false else { continue }
            let name = url.lastPathComponent
            guard isScreenCapture(url) || namePrefixes.contains(where: { name.hasPrefix($0) }) else { continue }
            items.append(ScreenshotItem(url: url, date: values?.creationDate ?? values?.contentModificationDate ?? .distantPast))
        }
        items.sort { $0.date != $1.date ? $0.date > $1.date : $0.url.lastPathComponent > $1.url.lastPathComponent }
        return .found(Array(items.prefix(max(limit, 0))))
    }

    /// macOS のスクリーンショットの印があるか（拡張属性を見るだけ）
    static func hasScreenCaptureMark(_ url: URL) -> Bool {
        url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return false }
            return getxattr(path, screenCaptureAttribute, nil, 0, 0, XATTR_NOFOLLOW) >= 0
        }
    }
}

/// 新しく撮ったものを見分ける。見張り始めたときにフォルダにあったものと、
/// 見張り始めるより前に作られたもの（名前を変えた古いスクリーンショットなど）は、新しいとみなさない
struct ScreenshotArrivals: Sendable {
    /// 見張り始めた時刻
    let since: Date
    /// もう見たもの
    private(set) var known: Set<URL>
    /// 作った時刻のずれ（ファイルの時刻は丸められることがある）
    static let tolerance: TimeInterval = 2

    init(existing: [ScreenshotItem], since: Date) {
        self.since = since
        known = Set(existing.map(\.url))
    }

    /// 今の一覧から新しく増えたものを古い順に返し、見たものとして覚える
    mutating func take(from items: [ScreenshotItem]) -> [ScreenshotItem] {
        var arrived: [ScreenshotItem] = []
        for item in items where !known.contains(item.url) {
            known.insert(item.url)
            guard item.date >= since.addingTimeInterval(-Self.tolerance) else { continue }
            arrived.append(item)
        }
        return arrived.sorted { $0.date != $1.date ? $0.date < $1.date : $0.url.lastPathComponent < $1.url.lastPathComponent }
    }
}

/// 「たった今」「3分前」「12分前 · 収録」
enum ScreenshotLabel {
    static func text(for item: ScreenshotItem, now: Date) -> String {
        item.isVideo ? tr("%@ · 収録", age(of: item.date, now: now)) : age(of: item.date, now: now)
    }

    static func age(of date: Date, now: Date, locale: Locale = translationLocale) -> String {
        guard now.timeIntervalSince(date) >= 60 else { return tr("たった今") }
        let formatter = RelativeDateTimeFormatter()
        // 画面の文言と同じ言語にそろえる（日本語でも英語でもない Mac では、文言が英語になる）
        formatter.locale = locale
        formatter.unitsStyle = .short
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
