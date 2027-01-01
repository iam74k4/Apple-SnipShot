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
        let hidden = hiddenPlace(in: folder)
        defer { try? FileManager.default.removeItem(at: hidden) }
        try write(image, scale: scale, to: hidden)
        return try show(hidden, as: name, in: folder)
    }

    private static func hiddenPlace(in folder: URL) -> URL { folder.appending(path: ".\(UUID().uuidString).png", directoryHint: .notDirectory) }

    private static func write(_ image: CGImage, scale: CGFloat, to hidden: URL) throws {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        // ほかのアプリで開いたときに、画面で見たのと同じ大きさになる
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        try (data as Data).write(to: hidden)
        ScreenshotFolder.addScreenCaptureMark(to: hidden)
    }

    /// 書き終えたものに、空いている名前を付ける
    private static func show(_ hidden: URL, as name: String, in folder: URL) throws -> URL {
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

    // MARK: マスク

    /// 元の大きさの画像と、1pt に並ぶ画素の数
    struct Picture: @unchecked Sendable {
        let image: CGImage
        let scale: CGFloat
    }

    static func picture(at url: URL) -> Picture? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        return Picture(image: image, scale: max(((properties?[kCGImagePropertyDPIWidth] as? Double ?? 72) / 72).rounded(), 1))
    }

    /// marks（画素。左上から数える）を黒く塗りつぶした画像。下の絵は残らない
    static func masked(_ image: CGImage, _ marks: [CGRect]) -> CGImage? {
        let space = image.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput && !CGColorSpaceUsesITUR_2100TF($0) && !CGColorSpaceUsesExtendedRange($0) ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.displayP3)
        guard let space, let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        // 端の画素が混ざって、下の色が残らないように、画素の境目にそろえる
        context.setShouldAntialias(false)
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        for mark in marks.map(\.integral) { context.fill(CGRect(x: mark.minX, y: CGFloat(image.height) - mark.maxY, width: mark.width, height: mark.height)) }
        return context.makeImage()
    }

    private static func maskedName(of original: URL) -> String { tr("%@ マスク", original.deletingPathExtension().lastPathComponent) }

    /// 塗った写しがあるものの、元のほうを外す（メニューから、塗る前のほうを間違えてコピーしないように）。トレイでも、元と入れ替えてある
    static func withoutMaskedOriginals(_ items: [ScreenshotItem]) -> [ScreenshotItem] {
        let names = Set(items.map { $0.url.deletingPathExtension().lastPathComponent })
        return items.filter { !names.contains(maskedName(of: $0.url)) }
    }

    /// 隠した写しを、元のファイルの隣に保存する。元のファイルは変えない。
    /// old は、前に隠した写し（直したら、同じ名前のまま入れ替える）
    static func saveMasked(_ picture: Picture, _ marks: [CGRect], of original: URL, replacing old: URL?) throws -> URL {
        guard let image = masked(picture.image, marks) else { throw CocoaError(.fileWriteUnknown) }
        let folder = original.deletingLastPathComponent(), hidden = hiddenPlace(in: folder)
        defer { try? FileManager.default.removeItem(at: hidden) }
        try write(image, scale: picture.scale, to: hidden)
        // 撮った時刻の順に並ぶように、元の時刻にそろえる
        if let created = ScreenshotFolder.item(at: original)?.created { try? FileManager.default.setAttributes([.creationDate: created], ofItemAtPath: hidden.path(percentEncoded: false)) }
        guard let old else { return try show(hidden, as: maskedName(of: original), in: folder) }
        guard rename(hidden.path(percentEncoded: false), old.path(percentEncoded: false)) == 0 else { throw CocoaError(.fileWriteUnknown) }
        return old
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
