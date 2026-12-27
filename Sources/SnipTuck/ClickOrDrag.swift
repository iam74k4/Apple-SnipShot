import AppKit
import SwiftUI

extension View {
    /// 1枚のスクショ: 押すと action（コピー）、引っ張るとドラッグで渡す。
    /// Button に onDrag を付ける形は使わない。macOS 15 では、引っ張ってもドラッグが始まらず、離したときに押したことになる
    func clickOrDrag(
        label: String,
        shape: some Shape = Rectangle(),
        action: @escaping () -> Void,
        provider: @escaping () -> NSItemProvider,
        @ViewBuilder preview: () -> some View
    ) -> some View {
        contentShape(shape)
            .onTapGesture(perform: action)
            .onDrag(provider, preview: preview)
            .actsAsButton(label: label, action: action)
    }

    /// 何枚かをまとめたもの: 押すと action、引っ張ると begin（まとめて渡す）
    func clickOrDragAll(label: String, help: String, action: @escaping () -> Void, begin: @escaping (NSView, NSEvent) -> Void) -> some View {
        overlay(DragAllArea(help: help, action: action, begin: begin))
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
