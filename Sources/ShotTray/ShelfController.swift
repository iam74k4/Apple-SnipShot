import AppKit
import Observation
import SwiftUI

/// トレイの中身
@MainActor
@Observable
final class ShelfStore {
    /// 新しい順
    var items: [ScreenshotItem] = []
    var thumbnails: [URL: NSImage] = [:]
    /// ポインタを乗せて広げている（乗せていないときは束）
    var isExpanded = false
    /// いつも広げておく（VoiceOver を使っているとき。束の後ろのものにも届くように）
    var staysExpanded = false
    /// 並べる枚数（画面の高さに収まる数）
    var visibleCount = 5
    var corner = ShelfCorner.right
    /// フォルダを読めない
    var hasProblem = false
    /// 「3分前」の基準の時刻
    var now = Date()
    /// トレイの上のポインタの位置（左上が原点。外にあれば nil）
    var pointer: CGPoint?

    var showsList: Bool { isExpanded || staysExpanded }
}

/// 撮ったものを画面の隅に積むトレイ。フォルダを見張り、新しく撮ったものだけを上に積む
@MainActor
final class ShelfController {
    typealias Layout = ShelfLayout

    /// どう見せるか・何を積むか（設定から作る）
    struct Options: Equatable {
        /// 撮ったものを積む
        var isEnabled = true
        var includesVideos = true
        var corner = ShelfCorner.right
        var limit = 5
    }

    let store = ShelfStore()
    private(set) var panel: ShelfPanel?
    private let watcher = FolderWatcher()
    private var arrivals: ScreenshotArrivals?
    private(set) var folder: URL?
    private(set) var options = Options(isEnabled: false)
    /// 見張り直すたびに増やす（前に頼んだ探し物の結果を、新しい見張りに混ぜない）
    private var generation = 0
    private var startTask: Task<Void, Never>?
    private var scanTask: Task<Void, Never>?
    private var isScanning = false
    /// 探している間に、また変わった（探し終えたらもう1回探す）
    private var rescanPending = false
    private var thumbnailTasks: [URL: Task<Void, Never>] = [:]
    /// 「何分前」を新しくする
    private var refreshTimer: Timer?
    private var screenObserver: (any NSObjectProtocol)?
    /// 出している画面（出している間は動かさない）
    private var screen: ScreenGeometry?
    private var hoverTimer: Timer?
    private var shrinkWork: DispatchWorkItem?

    static let refreshInterval: TimeInterval = 15
    /// 束に戻す動きの長さ（見せ終えてからパネルを小さくする）
    static let collapseAnimation: TimeInterval = 0.22
    /// 一度に読む数（新しい順）
    nonisolated static let scanLimit = 30

    // 差し替えられるもの（テスト）
    var screens: () -> [ScreenGeometry] = { ScreenGeometry.current() }
    var mouseLocation: () -> CGPoint = { NSEvent.mouseLocation }
    var now: () -> Date = { Date() }
    var list: @Sendable (URL, Bool) -> ScreenshotListing = { ScreenshotFolder.recent(in: $0, limit: ShelfController.scanLimit, includesVideos: $1) }
    /// フォルダを見張る（テストでは false にし、receive を直に呼ぶ）
    var watchesFolder = true
    var fileExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    var writeToPasteboard: (ScreenshotItem) -> Bool = { ShotFiles.write($0, to: .general) }
    var revealInFinder: (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }
    var moveToTrash: (URL) async throws -> Void = { _ = try await NSWorkspace.shared.recycle([$0]) }
    var loadsThumbnails = true
    /// ポインタが入ってから広げるまで（通りすがりに広げない）。0 ならすぐ
    var expandDelay: TimeInterval = 0.12
    /// ポインタが出てから束に戻すまで。0 ならすぐ
    var collapseDelay: TimeInterval = 0.45
    /// ボタンを押している（ドラッグしている間は束に戻さない）
    var isMouseDown: () -> Bool = { NSEvent.pressedMouseButtons != 0 }
    var isVoiceOverOn: () -> Bool = { NSWorkspace.shared.isVoiceOverEnabled }

    /// 新しく撮ったものを積んだ
    var onArrived: (() -> Void)?
    var onCopied: ((ScreenshotItem) -> Void)?
    var onCopyFailed: ((ScreenshotItem) -> Void)?
    var onTrashFailed: ((ScreenshotItem) -> Void)?
    /// フォルダを読めなくなった
    var onFolderLost: (() -> Void)?
    /// フォルダが消えた・動いた（許可から開き直す）
    var onFolderMoved: (() -> Void)?
    /// 知らせの「フォルダを選ぶ…」と「オフにする」
    var onChooseFolder: (() -> Void)?
    var onTurnOff: (() -> Void)?

    var items: [ScreenshotItem] { store.items }
    var isVisible: Bool { panel?.isVisible == true }
    var panelFrame: CGRect? { panel?.frame }

    /// 設定とフォルダに合わせる。folder が nil で isLost なら、選び直してもらう知らせを出す
    func apply(_ options: Options, folder: URL?, isLost: Bool) {
        let old = self.options
        Log.shelf.debug("設定を反映 残す=\(options.isEnabled) フォルダ=\(folder != nil) 開けない=\(isLost)")
        let needsRestart = old.isEnabled != options.isEnabled || old.includesVideos != options.includesVideos || self.folder != folder
        self.options = options
        self.folder = folder
        store.corner = options.corner
        store.hasProblem = options.isEnabled && isLost
        if old.isEnabled, !options.isEnabled {
            clearAll()
        }
        trim()
        if needsRestart {
            stopWatching()
            if options.isEnabled, let folder { startWatching(folder) }
        }
        layOut()
    }

    /// フォルダの許可とつなぐ: フォルダが変わったら合わせ、読めなくなった・動いたら許可のほうに伝える
    func connect(to access: FolderAccess, options: @escaping () -> Options) {
        access.onChange = { [weak self, weak access] in
            guard let access else { return }
            self?.apply(options(), folder: access.folder, isLost: access.isLost)
        }
        onFolderLost = { [weak access] in access?.markLost() }
        onFolderMoved = { [weak self, weak access] in
            guard let self, let access else { return }
            // 同じ場所に作り直されたときも見張り直すように、一度外してから開き直す
            self.apply(options(), folder: nil, isLost: false)
            access.restore()
            self.apply(options(), folder: access.folder, isLost: access.isLost)
        }
    }

    /// 見張り始めの一覧を読み終えるまで待つ（テスト用）
    func waitUntilStarted() async { await startTask?.value }

    // MARK: - 見張る

    /// 今の一覧を読み、そこにあるものを「もう見たもの」として見張り始める
    private func startWatching(_ folder: URL) {
        let current = generation
        let since = now()
        let list = self.list
        let includesVideos = options.includesVideos
        startTask = Task { [weak self] in
            let listing = await Task.detached(priority: .utility) { list(folder, includesVideos) }.value
            guard let self, self.generation == current else { return }
            self.begin(with: listing, folder: folder, since: since)
        }
    }

    private func begin(with listing: ScreenshotListing, folder: URL, since: Date) {
        guard case .found(let items) = listing else {
            onFolderLost?()
            return
        }
        arrivals = ScreenshotArrivals(existing: items, since: since)
        Log.shelf.debug("見張り始める もうあるスクショ=\(items.count)件")
        pruneMissing()
        layOut()
        guard watchesFolder else { return }
        watcher.onChange = { [weak self] in self?.scan() }
        watcher.onFolderGone = { [weak self] in self?.onFolderMoved?() }
        if watcher.watch(folder) {
            // 一覧を読んでから見張り始めるまでの間に撮ったものを拾う
            scan()
        } else {
            onFolderLost?()
        }
    }

    private func stopWatching() {
        generation += 1
        startTask?.cancel()
        scanTask?.cancel()
        isScanning = false
        rescanPending = false
        watcher.stop()
        arrivals = nil
    }

    /// フォルダの中身が変わったので、もう一度読む
    private func scan() {
        guard let folder, arrivals != nil else { return }
        guard !isScanning else {
            rescanPending = true
            return
        }
        let current = generation
        let list = self.list
        let includesVideos = options.includesVideos
        isScanning = true
        scanTask = Task { [weak self] in
            let listing = await Task.detached(priority: .userInitiated) { list(folder, includesVideos) }.value
            guard let self, self.generation == current else { return }
            self.isScanning = false
            self.receive(listing)
            if self.rescanPending {
                self.rescanPending = false
                self.scan()
            }
        }
    }

    /// 今の一覧を受け取り、新しく撮ったものを上に積む。無くなったファイルはトレイからも外す
    func receive(_ listing: ScreenshotListing) {
        guard case .found(let items) = listing else {
            onFolderLost?()
            return
        }
        guard var arrivals else { return }
        let arrived = arrivals.take(from: items)
        self.arrivals = arrivals
        pruneMissing()
        if !arrived.isEmpty {
            store.items.insert(contentsOf: arrived.reversed(), at: 0)
            trim()
            loadThumbnails()
            onArrived?()
            announce(arrived.count == 1 ? tr("スクリーンショットをトレイに置きました") : tr("スクリーンショット %lld 枚をトレイに置きました", arrived.count))
        }
        layOut()
    }

    /// メニューの「トレイに出す」。前に撮ったものを新しい順に並べる
    func place(_ items: [ScreenshotItem]) {
        for item in store.items where !items.contains(item) { forget(item.url) }
        store.items = items
        trim()
        loadThumbnails()
        layOut()
    }

    /// 残す数を超えた古いものを、トレイから外す（ファイルはそのまま）
    private func trim() {
        guard store.items.count > options.limit else { return }
        for dropped in store.items.dropFirst(options.limit) { forget(dropped.url) }
        store.items = Array(store.items.prefix(options.limit))
    }

    /// ファイルが無くなったもの（ゴミ箱に入れた・動かした）をトレイから外す
    private func pruneMissing() {
        let missing = store.items.filter { !fileExists($0.url) }
        guard !missing.isEmpty else { return }
        for item in missing { forget(item.url) }
        store.items.removeAll { missing.contains($0) }
    }

    // MARK: - 1枚ずつの操作

    /// クリップボードに入れる。トレイには残す
    func copy(_ item: ScreenshotItem) {
        if writeToPasteboard(item) {
            onCopied?(item)
        } else {
            onCopyFailed?(item)
            pruneMissing()
            layOut()
        }
    }

    /// トレイから外す（ファイルはそのまま）
    func remove(_ item: ScreenshotItem) {
        guard store.items.contains(item) else { return }
        forget(item.url)
        store.items.removeAll { $0 == item }
        layOut()
    }

    /// すべてトレイから外して隠す（ファイルはそのまま）
    func clearAll() {
        for item in store.items { forget(item.url) }
        store.items = []
        layOut()
    }

    func reveal(_ item: ScreenshotItem) { revealInFinder(item.url) }

    /// ゴミ箱に入れ、トレイから外す
    func trash(_ item: ScreenshotItem) async {
        do {
            try await moveToTrash(item.url)
            remove(item)
        } catch {
            onTrashFailed?(item)
        }
    }

    private func forget(_ url: URL) {
        thumbnailTasks[url]?.cancel()
        thumbnailTasks[url] = nil
        store.thumbnails[url] = nil
    }

    // MARK: - 束と、広げたところ

    /// ポインタが入った（少し待って広げる）・出た（少し待って束に戻す）
    func pointerInside(_ inside: Bool) {
        hoverTimer?.invalidate()
        hoverTimer = nil
        let delay = inside ? expandDelay : collapseDelay
        guard delay > 0 else {
            hoverSettled(inside)
            return
        }
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hoverSettled(inside) }
        }
        // 右クリックのメニューを開いている間（.eventTracking）は束に戻さない
        RunLoop.main.add(timer, forMode: .default)
        hoverTimer = timer
    }

    private func hoverSettled(_ inside: Bool) {
        hoverTimer = nil
        // ドラッグしている間に戻すと、引き出したカードが消える。離してから確かめ直す
        if !inside, isMouseDown() {
            pointerInside(false)
            return
        }
        setExpanded(inside)
    }

    /// 広げる（先にパネルを大きくしてから並べる）・束に戻す（重ねる動きを見せてからパネルを小さくする）
    func setExpanded(_ expanded: Bool) {
        shrinkWork?.cancel()
        shrinkWork = nil
        guard expanded != store.isExpanded, !store.items.isEmpty || !expanded else {
            layOut()
            return
        }
        if expanded {
            store.isExpanded = true
            layOut()
            return
        }
        withAnimation(.snappy(duration: Self.collapseAnimation)) { store.isExpanded = false }
        guard collapseDelay > 0 else {
            layOut()
            return
        }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.shrinkWork = nil
                self?.layOut()
            }
        }
        shrinkWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.collapseAnimation, execute: work)
    }

    // MARK: - 出す・隠す

    private func layOut() {
        guard !store.items.isEmpty || store.hasProblem else {
            hide()
            return
        }
        let panel = self.panel ?? makePanel()
        // 出すときに、ポインタのある画面を選ぶ（出している間は動かさない）
        if screen == nil || !panel.isVisible {
            screen = ScreenGeometry.containing(mouseLocation(), in: screens())
        }
        guard let screen else { return }
        store.now = now()
        store.visibleCount = Layout.visibleCount(store.items.count, screenHeight: screen.visibleFrame.height)
        store.staysExpanded = isVoiceOverOn()
        // 知らせがあれば、先に見せる（積んだものは、読めるようになったらまた見せる）
        let size = store.hasProblem ? Layout.problemPanelSize
            : store.showsList ? Layout.listSize(visible: store.visibleCount)
            : Layout.pileSize(count: store.items.count)
        Log.shelf.debug("出す \(self.store.items.count)枚 \(Int(size.width))x\(Int(size.height))")
        panel.setFrame(Layout.frame(size: size, corner: options.corner, in: screen), display: true)
        if !panel.isVisible { panel.orderFrontRegardless() }
        startRefreshing()
    }

    private func hide() {
        if isVisible { Log.shelf.debug("隠す") }
        panel?.orderOut(nil)
        screen = nil
        hoverTimer?.invalidate()
        hoverTimer = nil
        shrinkWork?.cancel()
        shrinkWork = nil
        store.isExpanded = false
        store.pointer = nil
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    /// ドラッグで渡すもの（テストで差し替える）
    var dragItem: (ScreenshotItem) -> NSItemProvider = { NSItemProvider(contentsOf: $0.url) ?? NSItemProvider() }

    private func makePanel() -> ShelfPanel {
        let panel = ShelfPanel()
        let hosting = ShelfHostingView(rootView: ShelfView(store: store, actions: ShelfActions(
            copy: { [weak self] in self?.copy($0) },
            remove: { [weak self] in self?.remove($0) },
            reveal: { [weak self] in self?.reveal($0) },
            trash: { [weak self] item in Task { await self?.trash(item) } },
            dragItem: { [weak self] in self?.dragItem($0) ?? NSItemProvider() },
            clearAll: { [weak self] in self?.clearAll() },
            chooseFolder: { [weak self] in self?.onChooseFolder?() },
            turnOff: { [weak self] in self?.onTurnOff?() }
        )))
        hosting.sizingOptions = []
        hosting.onPointerInside = { [weak self] in self?.pointerInside($0) }
        hosting.onPointerMoved = { [weak self] point in
            guard self?.store.pointer != point else { return }
            self?.store.pointer = point
        }
        panel.contentView = hosting
        self.panel = panel
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.screen = nil
                self?.layOut()
            }
        }
        return panel
    }

    /// 出している間、「何分前」を新しくし、無くなったファイルを外す
    private func startRefreshing() {
        guard refreshTimer == nil else { return }
        let timer = Timer(timeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pruneMissing()
                self?.layOut()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    private func loadThumbnails() {
        guard loadsThumbnails else { return }
        for item in store.items where store.thumbnails[item.url] == nil && thumbnailTasks[item.url] == nil {
            thumbnailTasks[item.url] = Task { [weak self] in
                let box = await ShotFiles.thumbnail(of: item)
                guard let self, !Task.isCancelled else { return }
                self.thumbnailTasks[item.url] = nil
                if let image = box.image, self.store.items.contains(item) {
                    self.store.thumbnails[item.url] = NSImage(cgImage: image, size: .zero)
                }
            }
        }
    }

    private func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue,
        ])
    }
}
