import Darwin
import Foundation

/// 見つけたスクリーンショット（か画面収録）1つ
struct ScreenshotItem: Equatable, Sendable, Identifiable {
    var url: URL
    /// 画面に見せる時刻と並び順。スクリーンショットは作った時刻、収録は撮り終えた時刻
    var date: Date
    /// ファイルを作った時刻。名前を変えても、上書き保存しても変わらない
    var created: Date
    /// ファイルの番号（同じディスクの中で1つずつ違う）。名前を変えても変わらない
    var number: UInt64?

    init(url: URL, date: Date, created: Date? = nil, number: UInt64? = nil) {
        (self.url, self.date, self.created, self.number) = (url, date, created ?? date, number)
    }

    var id: URL { url }

    /// 画面収録（動画）
    var isVideo: Bool { ScreenshotFolder.isVideo(url) }

    /// 名前だけが変わった、同じファイル
    func isRenamed(from old: ScreenshotItem) -> Bool {
        url != old.url && number != nil && number == old.number && created == old.created
    }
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
    /// macOS が撮ったものに付ける印（拡張属性）。スクリーンショット・画面収録・両方に共通のもの。どれか1つがあればよい
    static let marks = ["kMDItemIsScreenCapture", "kMDItemIsScreenRecording", "kMDItemScreenCaptureType"].map { "com.apple.metadata:" + $0 }
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "bmp"]
    static let videoExtensions: Set<String> = ["mov", "mp4", "m4v"]
    /// 印が無いファイルを見分ける、ファイル名の頭（macOS の言語で変わる）。
    /// サンドボックスの中からは macOS の設定（com.apple.screencapture の name）を読めないので、変えた名前は印で見分ける
    static let namePrefixes = ["Screenshot", "Screen Shot", "スクリーンショット", "Screen Recording", "画面収録"]

    /// 新しい順に limit 個まで。スクリーンショットとみなすのは、画像（か動画）の拡張子で、macOS の印があるか、
    /// 名前が namePrefixes で始まるもの。隠しファイル（書き終わっていない一時ファイルも）は外す
    static func recent(in folder: URL, limit: Int = .max, includesVideos: Bool = true) -> ScreenshotListing {
        guard let contents = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]) else {
            return .unreadable
        }
        var items = contents.compactMap { url -> ScreenshotItem? in
            guard isPicture(url) || (includesVideos && isVideo(url)) else { return nil }
            // 印はファイルを1つずつ開いて見るので、名前で分かるものは見ない
            let name = url.lastPathComponent
            guard namePrefixes.contains(where: { name.hasPrefix($0) }) || hasScreenCaptureMark(url) else { return nil }
            // 時刻と番号は、一覧と一緒に取った値を使う。1つずつ調べ直すと、その間に名前が変わったものを見失い、消えたとみなしてしまう。
            // 場所は、渡されたフォルダから作る。/tmp の一覧は /private/tmp になり、覚えた名前から作った場所と合わなくなる
            guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
            return item(at: folder.appending(path: name, directoryHint: .notDirectory), values: values)
        }
        items.sort { $0.date != $1.date ? $0.date > $1.date : $0.url.lastPathComponent > $1.url.lastPathComponent }
        return .found(Array(items.prefix(max(limit, 0))))
    }

    private static let keys: Set<URLResourceKey> = [.isRegularFileKey, .creationDateKey, .contentModificationDateKey, .fileIdentifierKey]

    /// 1つのファイルの、時刻と番号。ファイルが無ければ nil
    static func item(at url: URL) -> ScreenshotItem? {
        var url = url
        url.removeAllCachedResourceValues()
        return (try? url.resourceValues(forKeys: keys)).flatMap { item(at: url, values: $0) }
    }

    private static func item(at url: URL, values: URLResourceValues) -> ScreenshotItem? {
        guard values.isRegularFile ?? false else { return nil }
        let created = values.creationDate ?? values.contentModificationDate ?? .distantPast
        // 収録のファイルは撮り始めに作られる。長く撮ったものが「10分前」と出ないように、書き終えた時刻を使う
        let date = isVideo(url) ? max(created, values.contentModificationDate ?? created) : created
        return ScreenshotItem(url: url, date: date, created: created, number: values.fileIdentifier)
    }

    static func isPicture(_ url: URL) -> Bool { imageExtensions.contains(url.pathExtension.lowercased()) }
    static func isVideo(_ url: URL) -> Bool { videoExtensions.contains(url.pathExtension.lowercased()) }

    /// macOS が撮ったものの印があるか（拡張属性を見るだけ）
    static func hasScreenCaptureMark(_ url: URL) -> Bool {
        url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return false }
            return marks.contains { getxattr(path, $0, nil, 0, 0, XATTR_NOFOLLOW) >= 0 }
        }
    }
}

extension ScreenshotFolder {
    /// なぞって撮ったものにも、macOS と同じ印を付ける（後で名前を変えても、スクショと見分けられる）。付けられなくても、名前で見分けられる
    static func addScreenCaptureMark(to url: URL) {
        guard let mark = marks.first, let value = try? PropertyListSerialization.data(fromPropertyList: true, format: .binary, options: 0) else { return }
        url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return }
            _ = value.withUnsafeBytes { setxattr(path, mark, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW) }
        }
    }
}

/// 新しく撮ったものを見分ける。見張り始めたときにフォルダにあったものと、
/// 見張り始めるより前に作られたもの（名前を変えた古いスクリーンショットなど）は、新しいとみなさない。
/// 一度見たものは、名前を変えても上書き保存しても、もう新しいとはみなさない（トレイから外したものが戻らないように）。
/// 別のファイルで置き換えて保存するアプリでは作った時刻も変わるが、macOS の印が消えるので、撮り直しと見分けられる
struct ScreenshotArrivals: Sendable {
    /// 見張り始めた時刻
    private(set) var since: Date
    /// もう見たもの。作った時刻と、場所か番号のどちらかが同じなら、同じものとみなす。
    /// 同じ名前で撮り直したものは、作った時刻が違うので新しい。一覧から消えたものも覚えておく
    private var seen: Set<Trace> = []
    /// 見たことのある場所
    private var places: Set<URL> = []
    private let isScreenCapture: @Sendable (URL) -> Bool
    /// 作った時刻のずれ（ファイルの時刻は丸められることがある）
    static let tolerance: TimeInterval = 2

    private enum Trace: Hashable {
        case place(URL, Date)
        case number(UInt64, Date)
    }

    init(existing: [ScreenshotItem], since: Date, isScreenCapture: @escaping @Sendable (URL) -> Bool = { ScreenshotFolder.hasScreenCaptureMark($0) }) {
        self.since = since
        self.isScreenCapture = isScreenCapture
        for item in existing { remember(item) }
    }

    func hasSeen(_ item: ScreenshotItem) -> Bool {
        seen.contains(.place(item.url, item.created))
            || item.number.map { seen.contains(.number($0, item.created)) } ?? false
            || places.contains(item.url) && !isScreenCapture(item.url)
    }

    mutating func remember(_ item: ScreenshotItem) {
        places.insert(item.url)
        seen.insert(.place(item.url, item.created))
        if let number = item.number { seen.insert(.number(number, item.created)) }
    }

    /// 今の一覧から新しく増えたものを古い順に返し、見たものとして覚える
    mutating func take(from items: [ScreenshotItem]) -> [ScreenshotItem] {
        var arrived: [ScreenshotItem] = []
        for item in items {
            let isNew = !hasSeen(item)
            remember(item)
            guard isNew, item.date >= since.addingTimeInterval(-Self.tolerance) else { continue }
            arrived.append(item)
        }
        return arrived.sorted { $0.date != $1.date ? $0.date < $1.date : $0.url.lastPathComponent < $1.url.lastPathComponent }
    }

    /// フォルダが動いた。もう見たものの、動いた先の場所も覚える。まだ見ていないものは、次の take で新しいものとして返る
    func moved(to items: [ScreenshotItem]) -> ScreenshotArrivals {
        var moved = self
        for item in items where hasSeen(item) { moved.remember(item) }
        return moved
    }

    /// Mac の時計が戻された。戻した後に撮ったものも、新しいとみなせるようにする
    mutating func clockChanged(to now: Date) { since = min(since, now) }
}

/// 「たった今」「3分前」「12分前 · 収録」
enum ScreenshotLabel {
    static func text(for item: ScreenshotItem, now: Date) -> String {
        item.isVideo ? tr("%@ · 収録", age(of: item.date, now: now)) : age(of: item.date, now: now)
    }

    /// 読み上げ（「3分前のスクリーンショットをコピー」）
    static func spoken(for item: ScreenshotItem, now: Date) -> String {
        let age = age(of: item.date, now: now)
        return item.isVideo ? tr("%@の画面収録をコピー", age) : tr("%@のスクリーンショットをコピー", age)
    }

    static func age(of date: Date, now: Date, locale: Locale = translationLocale) -> String {
        let seconds = now.timeIntervalSince(date)
        guard seconds >= 60 else { return tr("たった今") }
        // 画面の文言と同じ言語にそろえる（日本語でも英語でもない Mac では、文言が英語になる）
        guard seconds < 7 * 24 * 60 * 60 else {
            return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale))
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        formatter.dateTimeStyle = .named
        formatter.formattingContext = .beginningOfSentence
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
