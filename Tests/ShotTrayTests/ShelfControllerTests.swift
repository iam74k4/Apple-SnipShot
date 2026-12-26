import AppKit
@testable import ShotTray
import Testing

/// トレイ: 新しく撮ったものだけを積む・残す・外す・置き場所
@MainActor
@Suite struct ShelfControllerTests {
    private let screen = ScreenGeometry(frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 70, width: 1440, height: 805))
    private let folder = URL(filePath: "/tmp/shots", directoryHint: .isDirectory)
    private let start = Date(timeIntervalSince1970: 50_000)

    final class Log: @unchecked Sendable {
        var listing = ScreenshotListing.found([])
        var written: [ScreenshotItem] = []
        var trashed: [URL] = []
        var missing: Set<URL> = []
        var lost = 0
        var trashFailed = 0
        var canTrash = true
    }

    private func shot(_ number: Int) -> ScreenshotItem {
        ScreenshotItem(url: folder.appending(path: "Screenshot \(number).png"), date: start.addingTimeInterval(TimeInterval(number)))
    }

    private func shots(_ numbers: ClosedRange<Int>) -> [ScreenshotItem] { numbers.reversed().map(shot) }

    private func makeShelf(existing: [ScreenshotItem] = []) -> (ShelfController, Log) {
        let log = Log()
        log.listing = .found(existing)
        let shelf = ShelfController()
        let (screen, start) = (self.screen, self.start)
        shelf.screens = { [screen] }
        shelf.mouseLocation = { CGPoint(x: 700, y: 400) }
        shelf.now = { start }
        shelf.list = { _, _ in log.listing }
        shelf.watchesFolder = false
        shelf.loadsThumbnails = false
        shelf.fileExists = { !log.missing.contains($0) }
        shelf.writeToPasteboard = { log.written.append($0); return true }
        shelf.revealInFinder = { _ in }
        shelf.moveToTrash = {
            guard log.canTrash else { throw CocoaError(.fileWriteNoPermission) }
            log.trashed.append($0)
        }
        shelf.onFolderLost = { log.lost += 1 }
        shelf.onTrashFailed = { _ in log.trashFailed += 1 }
        (shelf.expandDelay, shelf.collapseDelay) = (0, 0)
        shelf.isMouseDown = { false }
        shelf.isVoiceOverOn = { false }
        return (shelf, log)
    }

    private func started(existing: [ScreenshotItem] = [], _ options: ShelfController.Options = .init()) async -> (ShelfController, Log) {
        let (shelf, log) = makeShelf(existing: existing)
        shelf.apply(options, folder: folder, isLost: false)
        await shelf.waitUntilStarted()
        return (shelf, log)
    }

    private func finish(_ shelf: ShelfController) { shelf.apply(.init(isEnabled: false), folder: nil, isLost: false) }

    @Test func showsOnlyWhatIsTakenAfterStarting() async {
        let old = shot(-900)
        let (shelf, _) = await started(existing: [old])
        #expect(!shelf.isVisible)
        shelf.receive(.found([shot(4), old]))
        #expect(shelf.items == [shot(4)])
        #expect(shelf.isVisible)
        finish(shelf)
        #expect(shelf.items.isEmpty)
        #expect(!shelf.isVisible)
    }

    @Test func keepsTheNewestUpToTheLimit() async {
        let (shelf, _) = await started()
        for last in 1...7 { shelf.receive(.found(shots(1...last))) }
        #expect(shelf.items == shots(3...7))
        // 残す数を減らすと、その場で古いものから外れる
        shelf.apply(.init(limit: 3), folder: folder, isLost: false)
        #expect(shelf.items == shots(5...7))
        finish(shelf)
    }

    @Test func copyingKeepsItAndRemovingNeverTouchesTheFile() async {
        let (shelf, log) = await started()
        shelf.receive(.found(shots(1...2)))
        shelf.copy(shot(1))
        #expect(log.written == [shot(1)])
        #expect(shelf.items == shots(1...2))
        shelf.remove(shot(2))
        #expect(shelf.items == [shot(1)])
        shelf.clearAll()
        #expect(!shelf.isVisible)
        #expect(log.trashed.isEmpty)
        // 空にした後も、次に撮ったものは積む。外したものは戻らない
        shelf.receive(.found(shots(1...3)))
        #expect(shelf.items == [shot(3)])
        finish(shelf)
    }

    @Test func trashingRemovesItOnlyWhenItWorked() async {
        let (shelf, log) = await started()
        shelf.receive(.found(shots(1...2)))
        await shelf.trash(shot(2))
        #expect(log.trashed == [shot(2).url])
        #expect(shelf.items == [shot(1)])
        log.canTrash = false
        await shelf.trash(shot(1))
        #expect(log.trashFailed == 1)
        #expect(shelf.items == [shot(1)])
        finish(shelf)
    }

    @Test func dropsFilesThatAreGone() async {
        let (shelf, log) = await started()
        shelf.receive(.found(shots(1...2)))
        log.missing = [shot(1).url]
        shelf.receive(.found([shot(2)]))
        #expect(shelf.items == [shot(2)])
        finish(shelf)
    }

    /// 広げると上へ伸び、離すと束に戻る。下の端と、選んだ隅は動かない
    @Test(arguments: ShelfCorner.allCases) func growsUpwardFromItsCorner(_ corner: ShelfCorner) async throws {
        let (shelf, _) = await started(.init(corner: corner))
        shelf.receive(.found(shots(1...3)))
        let pile = try #require(shelf.panelFrame)
        shelf.pointerInside(true)
        let list = try #require(shelf.panelFrame)
        #expect(list.height > pile.height)
        #expect(list.minY == pile.minY)
        #expect(list.minX == pile.minX)
        #expect(corner == .right ? pile.maxX > 1400 : pile.minX < 40)
        shelf.pointerInside(false)
        #expect(shelf.panelFrame == pile)
        finish(shelf)
    }

    @Test func staysOpenWhileDragging() async {
        let (shelf, _) = await started()
        shelf.receive(.found(shots(1...2)))
        shelf.pointerInside(true)
        shelf.isMouseDown = { true }
        shelf.collapseDelay = 60
        shelf.pointerInside(false)
        #expect(shelf.store.isExpanded)
        finish(shelf)
    }

    /// メニューの「トレイに出す」は、残す設定がオフでも使える
    @Test func placesRecentShotsEvenWhenOff() async {
        let (shelf, _) = makeShelf()
        shelf.apply(.init(isEnabled: false), folder: folder, isLost: false)
        shelf.place(shots(1...6))
        #expect(shelf.items == shots(2...6))
        #expect(shelf.isVisible)
        shelf.clearAll()
        #expect(!shelf.isVisible)
    }

    @Test func asksForTheFolderAgainWhenItIsLost() async {
        let (shelf, log) = makeShelf()
        log.listing = .unreadable
        shelf.apply(.init(), folder: folder, isLost: false)
        await shelf.waitUntilStarted()
        #expect(log.lost == 1)
        shelf.apply(.init(), folder: nil, isLost: true)
        #expect(shelf.isVisible)
        #expect(shelf.store.hasProblem)
        // オフなら知らせも出さない
        finish(shelf)
        shelf.apply(.init(isEnabled: false), folder: nil, isLost: true)
        #expect(!shelf.isVisible)
    }

    /// 本物のフォルダを見張り、撮った（ファイルが増えた）ものを積む
    @Test func watchesARealFolder() async throws {
        let real = FileManager.default.temporaryDirectory.appending(path: "ShotTrayWatch-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: real) }
        try Data().write(to: real.appending(path: "Screenshot old.png"))
        let shelf = ShelfController()
        let screen = self.screen
        shelf.screens = { [screen] }
        shelf.loadsThumbnails = false
        shelf.apply(.init(), folder: real, isLost: false)
        await shelf.waitUntilStarted()
        try Data().write(to: real.appending(path: "Screenshot new.png"))
        for _ in 0..<50 where shelf.items.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        #expect(shelf.items.map(\.url.lastPathComponent) == ["Screenshot new.png"])
        finish(shelf)
    }
}

@Suite struct ShelfLayoutTests {
    @Test func showsOnlyAsManyAsFitOnTheScreen() {
        #expect(ShelfLayout.visibleCount(5, screenHeight: 1000) == 5)
        #expect(ShelfLayout.visibleCount(5, screenHeight: 560) == 3)
        #expect(ShelfLayout.visibleCount(5, screenHeight: 100) == 1)
    }

    @Test func picksTheScreenUnderThePointerOrTheNearest() {
        let left = ScreenGeometry(frame: CGRect(x: 0, y: 0, width: 100, height: 100), visibleFrame: .zero)
        let right = ScreenGeometry(frame: CGRect(x: 100, y: 0, width: 100, height: 100), visibleFrame: .zero)
        #expect(ScreenGeometry.containing(CGPoint(x: 150, y: 50), in: [left, right]) == right)
        #expect(ScreenGeometry.containing(CGPoint(x: -40, y: 50), in: [left, right]) == left)
        #expect(ScreenGeometry.containing(.zero, in: []) == nil)
    }
}

/// 本物のフォルダの名前を変えた・消したとき（許可から開き直すところまで、アプリと同じつなぎ方で）
@MainActor
@Suite struct MovedFolderTests {
    @Test func followsARenamedFolderAndNoticesADeletedOne() async throws {
        let base = FileManager.default.temporaryDirectory.appending(path: "ShotTrayMove-\(UUID().uuidString)", directoryHint: .isDirectory)
        let folder = base.appending(path: "before", directoryHint: .isDirectory), moved = base.appending(path: "after", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "ShotTrayTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: base) }
        let access = FolderAccess(defaults: defaults, makeBookmark: { try $0.bookmarkData() }, resolveBookmark: {
            var isStale = false
            return (try URL(resolvingBookmarkData: $0, bookmarkDataIsStale: &isStale), isStale)
        })
        let shelf = ShelfController()
        shelf.loadsThumbnails = false
        shelf.connect(to: access) { .init() }
        #expect(access.adopt(folder))
        await shelf.waitUntilStarted()
        try Data().write(to: folder.appending(path: "Screenshot 1.png"))
        try await eventually { shelf.items.count == 1 }

        try FileManager.default.moveItem(at: folder, to: moved)
        try await eventually { shelf.items.isEmpty && !shelf.isVisible }
        #expect(access.folder?.lastPathComponent == "after")
        await shelf.waitUntilStarted()
        try Data().write(to: moved.appending(path: "Screenshot 2.png"))
        try await eventually { shelf.items.map(\.url.lastPathComponent) == ["Screenshot 2.png"] }

        try FileManager.default.removeItem(at: moved)
        try await eventually { access.isLost && shelf.store.hasProblem }
        shelf.apply(.init(isEnabled: false), folder: nil, isLost: false)
    }

    private func eventually(_ condition: () -> Bool) async throws {
        for _ in 0..<40 where !condition() { try await Task.sleep(for: .milliseconds(100)) }
        #expect(condition())
    }
}
