import AppKit
import Observation
import ScreenCaptureKit

/// 画面収録の許可。なぞって撮るときだけに要る（トレイは、許可が無くても使える）
@MainActor
@Observable
final class ScreenPermission {
    private(set) var isAllowed: Bool
    // 差し替えられるもの（テスト）
    @ObservationIgnored var check: () -> Bool
    /// macOS の許可の画面を出す（出るのは初めの1回だけ）
    @ObservationIgnored var request: () -> Void = { CGRequestScreenCaptureAccess() }
    @ObservationIgnored var onChange: (() -> Void)?
    /// 許可されたかを確かめる間と回数（システム設定で許可しても、知らせは来ない）
    @ObservationIgnored var interval: TimeInterval = 2
    static let attempts = 150
    @ObservationIgnored private var waiting: Task<Void, Never>?

    init(check: @escaping () -> Bool = { CGPreflightScreenCaptureAccess() }) {
        self.check = check
        isAllowed = check()
    }

    /// システム設定から戻ってきたときなどに、確かめ直す
    func refresh() {
        let now = check()
        guard now != isAllowed else { return }
        isAllowed = now
        onChange?()
    }

    /// 使う人が、なぞって撮る設定をオンにした。許可が無ければ求める
    func ask() {
        refresh()
        guard !isAllowed else { return }
        request()
        wait()
    }

    /// 許可されるまで、しばらく確かめ続ける
    private func wait() {
        waiting?.cancel()
        waiting = Task { [weak self] in
            for _ in 0..<Self.attempts {
                guard let interval = self?.interval else { return }
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled, let self else { return }
                self.refresh()
                if self.isAllowed { return }
            }
        }
    }

    func openSystemSettings() {
        wait()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
    }
}

/// なぞって撮る: ポインタの動きを受け取って Trace に渡し、幕を出し、離したら撮る。
/// 使う許可は画面収録だけ。どのキーを押したかは見ない（分かるのは、修飾キーの今の状態と、キーが押された時刻だけ）
@MainActor
final class Tracer {
    /// 撮るときに押しておくキー（2026-12-26 に所有者が決めた）
    static let heldKeys: NSEvent.ModifierFlags = [.option, .command]
    /// 増えたらやめるキー
    static let otherKeys: NSEvent.ModifierFlags = [.control, .shift]

    /// 撮った画像と、画面の倍率
    var onShot: ((CGImage, CGFloat) async -> Void)?
    /// 撮れなかった
    var onFailed: (() -> Void)?
    // 差し替えられるもの（テスト）
    var capture: (Trace.Area) async throws -> CGImage = { try await Tracer.captureScreen($0) }

    private var trace = Trace(at: .zero, time: 0)
    private var monitors: [Any] = []
    private var activity: (any NSObjectProtocol)?
    private var shade: TraceShade?
    private var timer: Timer?
    private var shooting: Task<Void, Never>?

    /// オンの間だけ、ポインタの動きを受け取る
    var isOn = false {
        didSet {
            guard isOn != oldValue else { return }
            Log.app.notice("なぞって撮る \(self.isOn ? "オン" : "オフ", privacy: .public)")
            isOn ? start() : stop()
        }
    }

    private func start() {
        trace = Trace(at: NSEvent.mouseLocation, time: ProcessInfo.processInfo.systemUptime)
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        // 短いクリックは、届いたときにはもう指が離れている。今の状態だけでなく、知らせの種類でも見る
        let receive = { [weak self] (event: NSEvent) in
            let isButton = event.type != .mouseMoved
            MainActor.assumeIsolated { self?.feed(isButton: isButton) }
        }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: receive) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { receive($0); return $0 }) { monitors.append(monitor) }
        // 窓を出していなくても、知らせとタイマーを遅らせない（App Nap）。Mac が眠るのは妨げない
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Watching for the capture gesture")
    }

    private func stop() {
        handle(trace.abandon())
        watch(false)
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func feed(isButton: Bool = false) {
        guard isOn else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let flags = NSEvent.modifierFlags
        let isHeld = flags.isSuperset(of: Self.heldKeys)
        guard isHeld || trace.isWatching else {
            trace.rest(at: NSEvent.mouseLocation, time: now)
            return
        }
        func time(of type: CGEventType) -> TimeInterval { now - CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type) }
        handle(trace.feed(.init(
            at: NSEvent.mouseLocation, time: now, isHeld: isHeld, hasOther: !flags.isDisjoint(with: Self.otherKeys),
            flagsAt: time(of: .flagsChanged), keyAt: time(of: .keyDown),
            isButtonDown: isButton || NSEvent.pressedMouseButtons != 0, screens: NSScreen.screens.map(Trace.Screen.init)
        )))
        watch(trace.isWatching)
    }

    func handle(_ output: Trace.Output) {
        switch output {
        case .none:
            break
        case .begin(let area):
            shade = TraceShade(area)
            shade?.open()
        case .update(let area):
            shade?.show(area)
        case .cancel(let reason):
            Log.app.debug("なぞるのをやめた \(reason.rawValue, privacy: .public)")
            shade?.close()
            shade = nil
        case .shoot(let area):
            shade?.show(area)
            shade?.leaveEdge()
            shoot(area, shade)
            shade = nil
        }
    }

    /// 動きが止まると、キーを離したことは届かない。押している間だけ、自分で見に行く
    private func watch(_ isWatching: Bool) {
        guard isWatching != (timer != nil) else { return }
        timer?.invalidate()
        timer = nil
        guard isWatching else { return }
        let timer = Timer(timeInterval: 1 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.feed() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// 前の1枚が済んでから撮る。続けて撮っても、順番が入れ替わらない
    private func shoot(_ area: Trace.Area, _ shade: TraceShade?) {
        shooting = Task { [before = shooting] in
            await before?.value
            do {
                let image = try await capture(area)
                shade?.close()
                await onShot?(image, area.screen.scale)
            } catch {
                Log.app.error("撮れない \(Log.code(error), privacy: .public)")
                shade?.close()
                onFailed?()
            }
        }
    }

    /// 撮り終えるまで待つ（テスト用）
    func waitUntilShot() async { await shooting?.value }

    /// 自分の窓（トレイ・知らせ・幕）を除いて撮る
    private static func captureScreen(_ area: Trace.Area) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == area.screen.id }) else { throw CocoaError(.featureUnsupported) }
        let own = content.applications.filter { $0.processID == getpid() }
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = area.source
        configuration.width = area.pixelWidth
        configuration.height = area.pixelHeight
        configuration.showsCursor = false
        return try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(display: display, excludingApplications: own, exceptingWindows: []), configuration: configuration
        )
    }
}

extension Trace.Screen {
    @MainActor
    init(_ screen: NSScreen) {
        self.init(id: screen.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID ?? 0, frame: screen.frame, scale: screen.backingScaleFactor)
    }
}
