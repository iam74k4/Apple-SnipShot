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
    /// 動画はファイルの場所だけ（チャットやメールの入力欄では添付になる）
    static func write(_ item: ScreenshotItem, to pasteboard: NSPasteboard) -> Bool {
        let entry = NSPasteboardItem()
        entry.setString(item.url.absoluteString, forType: .fileURL)
        let ext = item.url.pathExtension.lowercased()
        if item.isVideo {
            guard FileManager.default.isReadableFile(atPath: item.url.path(percentEncoded: false)) else { return false }
        } else if ext == "png", let data = try? Data(contentsOf: item.url) {
            entry.setData(data, forType: .png)
        } else if ext == "tif" || ext == "tiff", let data = try? Data(contentsOf: item.url) {
            entry.setData(data, forType: .tiff)
        } else if let tiff = NSImage(contentsOf: item.url)?.tiffRepresentation {
            entry.setData(tiff, forType: .tiff)
        } else {
            return false
        }
        pasteboard.clearContents()
        return pasteboard.writeObjects([entry])
    }
}
