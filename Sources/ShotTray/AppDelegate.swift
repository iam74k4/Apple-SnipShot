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
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private lazy var preferences = Preferences()
    private lazy var access = FolderAccess()
    private let shelf = ShelfController()
    private let recent = RecentShots()
    private let toast = Toast()
    private let launchAtLogin = LaunchAtLogin()
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var welcomeWindow: NSWindow?
    private var settingsWindow: NSWindow?
    /// フォルダを開けない間、また開けるようになったかを確かめる（外付けのディスクをつなぎ直したときなど）
    private var retryTimer: Timer?
    static let retryInterval: TimeInterval = 15

    override init() {
        #if DEBUG
        // 初回の設定から試し直す: open ShotTray.app --args --reset
        if CommandLine.arguments.contains("--reset"), let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        #endif
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        makeStatusItem()
        connect()
        access.restore()
        applyPreferences()
        if !preferences.hasFinishedWelcome || !access.hasChosen { showWelcome() }
    }

    /// 起動しているときに、もう一度アプリを開いた（メニューバーのアイコンが隠れていても、設定に届くように）
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { access.hasChosen ? showSettings() : showWelcome() }
        return true
    }

    #if DEBUG
    /// 動作の確認用: `open -a ShotTray.app <フォルダ>` で、選ぶ画面を通さずにフォルダを渡す
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: \.hasDirectoryPath) else { return }
        access.adopt(url)
    }
    #endif

    // MARK: - つなぐ

    private func connect() {
        preferences.onChange = { [weak self] in self?.applyPreferences() }
        shelf.connect(to: access) { [weak self] in self?.options ?? .init(isEnabled: false) }
        let applyToShelf = access.onChange
        access.onChange = { [weak self] in
            applyToShelf?()
            self?.folderChanged()
        }
        shelf.onArrived = { [weak self] in
            guard let self, self.popover.isShown || self.recent.items.isEmpty else { return }
            self.loadRecent()
        }
        shelf.onCopied = { [weak self] in self?.toast.show($0.isVideo ? tr("画面の収録をコピーしました") : tr("スクリーンショットをコピーしました")) }
        shelf.onCopyFailed = { [weak self] _ in self?.toast.show(tr("ファイルを読めませんでした")) }
        shelf.onTrashFailed = { [weak self] _ in self?.toast.show(tr("ゴミ箱に入れられませんでした")) }
        shelf.onChooseFolder = { [weak self] in self?.chooseFolder() }
        shelf.onTurnOff = { [weak self] in self?.preferences.keepsShots = false }
    }

    private var options: ShelfController.Options {
        .init(isEnabled: preferences.keepsShots, includesVideos: preferences.includesVideos, corner: preferences.corner, limit: preferences.limit)
    }

    private func applyPreferences() {
        shelf.apply(options, folder: access.folder, isLost: access.isLost)
        if popover.isShown { loadRecent() }
    }

    private func folderChanged() {
        loadRecent()
        retryTimer?.invalidate()
        retryTimer = nil
        guard access.isLost else { return }
        let timer = Timer(timeInterval: Self.retryInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.access.restore() }
        }
        RunLoop.main.add(timer, forMode: .common)
        retryTimer = timer
    }

    /// 選んであるフォルダが保存先ではなさそうなら、デスクトップから選び直してもらう
    private func chooseFolder() {
        access.choose(startingAt: recent.looksWrong(access) ? FolderAccess.desktop : nil)
    }

    // MARK: - メニューバー

    private func makeStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = TrayGlyph.menuBarImage
        item.button?.setAccessibilityLabel(tr("ShotTray のメニュー"))
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        statusItem = item
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: RecentMenuView(
            recent: recent, access: access, preferences: preferences,
            actions: RecentMenuActions(
                copy: { [weak self] in self?.closePopover(); self?.shelf.copy($0) },
                place: { [weak self] in
                    guard let self else { return }
                    self.closePopover()
                    self.shelf.place(self.recent.items)
                },
                chooseFolder: { [weak self] in self?.closePopover(); self?.chooseFolder() },
                openFolder: { [weak self] in
                    self?.closePopover()
                    if let folder = self?.access.folder { NSWorkspace.shared.open(folder) }
                },
                openSettings: { [weak self] in self?.closePopover(); self?.showSettings() },
                quit: { NSApp.terminate(nil) }
            )
        ))
    }

    @objc private func togglePopover() {
        guard !popover.isShown, let button = statusItem?.button else {
            closePopover()
            return
        }
        loadRecent()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func closePopover() { popover.performClose(nil) }

    private func loadRecent() { recent.load(from: access.folder, includesVideos: preferences.includesVideos) }

    // MARK: - ウインドウ

    @objc private func showSettings() {
        launchAtLogin.refresh()
        loadRecent()
        let window = settingsWindow ?? makeWindow(title: tr("ShotTray の設定"), content: SettingsView(
            preferences: preferences, access: access, recent: recent, launchAtLogin: launchAtLogin, onChooseFolder: { [weak self] in self?.chooseFolder() }
        ))
        settingsWindow = window
        present(window)
    }

    private func showWelcome() {
        let window = welcomeWindow ?? makeWindow(title: tr("ShotTray へようこそ"), content: WelcomeView(
            access: access,
            recent: recent,
            onChooseFolder: { [weak self] in self?.chooseFolder() },
            onStart: { [weak self] in
                self?.preferences.hasFinishedWelcome = true
                self?.welcomeWindow?.close()
            }
        ))
        welcomeWindow = window
        present(window)
    }

    private func makeWindow(title: String, content: some View) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private func present(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Dock に出ないアプリでも、ウインドウを開いているときに ⌘, ⌘W ⌘Q が効くようにする
    private func makeMainMenu() -> NSMenu {
        let appMenu = NSMenu()
        let settings = appMenu.addItem(withTitle: tr("設定…"), action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        appMenu.addItem(withTitle: tr("ウインドウを閉じる"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: tr("ShotTray を終了"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let root = NSMenuItem()
        root.submenu = appMenu
        let menu = NSMenu()
        menu.addItem(root)
        return menu
    }
}
