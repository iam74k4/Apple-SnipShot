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
        // 紹介の画像や動画を撮るとき: open SnipShot.app --args --capturable
        if CommandLine.arguments.contains("--capturable") { return }
        #endif
        sharingType = .none
    }
}

/// トレイの中身を置く面。大きさは変えず、窓に合う側の下の角にそろえて、窓からはみ出す分は見せない。
/// 中身の大きさまで窓と一緒に変えると、広げるときに束が窓の真ん中へ飛んでから下りてくる
final class ShelfCanvas: NSView {
    private let content: NSView
    /// 面の大きさ（いちばん大きく広げても収まる）と、そろえる側
    private(set) var size = CGSize.zero
    private(set) var corner = ShelfCorner.right
    /// 最後に見張り直したときの、見える範囲
    private var watched: CGRect?

    init(_ content: NSView) {
        self.content = content
        super.init(frame: .zero)
        autoresizesSubviews = false
        // 窓の外にはみ出した所で、ポインタの出入りを拾わない
        clipsToBounds = true
        addSubview(content)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func fit(size: CGSize, corner: ShelfCorner) {
        (self.size, self.corner) = (size, corner)
        place()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        place()
    }

    private func place() {
        let frame = Self.frame(size: size, corner: corner, in: bounds)
        // 見張り直すたびに「入った」が届き、並べ直しからまたここに来る。変わったときだけにしないと、乗せている間ずっと回り続ける
        guard content.frame != frame || watched != bounds else { return }
        content.frame = frame
        // 左の隅では、窓が伸び縮みしても面の枠は変わらない。見える範囲に合わせて、見張り直す
        watchPointer()
    }

    /// ポインタの出入りを見張り直す。上にあれば、もう一度「入った」が届く
    func watchPointer() {
        watched = bounds
        content.updateTrackingAreas()
    }

    /// window の中（画面の座標でもよい）での、面の枠
    static func frame(size: CGSize, corner: ShelfCorner, in window: CGRect) -> CGRect {
        CGRect(x: corner == .right ? window.maxX - size.width : window.minX, y: window.minY, width: size.width, height: size.height)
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
