import AppKit
import SwiftUI

/// 何枚かをまとめて渡すところ（束・「○枚まとめて」）。押すと action、引っ張ると begin。
/// SwiftUI の onDrag は1つしか渡せないので、AppKit で受ける
struct DragAllArea: NSViewRepresentable {
    let help: String
    let action: () -> Void
    let begin: (NSView, NSEvent) -> Void

    func makeNSView(context: Context) -> DragAllView { DragAllView() }

    func updateNSView(_ view: DragAllView, context: Context) {
        view.toolTip = help.isEmpty ? nil : help
        (view.action, view.begin) = (action, begin)
    }
}

final class DragAllView: NSView {
    var action: () -> Void = {}
    var begin: (NSView, NSEvent) -> Void = { _, _ in }
    /// 押した位置（引っ張り始めたら nil）
    private var pressed: CGPoint?
    /// これより動いたら、クリックではなくドラッグとみなす
    static let threshold: CGFloat = 4

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// 右クリックのメニューは、下の SwiftUI が持っている
    override func menu(for event: NSEvent) -> NSMenu? {
        var parent = superview
        while let view = parent {
            if let menu = view.menu(for: event) { return menu }
            parent = view.superview
        }
        return nil
    }

    override func mouseDown(with event: NSEvent) { pressed = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let start = pressed, hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) >= Self.threshold else { return }
        pressed = nil
        begin(self, event)
    }

    override func mouseUp(with event: NSEvent) {
        guard pressed != nil else { return }
        pressed = nil
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
}

/// ファイルをまとめて引っ張る
@MainActor
final class FileDrag: NSObject, NSDraggingSource {
    /// 引っ張っている間に束の見た目が変わっても、消えないように持っておく
    private static let source = FileDrag()
    static let imageSize = CGSize(width: 120, height: 75)

    /// files の順に渡る。絵は重ねて見せ、枚数の印は macOS が付ける
    static func begin(_ files: [(item: ScreenshotItem, image: NSImage?)], from view: NSView, event: NSEvent) {
        let point = view.convert(event.locationInWindow, from: nil)
        let frame = CGRect(x: point.x - imageSize.width / 2, y: point.y - imageSize.height / 2, width: imageSize.width, height: imageSize.height)
        let dragged = files.map { file in
            let dragged = NSDraggingItem(pasteboardWriter: file.item.url as NSURL)
            let renderer = ImageRenderer(content: ShotThumbnail(image: file.image, isVideo: file.item.isVideo, size: imageSize, radius: 7))
            renderer.scale = view.window?.backingScaleFactor ?? 2
            dragged.setDraggingFrame(frame, contents: renderer.nsImage)
            return dragged
        }
        guard !dragged.isEmpty else { return }
        view.beginDraggingSession(with: dragged, event: event, source: source).draggingFormation = .stack
    }

    /// いつも写しを渡す（Finder に落としても、元のファイルは保存先に残る）
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
}
