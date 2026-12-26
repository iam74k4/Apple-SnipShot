import AppKit
import SwiftUI

/// 前面のアプリを替えず、キーにもならないパネル。すべての操作スペースとフルスクリーンのアプリの上に出したままにする。影は中身が描く
final class ShelfPanel: NSPanel {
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
        title = tr("スクリーンショットのトレイ")
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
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
