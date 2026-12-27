import AppKit
import SwiftUI

/// 前面のアプリを替えず、キーにもならないパネル。すべての操作スペースとフルスクリーンのアプリの上に出したままにする。影は中身が描く
final class ShelfPanel: NSPanel {
    /// どこかを押した（左右どちらのボタンでも）。中身に届く前に呼ぶ
    var onPress: (() -> Void)?

    init() {
        super.init(
            contentRect: NSRect(origin: .zero, size: ShelfLayout.pileSize(count: 1)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        // 出し入れの動きは中身（SwiftUI）が付ける。窓の側の動きは、途中で大きさを変えたときに古い枠が残るので使わない
        animationBehavior = .none
        // 押せるところの説明は、ほかのアプリを使っている間も出す（このパネルは前面にならない）
        allowsToolTipsWhenApplicationIsInactive = true
        title = tr("スクリーンショットのトレイ")
        hideFromCaptures()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown { onPress?() }
        super.sendEvent(event)
    }
}

extension NSPanel {
    /// 見せるだけの窓（知らせ、大きく見せる1枚）。前面のアプリを替えず、クリックは下のアプリに通す
    static func passive() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.animationBehavior = .none
        panel.hideFromCaptures()
        return panel
    }
}

extension NSWindow {
    /// 次に撮るスクリーンショットに写り込まないようにする。
    /// macOS 27 の撮影では写らないことを確かめた。撮り方によっては写ることがあるので、確かな逃げ道として「トレイをしまう」もある
    func hideFromCaptures() {
        #if DEBUG
        // 紹介の画像や動画を撮るとき: open SnipTuck.app --args --capturable
        if CommandLine.arguments.contains("--capturable") { return }
        #endif
        sharingType = .none
    }
}

/// アプリが前面でなくても、1回目のクリックでボタンを押せる・ドラッグを始められるホスティングビュー。
/// ポインタの出入りと位置も、前面でないアプリのパネルに届くように自分で見張る
final class ShelfHostingView<Content: View>: NSHostingView<Content> {
    var onPointerInside: ((Bool) -> Void)?
    /// ポインタの位置（左上が原点）。出たら nil
    var onPointerMoved: ((CGPoint?) -> Void)?
    private var pointerArea: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let pointerArea { removeTrackingArea(pointerArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        pointerArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        guard event.trackingArea === pointerArea else { return }
        onPointerInside?(true)
        onPointerMoved?(topLeftPoint(of: event))
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        onPointerMoved?(topLeftPoint(of: event))
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        guard event.trackingArea === pointerArea else { return }
        onPointerInside?(false)
        onPointerMoved?(nil)
    }

    private func topLeftPoint(of event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return isFlipped ? point : CGPoint(x: point.x, y: bounds.height - point.y)
    }
}
