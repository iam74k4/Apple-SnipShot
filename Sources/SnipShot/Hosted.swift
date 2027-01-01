import AppKit
import SwiftUI

/// SwiftUI の中身を、ポップオーバーとウインドウに載せる。
/// 中身の大きさを外側に伝えておかないと、置いた後で中身に合わせて伸び、画面の外にはみ出したり、真ん中からずれたりする
@MainActor
enum Hosted {
    static func controller(_ content: some View) -> NSViewController {
        let controller = NSHostingController(rootView: content)
        controller.sizingOptions = .preferredContentSize
        return controller
    }

    /// 中身の大きさにしてから、画面の真ん中に置く
    static func window(title: String, content: some View) -> NSWindow {
        let controller = controller(content)
        let window = NSWindow(contentViewController: controller)
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        // この窓を使っている間も、なぞって撮れるように（ポインタの動きが、前面の窓に届く）
        window.acceptsMouseMovedEvents = true
        window.setContentSize(controller.view.fittingSize)
        window.center()
        return window
    }
}
