import AppKit

/// 開いていたものを閉じたら、前に使っていたアプリに戻す。
/// Dock に出ないアプリは、窓が1枚も無くなっても前面のまま残ることがあり、そのままだと次の ⌘V や文字がどこにも届かない
@MainActor
final class FocusReturn {
    private var previous: NSRunningApplication?
    private var observer: (any NSObjectProtocol)?
    /// 自分の窓がまだ開いている（戻さない）
    var isBusy: () -> Bool = { false }

    init() {
        remember(NSWorkspace.shared.frontmostApplication)
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.remember(app) }
        }
    }

    private func remember(_ app: NSRunningApplication?) {
        if let app, app != .current { previous = app }
    }

    /// 閉じ終えてから確かめる（閉じている途中は、まだ開いているように見える）
    func giveBack() {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, NSApp.isActive, NSApp.modalWindow == nil, !self.isBusy(), let previous = self.previous, !previous.isTerminated else { return }
                NSApp.yieldActivation(to: previous)
                previous.activate()
                Log.app.debug("前のアプリに戻す")
            }
        }
    }
}
