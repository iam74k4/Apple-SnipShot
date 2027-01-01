import AppKit
import SwiftUI

extension View {
    /// 押して、動かさずに離すと action（押していた長さは問わない）。引っ張ると begin（ほかのアプリに渡す）
    func clickOrDrag(
        label: String,
        help: String = "",
        shape: some Shape = Rectangle(),
        action: @escaping () -> Void,
        begin: @escaping (NSView, NSEvent) -> Void
    ) -> some View {
        overlay(ClickOrDragArea(help: help, path: shape.path(in:), action: action, begin: begin))
            .actsAsButton(label: label, action: action)
    }

    /// 読み上げとキーボードには、ボタンとして見せる
    private func actsAsButton(label: String, action: @escaping () -> Void) -> some View {
        // キーボードで動かす設定のときだけ、Tab で選べる（Button と同じ）
        focusable(interactions: .activate)
            .onKeyPress(keys: [.space, .return]) { _ in
                action()
                return .handled
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
    }
}

/// SwiftUI のジェスチャでは、長押しのクリックとドラッグを両立できないので、AppKit で受ける。
/// onTapGesture は、約 0.75 秒より長く押すとクリックとみなさない。代わりに DragGesture や onLongPressGesture を onDrag と
/// 重ねると、ドラッグが始まらないか、わずかな手ぶれで始まる。Button と onDrag は、macOS 15 でドラッグが始まらない
private struct ClickOrDragArea: NSViewRepresentable {
    let help: String
    let path: (CGRect) -> Path
    let action: () -> Void
    let begin: (NSView, NSEvent) -> Void

    func makeNSView(context: Context) -> ClickOrDragView { ClickOrDragView() }

    func updateNSView(_ view: ClickOrDragView, context: Context) {
        view.toolTip = help.isEmpty ? nil : help
        (view.path, view.action, view.begin) = (path, action, begin)
    }
}

final class ClickOrDragView: NSView {
    /// 押せる範囲
    var path: (CGRect) -> Path = { Path($0) }
    var action: () -> Void = {}
    var begin: (NSView, NSEvent) -> Void = { _, _ in }
    /// 押した位置（引っ張り始めたら nil）
    private var pressed: CGPoint?
    /// これより動いたら、クリックではなくドラッグとみなす
    static let threshold: CGFloat = 4

    /// path は左上が原点
    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        path(bounds).contains(convert(point, from: superview)) ? super.hitTest(point) : nil
    }

    /// 右クリックのメニューは、後ろの SwiftUI の面（contextMenu）が持っている
    override func menu(for event: NSEvent) -> NSMenu? {
        sequence(first: self as NSView, next: \.superview).dropFirst().lazy.compactMap { $0.menu(for: event) }.first
    }

    override func mouseDown(with event: NSEvent) { pressed = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let start = pressed, hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > Self.threshold else { return }
        pressed = nil
        begin(self, event)
    }

    override func mouseUp(with event: NSEvent) {
        guard pressed != nil else { return }
        pressed = nil
        // 絵の外や、上に重なる印（✕ など）の上で離したら、やめたとみなす
        if let content = window?.contentView, content.hitTest(content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow) === self { action() }
    }
}
