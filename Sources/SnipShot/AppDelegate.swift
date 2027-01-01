import AppKit
import SwiftUI

@main
enum Main {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

/// 部品をつなぐ: 設定とフォルダが変わったらトレイに伝え、トレイの知らせを受けて画面を出す
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private lazy var preferences = Preferences()
    private lazy var access = FolderAccess()
    private let thumbnails: ShotThumbnails
    private let shelf: ShelfController
    private let recent: RecentShots
    private let toast = Toast()
    private let masker: Masker
    private let launchAtLogin = LaunchAtLogin()
    private let permission = ScreenPermission()
    private let tracer = Tracer()
    private let progress = WelcomeProgress()
    private let focus = FocusReturn()
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    /// メニューが閉じ終えたら、前のアプリに戻す（自分で閉じたときは closePopover が先に戻す。設定や Finder へ進むときは戻さない）
    private var returnsFocus = true
    /// メニューを開く前から、SnipShot が前面だった（設定の窓を使っていた）
    private var wasActive = false
    /// 自分のウインドウ（設定・初回・マスク）を押して、メニューを閉じた（そこを使うつもり）
    private var closedIntoWindow = false
    private var welcomeWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var maskWindow: NSWindow?
    /// フォルダを開けない間、また開けるようになったかを確かめる（外付けのディスクをつなぎ直したときなど）
    private var retryTimer: Timer?
    static let retryInterval: TimeInterval = 15

    override init() {
        #if DEBUG
        // 初回の設定から試し直す: open SnipShot.app --args --reset
        if CommandLine.arguments.contains("--reset"), let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        #endif
        thumbnails = ShotThumbnails()
        shelf = ShelfController(thumbnails: thumbnails)
        recent = RecentShots(thumbnails: thumbnails)
        masker = Masker(shelf: shelf)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.app.notice("起動 \(AppInfo.version, privacy: .public)")
        NSApp.mainMenu = makeMainMenu()
        makeStatusItem()
        connect()
        access.restore()
        applyPreferences()
        if !access.hasChosen { showWelcome() }
    }

    /// システム設定でログイン項目や画面収録を許可して戻ってきたときに、案内を消す
    func applicationDidBecomeActive(_ notification: Notification) {
        launchAtLogin.refresh()
        permission.refresh()
    }

    /// 起動しているときに、もう一度アプリを開いた（メニューバーのアイコンが隠れていても、設定に届くように）
    /// hasVisibleWindows は見ない。トレイや知らせの窓も数えられると、出ている間は何も開かなくなる
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if let welcomeWindow, welcomeWindow.isVisible || welcomeWindow.isMiniaturized {
            present(welcomeWindow)
        } else if access.hasChosen {
            showSettings()
        } else {
            showWelcome()
        }
        return false
    }

    #if DEBUG
    /// 動作の確認用: `open -a SnipShot.app <フォルダ>` で、選ぶ画面を通さずにフォルダを渡す
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: \.hasDirectoryPath) else { return }
        if !access.adopt(url) { access.onAdoptFailed?() }
    }
    #endif

    // MARK: - つなぐ

    private func connect() {
        preferences.onChange = { [weak self] in self?.applyPreferences() }
        shelf.memory = preferences.trayMemory
        shelf.remember = { [weak self] in self?.preferences.trayMemory = $0 }
        shelf.connect(to: access) { [weak self] in self?.options ?? .init(isEnabled: false) }
        // トレイへの知らせ（connect が付けたもの）を残したまま、メニューと再試行にも伝える
        let applyToShelf = access.onChange
        access.onChange = { [weak self] in
            applyToShelf?()
            self?.folderChanged()
        }
        access.onAdoptFailed = { [weak self] in self?.toast.show(tr("このフォルダを使えませんでした。もう一度選んでください。")) }
        recent.onUnreadable = { [weak self] in self?.access.recheck() }
        focus.hasWindows = { [weak self] in
            guard let self else { return false }
            return [self.settingsWindow, self.welcomeWindow, self.maskWindow].contains { $0?.isVisible == true }
        }
        focus.isMenuShown = { [weak self] in self?.popover.isShown == true }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restoreIfLost() }
        }
        shelf.onArrived = { [weak self] in
            guard let self else { return }
            self.progress.hasArrived = true
            self.access.shotArrived()
            if self.popover.isShown || self.recent.items.isEmpty { self.loadRecent() }
        }
        shelf.onCopied = { [weak self] items in
            self?.toast.show(items.count > 1 ? tr("%lld枚をコピーしました", items.count) : items.first?.isVideo == true ? tr("画面収録をコピーしました") : tr("スクリーンショットをコピーしました"), isCopy: true)
        }
        shelf.onCopyFailed = { [weak self] in self?.toast.show(tr("ファイルを読めませんでした")) }
        shelf.onTrashed = { [weak self] _ in self?.toast.show(tr("ゴミ箱に入れました")) }
        shelf.onTrashFailed = { [weak self] _ in self?.toast.show(tr("ゴミ箱に入れられませんでした")) }
        shelf.onChooseFolder = { [weak self] in self?.chooseFolder() }
        shelf.onMask = { [weak self] in self?.masker.edit($0) }
        masker.present = { [weak self] in self?.showMask($0) }
        masker.dismiss = { [weak self] in self?.maskWindow?.close() }
        masker.say = { [weak self] in self?.toast.show($0) }
        permission.onChange = { [weak self] in self?.updateTracing() }
        tracer.onShot = { [weak self] in await self?.save($0, scale: $1) }
        tracer.onFailed = { [weak self] in
            self?.permission.refresh()
            self?.toast.show(tr("撮れませんでした"))
        }
        shelf.onPutAway = { [weak self] in self?.toast.show(tr("トレイをしまいました。メニューバーから戻せます")) }
    }

    private var options: ShelfController.Options {
        .init(
            isEnabled: preferences.keepsShots,
            includesVideos: preferences.includesVideos,
            corner: preferences.corner,
            limit: preferences.limit,
            dropsOld: preferences.dropsOld,
            trashesOnClose: preferences.trashesOnClose,
            shrinksWhenIdle: preferences.shrinksWhenIdle,
            copiesOnCapture: preferences.copiesOnCapture
        )
    }

    private func applyPreferences() {
        shelf.apply(options, folder: access.folder, loss: access.loss)
        updateRetrying()
        updateTracing()
    }

    private func folderChanged() {
        loadRecent()
        updateRetrying()
        updateTracing()
    }

    // MARK: - なぞって撮る

    /// 許可と、保存する場所がそろっている間だけ受け付ける
    private func updateTracing() {
        tracer.isOn = preferences.tracesToCapture && permission.isAllowed && access.folder != nil
    }

    /// 選んだフォルダに保存する。トレイには、macOS で撮ったものと同じ道で積まれる
    private func save(_ image: CGImage, scale: CGFloat) async {
        guard let folder = access.folder else { return }
        let box = ThumbnailBox(image: image), name = ShotFiles.name(at: Date())
        let result = await Task.detached(priority: .userInitiated) {
            Result { if let image = box.image { _ = try ShotFiles.save(image, scale: scale, as: name, in: folder) } }
        }.value
        switch result {
        case .success:
            // 見張りの知らせを待たずに、すぐ積む
            if preferences.keepsShots { shelf.refresh() } else { toast.show(tr("スクリーンショットを保存しました")) }
        case .failure(let error):
            Log.app.error("保存できない \(Log.code(error), privacy: .public)")
            toast.show(tr("保存できませんでした"))
            // フォルダを開けなくなっていれば、トレイがそのわけを出す
            shelf.refresh()
        }
    }

    /// フォルダを開けない間だけ、時々確かめる。トレイに残さない設定なら、メニューを開いたときに確かめれば足りる
    private func updateRetrying() {
        guard access.isLost, preferences.keepsShots else {
            retryTimer?.invalidate()
            retryTimer = nil
            return
        }
        guard retryTimer == nil else { return }
        let timer = Timer(timeInterval: Self.retryInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.restoreIfLost() }
        }
        timer.tolerance = Self.retryInterval / 5
        RunLoop.main.add(timer, forMode: .common)
        retryTimer = timer
    }

    private func restoreIfLost() {
        if access.isLost { access.restore() }
    }

    /// 選んであるフォルダが保存先ではなさそうなら、デスクトップから選び直してもらう
    private func chooseFolder(wasActive: Bool? = nil) {
        let wasActive = wasActive ?? NSApp.isActive
        access.choose(startingAt: recent.looksWrong(access) ? FolderAccess.desktop : nil)
        focus.giveBack(pastWindows: !wasActive)
    }

    // MARK: - メニューバー

    private func makeStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = TrayGlyph.menuBarImage
        item.button?.setAccessibilityLabel(tr("SnipShot のメニュー"))
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        statusItem = item
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = Hosted.controller(RecentMenuView(
            recent: recent, access: access, tray: shelf.store, preferences: preferences,
            actions: RecentMenuActions(
                copy: { [weak self] in self?.closePopover(); self?.shelf.copy([$0]) },
                place: { [weak self] in
                    self?.closePopover()
                    self?.shelf.place($0)
                },
                toggleTray: { [weak self] in
                    guard let shelf = self?.shelf else { return }
                    self?.closePopover()
                    shelf.store.isPutAway ? shelf.bringBack() : shelf.putAway()
                },
                chooseFolder: { [weak self] in
                    guard let self else { return }
                    self.closePopover(returnsFocus: false)
                    self.chooseFolder(wasActive: self.wasActive)
                },
                openFolder: { [weak self] in
                    self?.closePopover(returnsFocus: false)
                    if let folder = self?.access.folder { NSWorkspace.shared.open(folder) }
                },
                openSettings: { [weak self] in self?.closePopover(returnsFocus: false); self?.showSettings() },
                quit: { NSApp.terminate(nil) }
            )
        ))
    }

    @objc private func togglePopover() {
        guard !popover.isShown, let button = statusItem?.button else {
            closePopover()
            return
        }
        restoreIfLost()
        // しまってある間は確かめていないので、「しまったトレイを戻す」を出す前に外しておく
        shelf.dropOld()
        loadRecent()
        (returnsFocus, wasActive) = (true, NSApp.isActive)
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func closePopover(returnsFocus: Bool = true) {
        self.returnsFocus = false
        popover.performClose(nil)
        if returnsFocus { focus.giveBack(pastWindows: !wasActive && !closedIntoWindow, closingMenu: true) }
    }

    func popoverWillClose(_ notification: Notification) {
        let window = NSApp.currentEvent?.window
        closedIntoWindow = window != nil && [settingsWindow, welcomeWindow, maskWindow].contains(window)
    }

    /// ほかの所を押して閉じたときは、閉じ終えてから確かめる（途中で戻すと、押したアプリから前のアプリへ引き戻してしまう）
    func popoverDidClose(_ notification: Notification) {
        if returnsFocus { focus.giveBack(pastWindows: !wasActive && !closedIntoWindow) }
    }

    func windowWillClose(_ notification: Notification) { focus.giveBack() }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender == maskWindow else { return true }
        masker.cancel()
        return false
    }

    private func loadRecent() { recent.load(from: access.folder) }

    // MARK: - ウインドウ

    @objc private func showSettings() {
        launchAtLogin.refresh()
        permission.refresh()
        loadRecent()
        let window = settingsWindow ?? makeWindow(title: tr("SnipShot の設定"), content: SettingsView(
            preferences: preferences, access: access, recent: recent, launchAtLogin: launchAtLogin, permission: permission,
            onChooseFolder: { [weak self] in self?.chooseFolder() }
        ))
        settingsWindow = window
        present(window)
    }

    private func showWelcome() {
        let window = welcomeWindow ?? makeWindow(title: tr("SnipShot へようこそ"), content: WelcomeView(
            access: access,
            recent: recent,
            progress: progress,
            launchAtLogin: launchAtLogin,
            onChooseFolder: { [weak self] in self?.chooseFolder() },
            onStart: { [weak self] in self?.welcomeWindow?.close() }
        ))
        welcomeWindow = window
        present(window)
    }

    /// 隠す所を選んでからコピーする
    private func showMask(_ editor: MaskEditor) {
        let screen = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let view = MaskView(
            editor: editor, fit: .init(editor.picture, in: screen.size),
            onCancel: { [weak self] in self?.masker.cancel() }, onFinish: { [weak self] in self?.masker.finish() }
        ).id(ObjectIdentifier(editor))
        if let window = maskWindow, window.isVisible, (window.contentViewController?.representedObject as? MaskEditor) === editor {
            present(window)
            return
        }
        let window = maskWindow ?? makeWindow(title: tr("マスクしてコピー"), content: EmptyView())
        window.styleMask = [.titled, .closable]
        window.hideFromCaptures()
        let controller = Hosted.controller(view)
        controller.representedObject = editor
        window.contentViewController = controller
        let size = controller.view.fittingSize
        window.setContentSize(size)
        let frame = window.frame
        window.setFrameOrigin(CGPoint(x: (screen.midX - frame.width / 2).rounded(), y: (screen.midY - frame.height / 2).rounded()))
        maskWindow = window
        present(window)
    }

    private func makeWindow(title: String, content: some View) -> NSWindow {
        let window = Hosted.window(title: title, content: content)
        window.delegate = self
        return window
    }

    private func present(_ window: NSWindow) {
        // メニューが閉じるときに、前のアプリへ戻さない（開いた窓が後ろに回ってしまう）
        if popover.isShown { closePopover(returnsFocus: false) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Dock に出ないアプリでも、ウインドウを開いているときに ⌘, ⌘W ⌘M ⌘Q が、フォルダを選ぶ画面で ⌘C ⌘V が効くようにする
    private func makeMainMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: tr("設定…"), action: #selector(showSettings), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: tr("SnipShot を終了"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: tr("編集"))
        edit.addItem(withTitle: tr("カット"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: tr("コピー"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: tr("ペースト"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: tr("すべてを選択"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let window = NSMenu(title: tr("ウインドウ"))
        window.addItem(withTitle: tr("しまう"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: tr("ウインドウを閉じる"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let menu = NSMenu()
        for submenu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = submenu
            menu.addItem(item)
        }
        return menu
    }
}
