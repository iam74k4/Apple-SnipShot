import AppKit
import SwiftUI

/// ファイルを、ほかのアプリへ引っ張る。SwiftUI の onDrag は1つしか渡せず、クリックとも両立しない（ClickOrDragArea）
@MainActor
final class FileDrag: NSObject, NSDraggingSource {
    typealias File = (item: ScreenshotItem, image: NSImage?)

    /// 引っ張っている間に束の見た目が変わっても、消えないように持っておく
    private static let source = FileDrag()
    static let imageSize = CGSize(width: 120, height: 75)

    /// 1枚だけ。絵は、置いてあった所（view の中の frame）から動かす。コピーと同じく、画像の中身も渡す
    static func begin(_ file: File, at frame: CGRect, radius: CGFloat, from view: NSView, event: NSEvent) {
        start([(ShotFiles.entry(for: file.item) ?? file.item.url as NSURL, file)], frame: frame, radius: radius, from: view, event: event)
    }

    /// files の順に渡る。絵は重ねて見せ、枚数の印は macOS が付ける
    static func begin(_ files: [File], from view: NSView, event: NSEvent) {
        let point = view.convert(event.locationInWindow, from: nil)
        let frame = CGRect(x: point.x - imageSize.width / 2, y: point.y - imageSize.height / 2, width: imageSize.width, height: imageSize.height)
        start(files.map { ($0.item.url as NSURL, $0) }, frame: frame, radius: 7, from: view, event: event)?.draggingFormation = .stack
    }

    @discardableResult
    private static func start(_ files: [(writer: NSPasteboardWriting, file: File)], frame: CGRect, radius: CGFloat, from view: NSView, event: NSEvent) -> NSDraggingSession? {
        let dragged = files.map { writer, file in
            let dragged = NSDraggingItem(pasteboardWriter: writer)
            let renderer = ImageRenderer(content: ShotThumbnail(image: file.image, isVideo: file.item.isVideo, size: frame.size, radius: radius))
            renderer.scale = view.window?.backingScaleFactor ?? 2
            dragged.setDraggingFrame(frame, contents: renderer.nsImage)
            return dragged
        }
        return dragged.isEmpty ? nil : view.beginDraggingSession(with: dragged, event: event, source: source)
    }

    /// いつも写しを渡す（Finder に落としても、元のファイルは保存先に残る）
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}
