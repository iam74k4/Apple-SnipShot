import AppKit
import Observation
import SwiftUI

/// トレイの中身
@MainActor
@Observable
final class ShelfStore {
    /// 新しい順
    var items: [ScreenshotItem] = []
    /// メニューから並べたうちの、一番新しいものの時刻（それより後に撮ったものがあるかを見る）
    var newestPlaced = Date.distantPast
    /// ポインタを乗せて広げている（乗せていないときは束）
    var isExpanded = false
    /// しばらく触らないので、束を小さくしてある
    var isShrunk = false
    /// いつも広げておく（VoiceOver を使っているとき。束の後ろのものにも届くように）
    var staysExpanded = false
    /// 広げたときの、絵の大きさと枚数（画面の高さに合わせる）
    var fit = ShelfFit()
    var corner = ShelfCorner.right
    /// ✕ で、ファイルもゴミ箱に入れる
    var trashesOnClose = false
    /// 中身を持ったまま隠している
    var isPutAway = false
    /// フォルダを読めないわけ
    var loss: FolderAccess.Loss?
    /// 読めない知らせを出さない（✕ で閉じた・残す設定がオフ）
    var isLossDismissed = false
    /// 「3分前」の基準の時刻
    var now = Date()
    /// トレイの上のポインタの位置（左上が原点。外にあれば nil）
    var pointer: CGPoint?
    /// 「視差効果を減らす」がオン（動かさずに切り替える）
    var reducesMotion = false

    var showsList: Bool { isExpanded || staysExpanded }
    var showsProblem: Bool { loss != nil && !isLossDismissed }
    /// 積んだものを見せる（フォルダを読めない間は、押しても使えないので見せない）
    var showsTray: Bool { loss == nil && !isPutAway && !items.isEmpty }
}

/// 次に開いたときに、トレイを元に戻すために覚えておくもの
struct TrayMemory: Equatable, Codable {
    /// 積んであるファイルの名前（新しい順）
    var names: [String] = []
    var isPutAway = false
    /// メニューから並べた時刻（前の版が覚えたものには無い）
    var placedAt: Date?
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
        /// 1日たったものを、トレイから外す
        var dropsOld = true
        /// ✕ で、ファイルもゴミ箱に入れる
        var trashesOnClose = false
        /// しばらく触らなければ、束を小さくする
        var shrinksWhenIdle = true
        /// 撮ったスクショを、積むと同時にコピーする
        var copiesOnCapture = false
    }

    let store = ShelfStore()
    let thumbnails: ShotThumbnails
    let preview = ShotPreview()
    private(set) var panel: ShelfPanel?
    private var canvas: ShelfCanvas?
    private let watcher = FolderWatcher()
    private var arrivals: ScreenshotArrivals?
    /// 見張っているフォルダの番号
    private var folderNumber: FolderNumber?
    private(set) var folder: URL?
    /// 最後に開けていたフォルダ（積んだものがある場所）
    private var trayFolder: URL?
    private(set) var options = Options(isEnabled: false)
    /// 見張り直すたびに増やす（前に頼んだ探し物の結果を、新しい見張りに混ぜない）
    private var generation = 0
    private var startTask: Task<Void, Never>?
    private var scanTask: Task<Void, Never>?
    private var isScanning = false
    /// 探している間に、また変わった（探し終えたらもう1回探す）
    private var rescanPending = false
    /// 「何分前」を新しくする
    private var refreshTimer: Timer?
    private var observers: [any NSObjectProtocol] = []
    /// 出している画面
    private var screen: ScreenGeometry?
    private var hoverTimer: Timer?
    /// 動きを見せ終えてから、パネルを中身の大きさに合わせる
    private var fitWork: DispatchWorkItem?
    /// 触らない間を数える
    private var idleTimer: Timer?

    /// ゴミ箱に入れている途中のもの
    private var trashing: Set<URL> = []
    /// メニューから並べた時刻。前に撮ったものを並べても、そこから1日は残す
    private var placedAt: Date?
    private var lastOrder: [URL] = []
    /// 並びが最後に変わった時刻（uptime）
    private var lastShift = -TimeInterval.infinity
    /// 最後に束から広がった時刻
    private var lastSpread: TimeInterval = -.infinity

    static let refreshInterval: TimeInterval = 15
    /// トレイに残しておく長さ
    static let lifetime: TimeInterval = 24 * 60 * 60
    /// 並びが変わってから、✕ でファイルを消せるようになるまで
    static let closeGuard: TimeInterval = 0.4
    /// 外すだけのときに、同じ間（うっかり2度押したぶんで、次の1枚まで外さない）
    static let removeGuard: TimeInterval = 0.2
    /// 束に戻す動きの長さ（見せ終えてからパネルを小さくする）
    nonisolated static let collapseAnimation: TimeInterval = 0.22
    /// 見張っている間に、新しいかを見分ける数（新しい順）。見張り始めの1回だけは全部を見る
    /// （全部を「もう見たもの」にしないと、奥にあった古いものを書き換えたときに、新しいものに見える）
    nonisolated static let scanLimit = 30

    // 差し替えられるもの（テスト）
    var screens: () -> [ScreenGeometry] = { ScreenGeometry.current() }
    var mouseLocation: () -> CGPoint = { NSEvent.mouseLocation }
    var now: () -> Date = { Date() }
    /// 間を測るための時計（時刻を合わせ直しても、戻ったり飛んだりしない）
    var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    /// フォルダ、収録も含めるか
    var list: @Sendable (URL, Bool) -> ScreenshotListing = { ScreenshotFolder.recent(in: $0, includesVideos: $1) }
    /// フォルダを見張る（テストでは false にし、receive を直に呼ぶ）
    var watchesFolder = true
    var fileExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    var writeToPasteboard: ([ScreenshotItem]) -> Bool = { ShotFiles.write($0, to: .general) }
    var itemAt: (URL) -> ScreenshotItem? = { ScreenshotFolder.item(at: $0) }
    var openFile: (URL) -> Void = { NSWorkspace.shared.open($0) }
    var revealInFinder: (URL) -> Void = { NSWorkspace.shared.activateFileViewerSelecting([$0]) }
    var moveToTrash: (URL) async throws -> Void = { _ = try await NSWorkspace.shared.recycle([$0]) }
    var loadsThumbnails = true
    /// ポインタが入ってから広げるまで（通りすがりに広げない）。0 ならすぐ
    var expandDelay: TimeInterval = 0.2
    /// ポインタが出てから束に戻すまで。0 ならすぐ
    var collapseDelay: TimeInterval = 0.45
    /// 触らなくなってから、束を小さくするまで
    var shrinkDelay: TimeInterval = 10
    /// ボタンを押している（ドラッグしている間は束に戻さない）
    var isMouseDown: () -> Bool = { NSEvent.pressedMouseButtons != 0 }
    var isVoiceOverOn: () -> Bool = { NSWorkspace.shared.isVoiceOverEnabled }
    var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// 前に開いていたときのトレイ。起動して最初にフォルダを開けたときに、1回だけ戻す
    var memory: TrayMemory?
    /// トレイが変わった（次に開いたときのために覚えておく）
    var remember: (TrayMemory) -> Void = { _ in }
    private var remembered: TrayMemory?

    /// 隠す所を選んでからコピーする
    var onMask: ((ScreenshotItem) -> Void)?
    /// 新しく撮ったものを積んだ
    var onArrived: (() -> Void)?
    var onCopied: (([ScreenshotItem]) -> Void)?
    var onCopyFailed: (() -> Void)?
    var onTrashed: ((ScreenshotItem) -> Void)?
    var onTrashFailed: ((ScreenshotItem) -> Void)?
    /// フォルダを読めなくなった
    var onFolderLost: (() -> Void)?
    /// フォルダが消えた・動いた（許可から開き直す）
    var onFolderMoved: (() -> Void)?
    /// 知らせの「フォルダを選ぶ…」
    var onChooseFolder: (() -> Void)?
    /// トレイの右クリックから、しまった（戻し方を知らせる）
    var onPutAway: (() -> Void)?

    var items: [ScreenshotItem] { store.items }
    var isVisible: Bool { panel?.isVisible == true }
    var panelFrame: CGRect? { panel?.frame }

    init(thumbnails: ShotThumbnails? = nil) {
        self.thumbnails = thumbnails ?? ShotThumbnails()
        observe(NSApplication.didChangeScreenParametersNotification) { shelf in
            shelf.screen = nil
            shelf.layOut()
        }
        observe(.NSSystemClockDidChange) { $0.arrivals?.clockChanged(to: $0.now()) }
    }

    private func observe(_ name: Notification.Name, _ body: @escaping @MainActor (ShelfController) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { body(self) } }
        })
    }

    /// 設定とフォルダに合わせる。loss があれば、選び直してもらう（かディスクをつないでもらう）知らせを出す
    func apply(_ options: Options, folder: URL?, loss: FolderAccess.Loss?) {
        let old = self.options
        Log.shelf.debug("設定を反映 残す=\(options.isEnabled) フォルダ=\(folder != nil) 開けない=\(loss != nil)")
        let needsRestart = old.isEnabled != options.isEnabled || old.includesVideos != options.includesVideos || self.folder != folder
        self.options = options
        self.folder = folder
        store.corner = options.corner
        store.trashesOnClose = options.trashesOnClose
        if !options.shrinksWhenIdle { wake() }
        if loss != store.loss || old.isEnabled != options.isEnabled { report(loss) }
        if options.isEnabled {
            if let folder { settle(in: folder) }
        } else {
            memory = nil
            if old.isEnabled { store.items = [] } else if let folder { settle(in: folder) }
        }
        trim()
        dropOld()
        if needsRestart {
            // フォルダが動いただけなら、もう見たものを引き継ぐ（動いたことに気づくきっかけになった1枚を、見落とさない）
            let isMoved = old.isEnabled && old.includesVideos == options.includesVideos && folderNumber != nil && folderNumber == folder.flatMap(Self.number)
            let known = isMoved ? arrivals : nil
            stopWatching()
            if options.isEnabled, let folder { startWatching(folder, known: known) }
        }
        itemsChanged()
    }

    /// 開けないわけを知らせる。残す設定がオフなら、使えないカードを隠すだけにする。
    /// わけか設定が変わったときだけ呼ぶ（✕ で閉じたものを、確かめるたびに出し直さない）
    private func report(_ loss: FolderAccess.Loss?) {
        store.loss = loss
        store.isLossDismissed = !options.isEnabled
        if let loss, options.isEnabled { VoiceOver.announce(loss.title + " " + loss.detail) }
    }

    /// フォルダの許可とつなぐ: フォルダが変わったら合わせ、読めなくなった・動いたら許可のほうに伝える
    func connect(to access: FolderAccess, options: @escaping () -> Options) {
        access.onChange = { [weak self, weak access] in
            guard let access else { return }
            self?.apply(options(), folder: access.folder, loss: access.loss)
        }
        // 上のフォルダの名前が変わっただけなら、動いた先で開き直す
        onFolderLost = { [weak access] in access?.recheck() }
        onFolderMoved = { [weak self, weak access] in
            guard let self, let access else { return }
            // 同じ場所に作り直されたときも見張り直すように、一度外してから開き直す
            self.apply(options(), folder: nil, loss: nil)
            access.restore()
            self.apply(options(), folder: access.folder, loss: access.loss)
        }
    }

    /// 開けたフォルダに、積んだものを合わせる。
    /// 起動して最初なら、前に積んでいたものを戻す。フォルダが動いた・名前が変わっただけなら、動いた先のファイルに付け替える。
    /// 別のフォルダに替わったら、前のフォルダのものは読めなくなるので外す
    private func settle(in folder: URL) {
        if let memory {
            self.memory = nil
            store.items = memory.names.compactMap { itemAt(folder.appending(path: $0, directoryHint: .notDirectory)) }
            dropDuplicates()
            store.isPutAway = memory.isPutAway
            placedAt = memory.placedAt
        } else if let trayFolder, trayFolder != folder {
            store.items = store.items.compactMap { old in
                guard let new = itemAt(folder.appending(path: old.url.lastPathComponent, directoryHint: .notDirectory)),
                      abs(new.created.timeIntervalSince(old.created)) <= ScreenshotArrivals.tolerance else { return nil }
                thumbnails.rename(old.url, to: new.url)
                return new
            }
        }
        trayFolder = folder
    }

    /// 見張り始めの一覧を読み終えるまで待つ（テスト用）
    func waitUntilStarted() async { await startTask?.value }

    // MARK: - 見張る

    /// 今の一覧を読み、そこにあるものを「もう見たもの」として見張り始める
    private func startWatching(_ folder: URL, known: ScreenshotArrivals?) {
        let current = generation
        let since = now()
        let list = self.list
        let includesVideos = options.includesVideos
        let started = ProcessInfo.processInfo.systemUptime
        startTask = Task { [weak self] in
            // 数千枚あると見分ける準備にも時間がかかるので、一覧を読むのと一緒に裏で済ませる
            let ready = await Task.detached(priority: .utility) { () -> ScreenshotArrivals? in
                guard case .found(let items) = list(folder, includesVideos) else { return nil }
                if let known { return known.moved(to: items) }
                // 一覧を読んでいる間に撮ったものは、「もう見たもの」に入れない（すぐ後の scan で積む）
                let taken = since...since.addingTimeInterval(ProcessInfo.processInfo.systemUptime - started)
                return ScreenshotArrivals(existing: items.filter { !taken.contains($0.created) }, since: since)
            }.value
            guard let self, self.generation == current else { return }
            self.begin(with: ready, folder: folder)
        }
    }

    /// フォルダの番号（名前を変えても、動かしても変わらない）。ディスクが違うと同じ番号がありうるので、ディスクも持つ
    private struct FolderNumber: Equatable {
        let volume: String
        let file: UInt64
    }

    private static func number(of folder: URL) -> FolderNumber? {
        guard let values = try? folder.resourceValues(forKeys: [.fileIdentifierKey, .volumeURLKey]), let file = values.fileIdentifier, let volume = values.volume else { return nil }
        return FolderNumber(volume: volume.path(percentEncoded: false), file: file)
    }

    private func begin(with ready: ScreenshotArrivals?, folder: URL) {
        guard let ready else {
            onFolderLost?()
            return
        }
        arrivals = ready
        folderNumber = Self.number(of: folder)
        Log.shelf.debug("見張り始める")
        // 無くなったものは、すぐ後の scan で外す（ここで外すと、一覧を読む間に名前が変わったものまで外れる）
        itemsChanged()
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
        folderNumber = nil
    }

    /// フォルダの中身が変わったので、もう一度読む
    private func scan() {
        guard let folder else { return }
        guard !isScanning, !holdsScans else {
            rescanPending = true
            return
        }
        let current = generation
        let list = self.list
        let includesVideos = options.includesVideos
        isScanning = true
        scanTask = Task { [weak self] in
            func read() async -> ScreenshotListing { await Task.detached(priority: .userInitiated) { list(folder, includesVideos) }.value }
            var listing = await read()
            guard let self, self.generation == current else { return }
            if self.isMissing(from: listing) {
                listing = await read()
                guard self.generation == current else { return }
            }
            self.isScanning = false
            self.receive(listing)
            if self.rescanPending {
                self.rescanPending = false
                self.scan()
            }
        }
    }

    /// トレイの1枚が、前の場所にも、新しい一覧のどこにも無いか。
    /// 読んでいる最中に名前が変わると、前と後のどちらの名前でも載らないことがある。消えたとみなす前に、もう一度だけ読む
    private func isMissing(from listing: ScreenshotListing) -> Bool {
        guard case .found(let items) = listing else { return false }
        return store.items.contains { old in
            !fileExists(old.url) && !items.contains { $0.url == old.url || $0.isRenamed(from: old) }
        }
    }

    /// 今の一覧を受け取り、新しく撮ったものを上に積む。名前が変わったものは付け替え、無くなったものはトレイからも外す
    func receive(_ listing: ScreenshotListing) {
        guard case .found(let items) = listing else {
            onFolderLost?()
            return
        }
        // 残す設定がオフなら（arrivals が無い）、メニューから出したものを今の様子に合わせるだけで、新しいものは積まない
        let arrived = arrivals?.take(from: Array(items.prefix(Self.scanLimit))) ?? []
        follow(items)
        pruneMissing(listed: items)
        if !arrived.isEmpty {
            // もうトレイにある場所のもの（先にメニューから出した・同じ名前で撮り直した）は、上に積み直す
            store.items.removeAll { old in arrived.contains { $0.url == old.url } }
            store.items.insert(contentsOf: arrived.reversed(), at: 0)
            trim()
            comeToPointer()
            onArrived?()
            VoiceOver.announce(arrived.count == 1 ? tr("スクリーンショットをトレイに置きました") : tr("スクリーンショット %lld 枚をトレイに置きました", arrived.count))
        }
        itemsChanged()
        // 一度に何枚か届いたら、最後に撮ったもの。収録は入れない（長いファイルで、クリップボードの中身を入れ替えない）
        if options.copiesOnCapture, let newest = arrived.last(where: { !$0.isVideo }) { copy([newest]) }
    }

    /// トレイにあるものの名前が変わった・保存し直されたら、場所と順番を保って付け替える
    private func follow(_ items: [ScreenshotItem]) {
        for (index, old) in store.items.enumerated() {
            if let same = items.first(where: { $0.url == old.url }) {
                if same != old { store.items[index] = same }
            } else if let renamed = items.first(where: { $0.isRenamed(from: old) }), !fileExists(old.url) {
                thumbnails.rename(old.url, to: renamed.url)
                store.items[index] = renamed
            }
        }
        dropDuplicates()
    }

    /// 1枚を別の1枚の名前へ上書きで移すと、2枚が同じファイルを指す。上にあるほうだけを残す
    private func dropDuplicates() {
        var seen: Set<URL> = []
        let left = store.items.filter { seen.insert($0.url).inserted }
        if left.count != store.items.count { store.items = left }
    }

    /// メニューの「新しい○枚をトレイに並べる」。前に撮ったものを新しい順に並べる（トレイにあったものと入れ替える）
    func place(_ items: [ScreenshotItem]) {
        store.items = items
        store.newestPlaced = items.first?.date ?? .distantPast
        placedAt = now()
        trim()
        comeToPointer()
        itemsChanged()
    }

    /// しまってあれば出し、ポインタのある画面へ移す（広げて見ている間と、引っ張っている間は動かさない）
    private func comeToPointer() {
        store.isPutAway = false
        wake()
        if !store.isExpanded, !isMouseDown() { screen = nil }
    }

    /// 1枚を、隠した写し（か、元のファイル）と入れ替える。場所と順番はそのまま。新しく撮ったものとはみなさない
    func replace(_ old: ScreenshotItem, with url: URL) -> ScreenshotItem? {
        guard let new = itemAt(url) else { return nil }
        arrivals?.remember(new)
        store.items.removeAll { $0.url == new.url && $0.url != old.url }
        if let index = store.items.firstIndex(where: { $0.url == old.url }) {
            store.items[index] = new
        } else {
            store.items.insert(new, at: 0)
            trim()
        }
        itemsChanged()
        return new
    }

    /// 隠した写しを作っている間は、一覧を読まない（入れ替える前に、新しく撮ったものとして積まないように）
    var holdsScans = false {
        didSet {
            guard !holdsScans, rescanPending, !isScanning else { return }
            rescanPending = false
            scan()
        }
    }

    /// 残さない設定の収録と、残す数を超えた古いものを、トレイから外す（ファイルはそのまま）
    private func trim() {
        if !options.includesVideos, store.items.contains(where: \.isVideo) { store.items.removeAll(where: \.isVideo) }
        if store.items.count > options.limit { store.items = Array(store.items.prefix(options.limit)) }
    }

    /// 撮ってから（メニューから並べたものは、並べてから）1日たったものを、トレイから外す（ファイルはそのまま）。
    /// 広げて見ている間と、引っ張っている間は外さない
    func dropOld() {
        let limit = now().addingTimeInterval(-Self.lifetime)
        guard options.dropsOld, !store.isExpanded, !isMouseDown(), placedAt.map({ $0 <= limit }) ?? true else { return }
        let left = store.items.filter { $0.date > limit }
        guard left.count != store.items.count else { return }
        Log.shelf.debug("1日たったものを外す \(self.store.items.count - left.count)枚")
        store.items = left
        itemsChanged()
    }

    /// ファイルが無くなったもの（ゴミ箱に入れた・動かした）をトレイから外す。
    /// フォルダを開けない間は、ファイルが無いのか見えないだけなのかが分からないので、外さない。
    /// 読んだばかりの一覧（listed）にあるものも外さない。読んだ後に名前が変わっただけなら、次の一覧で付け替わる
    private func pruneMissing(listed: [ScreenshotItem] = []) {
        guard folder != nil else { return }
        let left = store.items.filter { item in fileExists(item.url) || listed.contains { $0.url == item.url } }
        if left.count != store.items.count { store.items = left }
    }

    /// 積んだものを変えた後: 画像を読み、出し直す
    private func itemsChanged() {
        let order = store.items.map(\.url)
        if order != lastOrder { (lastOrder, lastShift) = (order, uptime()) }
        showThumbnails()
        layOut()
    }

    private func showThumbnails() {
        if loadsThumbnails { thumbnails.show(store.items, for: .shelf) }
    }

    /// ファイルの今の様子に合わせ直す
    func refresh() {
        dropOld()
        if watchesFolder, folder != nil {
            scan()
        } else {
            pruneMissing()
            itemsChanged()
        }
    }

    // MARK: - 1枚ずつの操作

    /// カードをクリックした。並びが変わった直後は受けない（続けて押した ✕ の勢いで、ずれてきた1枚をコピーしない）
    func click(_ item: ScreenshotItem) {
        guard uptime() - lastShift >= Self.removeGuard else { return }
        copy([item])
    }

    /// 「○枚まとめて」をクリックした
    func clickAll() {
        guard uptime() - lastShift >= Self.removeGuard else { return }
        copy(inOrderTaken)
    }

    /// クリップボードに入れる。トレイには残す
    func copy(_ items: [ScreenshotItem]) {
        if writeToPasteboard(items) {
            onCopied?(items)
        } else {
            onCopyFailed?()
            refresh()
        }
    }

    /// まとめて渡すときの順（撮った順。手順を続けて撮ったものが、逆さに並ばないように）
    private var inOrderTaken: [ScreenshotItem] { store.items.filter { fileExists($0.url) }.reversed() }

    /// いつものアプリ（プレビューなど）で開く
    func open(_ item: ScreenshotItem) { openFile(item.url) }

    /// トレイから外す（ファイルはそのまま）
    func remove(_ item: ScreenshotItem) {
        store.items.removeAll { $0.url == item.url }
        itemsChanged()
    }

    /// すべてトレイから外して隠す（ファイルはそのまま）
    func clearAll() {
        store.items = []
        itemsChanged()
    }

    func reveal(_ item: ScreenshotItem) { revealInFinder(item.url) }

    /// ✕ を押した。設定に合わせて、トレイから外すだけか、ファイルもゴミ箱に入れる
    @discardableResult
    func close(_ item: ScreenshotItem) -> Task<Void, Never>? {
        // 並びが変わった直後は、ポインタの下に別の1枚がずれてきている。続けて押した勢いで、それまで消さない
        // 広がった直後も同じ（低い画面では、束を押したつもりの所に ✕ が来る）
        guard uptime() - max(lastShift, lastSpread) >= (options.trashesOnClose ? Self.closeGuard : Self.removeGuard) else { return nil }
        guard options.trashesOnClose else {
            remove(item)
            return nil
        }
        return Task { await trash(item) }
    }

    /// ゴミ箱に入れ、トレイから外す。入れている途中のものをもう一度頼まれても、何もしない
    func trash(_ item: ScreenshotItem) async {
        guard trashing.insert(item.url).inserted else { return }
        defer { trashing.remove(item.url) }
        do {
            try await moveToTrash(item.url)
            remove(item)
            onTrashed?(item)
        } catch {
            Log.shelf.error("ゴミ箱に入れられない \(Log.code(error), privacy: .public)")
            onTrashFailed?(item)
        }
    }

    // MARK: - しまう・出す

    /// 中身を持ったまま隠す。次に撮ったときか、bringBack で戻る
    func putAway() {
        store.isPutAway = true
        layOut()
    }

    func bringBack() {
        comeToPointer()
        // しまっている間に保存し直されたものが、古い絵のままにならないように
        itemsChanged()
    }

    /// 読めない知らせを閉じる。理由が変わるまで、もう出さない（メニューには残る）
    func dismissProblem() {
        store.isLossDismissed = true
        layOut()
    }

    // MARK: - 束と、広げたところ

    /// ポインタが入った（少し待って広げる）・出た（少し待って束に戻す）
    func pointerInside(_ inside: Bool) {
        hoverTimer?.invalidate()
        hoverTimer = nil
        let delay = inside ? expandDelay : collapseDelay
        if delay > 0 { settleHover(inside, after: delay) } else { hoverSettled(inside) }
    }

    private func settleHover(_ inside: Bool, after delay: TimeInterval, afterPress: Bool = false) {
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hoverSettled(inside, afterPress: afterPress) }
        }
        // 右クリックのメニューを開いている間（.eventTracking）は束に戻さない
        RunLoop.main.add(timer, forMode: .default)
        hoverTimer = timer
    }

    private func hoverSettled(_ inside: Bool, afterPress: Bool = false) {
        hoverTimer = nil
        // 押している間に並べ替えると、クリックが取り消され、引き出したカードが消える。離してから確かめ直す
        if isMouseDown() {
            settleHover(inside, after: max(inside ? expandDelay : collapseDelay, 0.05), afterPress: true)
            return
        }
        let isOver = panel?.frame.contains(mouseLocation()) == true
        // 見張り直したときに、前の見張りの「出た」が遅れて届くことがある。まだ上にあるなら閉じず、本当に出るまで確かめ直す
        if !inside, isOver, store.isExpanded {
            canvas?.watchPointer()
            settleHover(false, after: max(collapseDelay, 0.05))
            return
        }
        // 引っ張ってよそで離したなら、出たという知らせがまだでも広げない
        setExpanded(inside && (!afterPress || isOver))
    }

    /// 広げる（先にパネルを大きくしてから並べる）・束に戻す（重ねる動きを見せてからパネルを小さくする）
    func setExpanded(_ expanded: Bool) {
        fitWork?.cancel()
        fitWork = nil
        guard expanded != store.isExpanded, !store.items.isEmpty || !expanded else {
            layOut()
            return
        }
        if expanded {
            wake()
            store.isExpanded = true
            lastSpread = uptime()
            // 広げて見るときに、保存し直されたものが古い絵のままにならないように
            itemsChanged()
            return
        }
        preview.fadeOut()
        animate { store.isExpanded = false }
    }

    /// 中身を先に小さくして見せ、終わってからパネルを合わせる（先にパネルを小さくすると、動きが切れる）
    private func animate(_ change: () -> Void) {
        store.reducesMotion = reducesMotion()
        withAnimation(store.reducesMotion ? nil : .snappy(duration: Self.collapseAnimation), change)
        guard collapseDelay > 0 else {
            layOut()
            return
        }
        fitLater()
    }

    /// 動きが終わるころに、パネルを中身に合わせる
    private func fitLater() {
        fitWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.fitWork = nil
                self?.layOut(hasSettled: true)
            }
        }
        fitWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.collapseAnimation, execute: work)
    }

    // MARK: - 触らない間は小さく

    /// 元の大きさに戻し、触らない間を初めから数える
    private func wake() {
        idleTimer?.invalidate()
        idleTimer = nil
        store.isShrunk = false
    }

    /// 束を出している間だけ数える。数えている途中なら、そのまま続ける
    private func countIdle() {
        guard options.shrinksWhenIdle, store.showsTray, !store.showsList, !store.isShrunk else {
            idleTimer?.invalidate()
            idleTimer = nil
            return
        }
        guard idleTimer == nil else { return }
        let timer = Timer(timeInterval: shrinkDelay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.shrink() }
        }
        timer.tolerance = shrinkDelay / 10
        // 右クリックのメニューを開いている間（.eventTracking）は小さくしない
        RunLoop.main.add(timer, forMode: .default)
        idleTimer = timer
    }

    private func shrink() {
        idleTimer = nil
        // 束から引っ張っている間と、ポインタが乗っている間は待つ
        guard !isMouseDown(), panel?.frame.contains(mouseLocation()) != true else {
            countIdle()
            return
        }
        animate { store.isShrunk = true }
    }

    // MARK: - 大きく見せる

    /// 広げたところで、乗せている1枚が変わった。frame はトレイの左上から数えた枠
    private func hover(_ item: ScreenshotItem?, _ frame: CGRect) {
        guard let item, let canvasFrame, isVisible, let screen, !isMouseDown() else {
            preview.fadeOut()
            return
        }
        let card = CGRect(x: canvasFrame.minX + frame.minX, y: canvasFrame.maxY - frame.maxY, width: frame.width, height: frame.height)
        preview.show(item, beside: card, corner: options.corner, in: screen)
    }

    // MARK: - 出す・隠す

    private func layOut(hasSettled: Bool = false) {
        if store.items.isEmpty { store.isPutAway = false }
        saveMemory()
        guard store.showsProblem || store.showsTray else {
            hide()
            return
        }
        let panel = self.panel ?? makePanel()
        // 出すときに、ポインタのある画面を選ぶ。出している間は動かさず、使える範囲（Dock の大きさなど）だけを見直す
        let screens = self.screens()
        if !panel.isVisible { screen = nil }
        screen = screens.first { $0.frame == screen?.frame } ?? ScreenGeometry.containing(mouseLocation(), in: screens)
        guard let screen else { return }
        store.now = now()
        store.reducesMotion = reducesMotion()
        store.fit = Layout.fit(store.items.count, screenHeight: screen.visibleFrame.height)
        store.staysExpanded = isVoiceOverOn()
        // 知らせがあれば、先に見せる（積んだものは、読めるようになったらまた見せる）
        let size = store.showsProblem ? Layout.problemPanelSize
            : store.showsList ? Layout.listSize(store.fit)
            : store.isShrunk ? Layout.shrunkPileSize(count: store.items.count)
            : Layout.pileSize(count: store.items.count)
        Log.shelf.debug("出す \(self.store.items.count)枚 \(Int(size.width))x\(Int(size.height))")
        canvas?.fit(size: Layout.canvasSize(in: screen), corner: options.corner)
        let frame = Layout.frame(size: size, corner: options.corner, in: screen)
        if !hasSettled, !store.reducesMotion, store.showsList, panel.isVisible, frame != panel.frame, panel.frame.contains(frame) {
            // 広げたまま外した。詰める動きが終わるまで縮めない（先に縮めると、上の1枚が切れる）
            fitLater()
        } else {
            panel.setFrame(frame, display: true)
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
        locatePointer(in: panel.frame)
        startRefreshing()
        countIdle()
    }

    /// 中身を置く面の、画面での枠
    private var canvasFrame: CGRect? {
        guard let panel, let canvas else { return nil }
        return ShelfCanvas.frame(size: canvas.size, corner: canvas.corner, in: panel.frame)
    }

    /// 窓が伸び縮みすると、ポインタが止まっていても、乗っているかどうかが変わる。
    /// 直さないと、同じ所で続けて押した ✕ が効かない
    private func locatePointer(in frame: CGRect) {
        let mouse = mouseLocation()
        let point = canvasFrame.flatMap { frame.contains(mouse) ? CGPoint(x: mouse.x - $0.minX, y: $0.maxY - mouse.y) : nil }
        if store.pointer != point { store.pointer = point }
    }

    /// 次に開いたときのために覚える（前のものを戻す前に、空で上書きしない）
    private func saveMemory() {
        guard memory == nil else { return }
        let current = TrayMemory(names: store.items.map(\.url.lastPathComponent), isPutAway: store.isPutAway, placedAt: store.items.isEmpty ? nil : placedAt)
        guard current != remembered else { return }
        remembered = current
        remember(current)
    }

    private func hide() {
        if isVisible { Log.shelf.debug("隠す") }
        panel?.orderOut(nil)
        screen = nil
        hoverTimer?.invalidate()
        hoverTimer = nil
        fitWork?.cancel()
        fitWork = nil
        wake()
        preview.hide()
        store.isExpanded = false
        store.pointer = nil
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    /// 1枚を引っ張り始める（テストで差し替える）
    lazy var dragItem: (ScreenshotItem, CGRect, NSView, NSEvent) -> Void = { [weak self] item, frame, view, event in
        FileDrag.begin((item, self?.thumbnails.images[item.url]), at: frame, radius: ShelfView.cardRadius, from: view, event: event)
    }

    /// まとめて引っ張り始める（テストで差し替える）
    lazy var beginDrag: ([ScreenshotItem], NSView, NSEvent) -> Void = { [weak self] items, view, event in
        FileDrag.begin(items.map { ($0, self?.thumbnails.images[$0.url]) }, from: view, event: event)
    }

    private func makePanel() -> ShelfPanel {
        let panel = ShelfPanel()
        // 引っ張る先や、右クリックのメニューを覆わない
        panel.onPress = { [weak self] in self?.preview.hide() }
        let hosting = ShelfHostingView(rootView: ShelfView(store: store, thumbnails: thumbnails, actions: ShelfActions(
            copy: { [weak self] in self?.click($0) },
            copyAll: { [weak self] in self?.clickAll() },
            open: { [weak self] in self?.open($0) },
            close: { [weak self] in self?.close($0) },
            remove: { [weak self] in self?.remove($0) },
            reveal: { [weak self] in self?.reveal($0) },
            trash: { [weak self] item in Task { await self?.trash(item) } },
            dragItem: { [weak self] in self?.dragItem($0, $1, $2, $3) },
            dragAll: { [weak self] view, event in
                guard let self else { return }
                self.beginDrag(self.inOrderTaken, view, event)
            },
            hover: { [weak self] in self?.hover($0, $1) },
            mask: { [weak self] in
                self?.preview.hide()
                self?.onMask?($0)
            },
            expand: { [weak self] in self?.setExpanded(true) },
            clearAll: { [weak self] in self?.clearAll() },
            putAway: { [weak self] in self?.putAway(); self?.onPutAway?() },
            dismissProblem: { [weak self] in self?.dismissProblem() },
            chooseFolder: { [weak self] in self?.onChooseFolder?() }
        )))
        hosting.sizingOptions = []
        hosting.onPointerInside = { [weak self] in self?.pointerInside($0) }
        hosting.onPointerMoved = { [weak self] point in
            guard let self else { return }
            guard let point else {
                // 「出た」が遅れて届いただけなら、乗せている1枚をそのままにする
                if let panel = self.panel { locatePointer(in: panel.frame) }
                return
            }
            if store.pointer != point { store.pointer = point }
        }
        let canvas = ShelfCanvas(hosting)
        panel.contentView = canvas
        self.canvas = canvas
        self.panel = panel
        return panel
    }

    /// 出している間、「何分前」を新しくし、ファイルの今の様子に合わせる
    private func startRefreshing() {
        guard refreshTimer == nil else { return }
        let timer = Timer(timeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = Self.refreshInterval / 5
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }
}
