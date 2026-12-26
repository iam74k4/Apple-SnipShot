import SwiftUI

extension View {
    /// 1枚のスクショ: 押すと action（コピー）、引っ張るとドラッグで渡す。読み上げとキーボードには、ボタンとして見せる。
    /// Button に onDrag を付ける形は使わない。macOS 15 では、引っ張ってもドラッグが始まらず、離したときに押したことになる
    func clickOrDrag(
        label: String,
        action: @escaping () -> Void,
        provider: @escaping () -> NSItemProvider,
        @ViewBuilder preview: () -> some View
    ) -> some View {
        contentShape(Rectangle())
            .onTapGesture(perform: action)
            .onDrag(provider, preview: preview)
            // キーボードで動かす設定のときだけ、Tab で選べる（Button と同じ）
            .focusable(interactions: .activate)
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
