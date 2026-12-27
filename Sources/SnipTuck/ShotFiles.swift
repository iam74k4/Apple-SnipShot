import AppKit
import ImageIO
import QuickLookThumbnailing
import UniformTypeIdentifiers

/// 裏で読んだサムネイルをメインスレッドへ渡す箱（CGImage は読んだ後に変えない）
struct ThumbnailBox: @unchecked Sendable {
    let image: CGImage?
}

/// スクリーンショットのファイルを扱う（小さく読む・クリップボードに入れる）
enum ShotFiles {
    /// サムネイルの長い辺の画素数（Retina で 184pt を描ける大きさ）
    static let thumbnailPixels = 420

    /// 中身が変わった時刻
    static func modified(_ url: URL) -> Date? {
        var url = url
        url.removeAllCachedResourceValues()
        return try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    /// 長い辺が pixels までの絵（元より大きくはしない）
    static func thumbnail(of item: ScreenshotItem, pixels: Int = thumbnailPixels) async -> ThumbnailBox {
        if item.isVideo { return await videoThumbnail(of: item.url, pixels: pixels) }
        return await Task.detached(priority: .userInitiated) { ThumbnailBox(image: imageThumbnail(of: item.url, pixels: pixels)) }.value
    }

    static func imageThumbnail(of url: URL, pixels: Int = thumbnailPixels) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// 動画の最初の場面（QuickLook。macOS が作る）
    private static func videoThumbnail(of url: URL, pixels: Int) async -> ThumbnailBox {
        let side = CGFloat(pixels) / 2
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side), scale: 2, representationTypes: .thumbnail)
        let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        return ThumbnailBox(image: representation?.cgImage)
    }

    /// なぞって撮った画像を、macOS のスクショと同じ印を付けて保存する。名前が重なれば、番号を足す。
    /// 書き終えてから見える名前にする（書きかけのものを、トレイが読まないように）
    static func save(_ image: CGImage, scale: CGFloat, as name: String, in folder: URL) throws -> URL {
        let hidden = folder.appending(path: ".\(UUID().uuidString).png", directoryHint: .notDirectory)
        defer { try? FileManager.default.removeItem(at: hidden) }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        // ほかのアプリで開いたときに、画面で見たのと同じ大きさになる
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        try (data as Data).write(to: hidden)
        ScreenshotFolder.addScreenCaptureMark(to: hidden)
        for number in 1... {
            let url = folder.appending(path: number == 1 ? "\(name).png" : "\(name) \(number).png", directoryHint: .notDirectory)
            do {
                try FileManager.default.moveItem(at: hidden, to: url)
                return url
            } catch CocoaError.fileWriteFileExists {
                continue
            }
        }
        throw CocoaError(.fileWriteUnknown)
    }

    /// 「スクリーンショット 2026-12-27 19.15.34」。macOS が付ける名前にそろえる
    static func name(at date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return tr("スクリーンショット %@", formatter.string(from: date))
    }

    /// 画像とファイルの場所を、1枚につき1つの項目として書く。チャットやメールの入力欄では画像として、Finder ではファイルとして貼り付く。
    /// 1枚でも読めなければ、何も書かない（足りないまま貼り付けて、気づかないことがないように）
    static func write(_ items: [ScreenshotItem], to pasteboard: NSPasteboard) -> Bool {
        let entries = items.compactMap(entry)
        guard !entries.isEmpty, entries.count == items.count else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects(entries)
    }

    /// 画像は元のデータをそのまま渡す。PNG と TIFF 以外は、受け取れないアプリのために、求められたときだけ TIFF に直して渡す。
    /// 動画はファイルの場所だけ（チャットやメールの入力欄では添付になる）
    private static func entry(for item: ScreenshotItem) -> NSPasteboardItem? {
        let entry = NSPasteboardItem()
        entry.setString(item.url.absoluteString, forType: .fileURL)
        if item.isVideo {
            guard FileManager.default.isReadableFile(atPath: item.url.path(percentEncoded: false)) else { return nil }
        } else {
            guard let data = try? Data(contentsOf: item.url), let source = CGImageSourceCreateWithData(data as CFData, nil),
                  CGImageSourceGetCount(source) > 0, let type = CGImageSourceGetType(source) else { return nil }
            let original = NSPasteboard.PasteboardType(type as String)
            entry.setData(data, forType: original)
            if original != .png, original != .tiff { entry.setDataProvider(TIFFProvider(data: data), forTypes: [.tiff]) }
        }
        return entry
    }
}

/// 貼り付ける側が求めたときに、TIFF を作る（大きな写真の形式を前もって直すと、コピーが遅くなるため）。
/// 読み終えたデータを持つので、コピーした後にファイルを消しても貼り付けられる
final class TIFFProvider: NSObject, NSPasteboardItemDataProvider {
    private let data: Data

    init(data: Data) { self.data = data }

    func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
        guard type == .tiff, let tiff = NSImage(data: data)?.tiffRepresentation else { return }
        item.setData(tiff, forType: .tiff)
    }
}
