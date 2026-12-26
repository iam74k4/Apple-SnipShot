import AppKit
import ImageIO
import QuickLookThumbnailing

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

    static func thumbnail(of item: ScreenshotItem) async -> ThumbnailBox {
        if item.isVideo { return await videoThumbnail(of: item.url) }
        return await Task.detached(priority: .userInitiated) { ThumbnailBox(image: imageThumbnail(of: item.url)) }.value
    }

    static func imageThumbnail(of url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// 動画の最初の場面（QuickLook。macOS が作る）
    private static func videoThumbnail(of url: URL) async -> ThumbnailBox {
        let request = QLThumbnailGenerator.Request(fileAt: url, size: ShelfLayout.thumbnailSize, scale: 2, representationTypes: .thumbnail)
        let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        return ThumbnailBox(image: representation?.cgImage)
    }

    /// 画像とファイルの場所を、1つの項目として書く。チャットやメールの入力欄では画像として、Finder ではファイルとして貼り付く。
    /// 画像は元のデータをそのまま渡す。PNG と TIFF 以外は、受け取れないアプリのために、求められたときだけ TIFF に直して渡す。
    /// 動画はファイルの場所だけ（チャットやメールの入力欄では添付になる）
    static func write(_ item: ScreenshotItem, to pasteboard: NSPasteboard) -> Bool {
        let entry = NSPasteboardItem()
        entry.setString(item.url.absoluteString, forType: .fileURL)
        if item.isVideo {
            guard FileManager.default.isReadableFile(atPath: item.url.path(percentEncoded: false)) else { return false }
        } else {
            guard let data = try? Data(contentsOf: item.url), let source = CGImageSourceCreateWithData(data as CFData, nil),
                  CGImageSourceGetCount(source) > 0, let type = CGImageSourceGetType(source) else { return false }
            let original = NSPasteboard.PasteboardType(type as String)
            entry.setData(data, forType: original)
            if original != .png, original != .tiff { entry.setDataProvider(TIFFProvider(data: data), forTypes: [.tiff]) }
        }
        pasteboard.clearContents()
        return pasteboard.writeObjects([entry])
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
