import AppKit

/// 開いていたものを閉じたら、前に使っていたアプリに戻す。
/// Dock に出ないアプリは、窓が1枚も無くなっても前面のまま残ることがあり、そのままだと次の ⌘V や文字がどこにも届かない
@MainActor
final class FocusReturn {
    private var previous: NSRunningApplication?
    private var observer: (any NSObjectProtocol)?
    /// 自分の窓がまだ開いている
    var hasWindows: () -> Bool = { false }
    /// メニューが出ている（閉じる動きの間も含む）
    var isMenuShown: () -> Bool = { false }
    // 差し替えられるもの（テスト）
    var isActive: () -> Bool = { NSApp.isActive && NSApp.modalWindow == nil }
    var activate: (NSRunningApplication) -> Void = {
        NSApp.yieldActivation(to: $0)
        $0.activate()
    }

    /// center は、前に出たアプリが変わった知らせの届く所（テストでは、使っている人の操作が混ざらないように差し替える）
    init(center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        remember(NSWorkspace.shared.frontmostApplication)
        observer = center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.remember(app) }
        }
    }

    /// ロックの画面は、戻しても何も打てないので覚えない
    func remember(_ app: NSRunningApplication?) {
        if let app, app != .current, app.bundleIdentifier != "com.apple.loginwindow" { previous = app }
    }

    /// 閉じ終えてから確かめる（閉じている途中は、まだ開いているように見える）。
    /// 自分の窓が残っていれば戻さない。ただし pastWindows なら、残っていても戻す
    /// （設定を開いたままほかのアプリを使っていて、メニューからコピーしたとき。設定の窓に留まると、次の ⌘V が届かない）
    /// メニューが出ている間も戻さない。自分で閉じたときは closingMenu にして、閉じる動き（約0.5秒）を待たずに戻す
    /// （待つと、その間の ⌘V がどこにも届かない）
    func giveBack(pastWindows: Bool = false, closingMenu: Bool = false) {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.isActive(), closingMenu || !self.isMenuShown(), pastWindows || !self.hasWindows(), let previous = self.previous, !previous.isTerminated else { return }
                self.activate(previous)
                Log.app.debug("前のアプリに戻す")
            }
        }
    }
}
