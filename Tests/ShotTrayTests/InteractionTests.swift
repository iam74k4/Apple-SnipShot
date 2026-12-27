import AppKit
@testable import ShotTray
import SwiftUI
import Testing

/// 本物の窓に、マウスの出来事を送って確かめる（窓は画面の外に置くので、見えない）
@MainActor
@Suite(.serialized) struct InteractionTests {
    private let shots = (1...2).map { ScreenshotItem(url: URL(filePath: "/tmp/Screenshot \($0).png"), date: Date(timeIntervalSince1970: TimeInterval($0))) }

    final class Log { var copied: [ScreenshotItem] = []; var dragged: [ScreenshotItem] = [] }

    private func makeShelf() -> (ShelfController, Log) {
        _ = NSApplication.shared
        let log = Log(), shelf = ShelfController()
        shelf.screens = { [hiddenScreen] }
        shelf.loadsThumbnails = false
        shelf.fileExists = { _ in true }
        shelf.isVoiceOverOn = { false }
        shelf.writeToPasteboard = { log.copied.append($0); return true }
        // 空のものを渡すので、何も落とされない
        shelf.dragItem = { log.dragged.append($0); return NSItemProvider() }
        return (shelf, log)
    }

    private func send(_ type: NSEvent.EventType, at point: CGPoint, to window: NSWindow) throws {
        let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        NSApp.sendEvent(event)
    }

    private func settle(_ milliseconds: Int = 350) async throws { try await Task.sleep(for: .milliseconds(milliseconds)) }

    /// 束のいちばん上（新しい1枚）を、前面でないままの1回のクリックでコピーする
    @Test func clickingThePileCopiesTheNewest() async throws {
        let (shelf, log) = makeShelf()
        shelf.place(shots.reversed())
        try await settle()
        let panel = try #require(shelf.panel)
        let center = CGPoint(x: panel.frame.width / 2, y: 70)
        try send(.leftMouseDown, at: center, to: panel)
        try await settle(60)
        try send(.leftMouseUp, at: center, to: panel)
        try await settle()
        #expect(log.copied == [shots[1]])
        #expect(log.dragged.isEmpty)
        #expect(shelf.items.count == 2)
        shelf.clearAll()
    }

    private func click(_ point: CGPoint, in panel: NSWindow, whilePressed: () async throws -> Void = {}) async throws {
        try send(.leftMouseDown, at: point, to: panel)
        try await settle(60)
        try await whilePressed()
        try send(.leftMouseUp, at: point, to: panel)
        try await settle()
    }

    /// 束の下のほうへポインタを運ぶと、広がったあとは時刻の札の上になる。そこを押してもコピーする。札の横も同じ
    @Test(arguments: [CGPoint(x: 114, y: 26), CGPoint(x: 114, y: 32), CGPoint(x: 114, y: 41), CGPoint(x: 30, y: 30)])
    func clickingAnywhereOnTheNewestCardCopiesIt(_ point: CGPoint) async throws {
        let (shelf, log) = makeShelf()
        shelf.place(shots.reversed())
        shelf.setExpanded(true)
        try await settle()
        try await click(point, in: try #require(shelf.panel))
        #expect(log.copied == [shots[1]])
        shelf.clearAll()
    }

    /// ✕ のすぐ外を押し損ねても、コピーしない（クリップボードを書き換えない）
    @Test func missingTheCloseButtonDoesNotCopy() async throws {
        let (shelf, log) = makeShelf()
        shelf.place(shots.reversed())
        shelf.setExpanded(true)
        try await settle()
        let card = CGPoint(x: ShelfLayout.outer + ShelfLayout.padding, y: ShelfLayout.outer + ShelfLayout.padding + shelf.store.fit.itemHeight)
        for point in [CGPoint(x: card.x - 6, y: card.y - 24), CGPoint(x: card.x + 24, y: card.y + 5)] {
            try await click(point, in: try #require(shelf.panel))
        }
        #expect(log.copied.isEmpty && shelf.items.count == 2)
        shelf.clearAll()
    }

    /// 押している間は広げない（広げると、クリックが取り消される）。離したら広げる
    @Test func pressingWhileThePileIsAboutToSpreadStillCopies() async throws {
        let (shelf, log) = makeShelf()
        var isDown = false
        shelf.isMouseDown = { isDown }
        shelf.place(shots.reversed())
        try await settle()
        let frame = try #require(shelf.panel).frame
        shelf.mouseLocation = { CGPoint(x: frame.minX + 114, y: frame.minY + 32) }
        shelf.pointerInside(true)
        isDown = true
        try await click(CGPoint(x: 114, y: 32), in: try #require(shelf.panel)) {
            try await settle(300)
            #expect(!shelf.store.isExpanded)
            isDown = false
        }
        #expect(log.copied == [shots[1]])
        #expect(shelf.store.isExpanded)
        shelf.clearAll()
    }

    /// 束に入ってすぐつかみ、よそへ引っ張って離したら、広げない
    @Test func releasingADragElsewhereDoesNotSpreadThePile() async throws {
        let (shelf, _) = makeShelf()
        var isDown = true
        shelf.isMouseDown = { isDown }
        shelf.place(shots.reversed())
        // 最初の画面づくりを待ってから始める。続けて始めると、広げる判定（0.2 秒後）がそのぶん遅れ、押している間に来ない
        try await settle()
        shelf.mouseLocation = { CGPoint(x: -5000, y: -5000) }
        shelf.pointerInside(true)
        try await settle(500)
        isDown = false
        try await settle(250)
        #expect(!shelf.store.isExpanded)
        shelf.clearAll()
    }

    /// ✕ でゴミ箱に入れるとき、続けて押した2回目が、ずれてきた次の1枚のコピーにならない
    @Test(arguments: [10, 60]) func closingIntoTheTrashTwiceDoesNotCopy(_ gap: Int) async throws {
        let (shelf, log) = makeShelf()
        let many = (1...4).map { ScreenshotItem(url: URL(filePath: "/tmp/Screenshot \($0).png"), date: Date(timeIntervalSince1970: TimeInterval($0))) }
        shelf.moveToTrash = { _ in try await Task.sleep(for: .milliseconds(80)) }
        shelf.apply(.init(isEnabled: false, trashesOnClose: true), folder: nil, loss: nil)
        shelf.place(many.reversed())
        let panel = try #require(shelf.panel), fit = shelf.store.fit
        let point = CGPoint(x: ShelfLayout.outer + ShelfLayout.padding + 3, y: ShelfLayout.outer + ShelfLayout.padding + fit.itemHeight * 2 + fit.spacing - 3)
        shelf.mouseLocation = { CGPoint(x: panel.frame.minX + point.x, y: panel.frame.minY + point.y) }
        shelf.setExpanded(true)
        try await settle(600)
        try send(.leftMouseDown, at: point, to: panel)
        try send(.leftMouseUp, at: point, to: panel)
        try await eventually { shelf.items.count == 3 }
        try await settle(gap)
        try send(.leftMouseDown, at: point, to: panel)
        try send(.leftMouseUp, at: point, to: panel)
        try await settle()
        #expect(shelf.items == [many[3], many[1], many[0]])
        #expect(log.copied.isEmpty)
        shelf.clearAll()
    }

    /// ポインタを止めたまま ✕ を続けて押すと、1枚ずつ外れる（ずれてきた1枚がコピーされない）
    @Test(arguments: ShelfCorner.allCases) func closingTwiceInTheSamePlaceRemovesTwo(_ corner: ShelfCorner) async throws {
        let (shelf, log) = makeShelf()
        let many = (1...4).map { ScreenshotItem(url: URL(filePath: "/tmp/Screenshot \($0).png"), date: Date(timeIntervalSince1970: TimeInterval($0))) }
        shelf.apply(.init(isEnabled: false, corner: corner), folder: nil, loss: nil)
        shelf.place(many.reversed())
        let panel = try #require(shelf.panel)
        // 新しいほうから2枚目の、左上の角
        let fit = shelf.store.fit
        let point = CGPoint(x: ShelfLayout.outer + ShelfLayout.padding - 1, y: ShelfLayout.outer + ShelfLayout.padding + fit.itemHeight * 2 + fit.spacing + 1)
        shelf.mouseLocation = { CGPoint(x: panel.frame.minX + point.x, y: panel.frame.minY + point.y) }
        shelf.setExpanded(true)
        try await settle(500)
        try await click(point, in: panel)
        #expect(shelf.items == [many[3], many[1], many[0]])
        try await settle()
        try await click(point, in: panel)
        #expect(shelf.items == [many[3], many[0]])
        #expect(log.copied.isEmpty)
        shelf.clearAll()
    }

    /// カードを引っ張ると、ドラッグが始まる（クリックとは数えない）
    @Test func pullingACardStartsADrag() async throws {
        let (shelf, log) = makeShelf()
        shelf.place(shots.reversed())
        try await settle()
        let panel = try #require(shelf.panel)
        var point = CGPoint(x: panel.frame.width / 2, y: 70)
        try send(.leftMouseDown, at: point, to: panel)
        for _ in 0..<8 {
            try await settle(25)
            point.x -= 8
            point.y += 4
            try send(.leftMouseDragged, at: point, to: panel)
        }
        try await settle(100)
        try send(.leftMouseUp, at: point, to: panel)
        try await settle()
        #expect(log.dragged == [shots[1]])
        #expect(log.copied.isEmpty)
        shelf.clearAll()
    }
}

/// 選んだフォルダが、スクショの保存先ではなさそうなとき
@MainActor
@Suite struct WrongFolderTests {
    @Test func noticesAFolderWithoutScreenshots() async throws {
        let folder = try temporaryFolder("ShotTrayWrong")
        defer { try? FileManager.default.removeItem(at: folder) }
        let access = FolderAccess(defaults: try temporaryDefaults(in: folder), makeBookmark: { _ in Data([1]) })
        let recent = RecentShots()
        #expect(!recent.looksWrong(access))
        access.adopt(folder)
        recent.load(from: access.folder)
        // 探し終えるまでは、何も言わない
        #expect(!recent.looksWrong(access))
        for _ in 0..<40 where !recent.hasLoaded { try await Task.sleep(for: .milliseconds(50)) }
        #expect(recent.looksWrong(access))
        try Data().write(to: folder.appending(path: "Screenshot 1.png"))
        recent.load(from: access.folder)
        for _ in 0..<40 where recent.items.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        #expect(!recent.looksWrong(access))
        // 既定の保存先なら、まだ1枚も無くても疑わない
        access.adopt(try #require(FolderAccess.desktop))
        #expect(access.isDesktop)
        recent.preview(items: [], now: .now)
        #expect(!recent.looksWrong(access))
    }

    /// 読めなくなったフォルダを、「スクショはありません」と取り違えない
    @Test func asksToReopenAFolderItCannotRead() async throws {
        let recent = RecentShots()
        var asked = 0
        recent.onUnreadable = { asked += 1 }
        recent.load(from: URL(filePath: "/no/such/folder"))
        try await eventually { asked == 1 }
        #expect(!recent.hasLoaded)
    }
}

/// メニューの中身
@MainActor
@Suite struct RecentMenuTests {
    /// 「トレイに並べる」は、トレイが空のときだけ出す。残す枚数までで、残さない設定の収録は入れない
    @Test func offersToFillOnlyAnEmptyTray() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let defaults = try temporaryDefaults(in: folder)
        let items = ["6.png", "5.mov", "4.png", "3.png", "2.png", "1.png"].enumerated().map { index, name in
            ScreenshotItem(url: URL(filePath: "/tmp/Screenshot \(name)"), date: Date(timeIntervalSince1970: 1000 - Double(index)))
        }
        let recent = RecentShots(), tray = ShelfStore(), preferences = Preferences(defaults: defaults)
        recent.preview(items: items, now: .now)
        let menu = RecentMenuView(recent: recent, access: FolderAccess(defaults: defaults), tray: tray, preferences: preferences, actions: .none)
        #expect(menu.placeable == Array(items.prefix(5)))
        preferences.limit = 3
        preferences.includesVideos = false
        #expect(menu.placeable == [items[0], items[2], items[3]])
        tray.items = [items[5]]
        #expect(menu.placeable.isEmpty)
        // 残す設定がオフなら自動では積まれないので、並べた後に撮ったものがあれば出す。✕ で上の1枚を外しただけでは出さない
        preferences.keepsShots = false
        tray.newestPlaced = items[2].date
        #expect(menu.placeable == [items[0], items[2], items[3]])
        tray.newestPlaced = items[0].date
        #expect(menu.placeable.isEmpty)
    }

    /// 一覧に見せる6つがすべて収録でも、その前の画像を並べられる
    @Test func findsPicturesBehindRecordings() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let defaults = try temporaryDefaults(in: folder)
        let items = (0..<12).map { index in
            ScreenshotItem(url: URL(filePath: "/tmp/Screenshot \(index).\(index < 6 ? "mov" : "png")"), date: Date(timeIntervalSince1970: 1000 - Double(index)))
        }
        let recent = RecentShots(), preferences = Preferences(defaults: defaults)
        recent.preview(items: items, now: .now)
        preferences.includesVideos = false
        let menu = RecentMenuView(recent: recent, access: FolderAccess(defaults: defaults), tray: ShelfStore(), preferences: preferences, actions: .none)
        #expect(recent.items == Array(items.prefix(6)))
        #expect(menu.placeable == Array(items[6..<11]))
    }

    /// 「画面収録も残す」を切っても、最近の一覧には収録も出る
    @Test func listsRecordings() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data().write(to: folder.appending(path: "Screen Recording 1.mov"))
        let recent = RecentShots()
        recent.load(from: folder)
        try await eventually { recent.items.map(\.isVideo) == [true] }
    }
}

/// 閉じたら、前に使っていたアプリに戻す
@MainActor
@Suite struct FocusReturnTests {
    private func make() throws -> (FocusReturn, NSRunningApplication) {
        let other = try #require(NSWorkspace.shared.runningApplications.first { $0 != .current && $0.bundleIdentifier == "com.apple.finder" } ?? NSWorkspace.shared.runningApplications.first { $0 != .current && $0.bundleIdentifier != "com.apple.loginwindow" })
        let focus = FocusReturn(center: NotificationCenter())
        focus.isActive = { true }
        focus.remember(other)
        return (focus, other)
    }

    /// 自分の窓が残っていれば戻さない。ほかのアプリを使っていてメニューを開いただけなら、窓が残っていても戻す
    @Test func staysOnlyWhenItsOwnWindowIsInUse() async throws {
        let (focus, other) = try make()
        var returned: [NSRunningApplication] = []
        focus.activate = { returned.append($0) }
        focus.hasWindows = { true }
        focus.giveBack()
        try await Task.sleep(for: .milliseconds(50))
        #expect(returned.isEmpty)
        focus.giveBack(pastWindows: true)
        try await eventually { returned == [other] }
        focus.hasWindows = { false }
        focus.giveBack()
        try await eventually { returned == [other, other] }
        focus.isActive = { false }
        focus.giveBack(pastWindows: true)
        try await Task.sleep(for: .milliseconds(50))
        #expect(returned.count == 2)
    }

    @Test func neverReturnsToTheLockScreen() async throws {
        let (focus, other) = try make()
        guard let lock = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.loginwindow" }) else { return }
        var returned: [NSRunningApplication] = []
        focus.activate = { returned.append($0) }
        focus.remember(lock)
        focus.giveBack()
        try await eventually { returned == [other] }
    }
}

/// メニューと窓の大きさと置き場所
@MainActor
@Suite struct HostedTests {
    @Observable final class Content { var height: CGFloat = 200 }
    struct Sample: View {
        let content: Content
        var body: some View { Color.red.frame(width: 348, height: content.height) }
    }

    /// 中身の大きさが変わったら、ポップオーバーに伝わる（伝わらないと、画面の上にはみ出す）
    @Test func menuTellsItsSizeToThePopover() async throws {
        _ = NSApplication.shared
        let content = Content(), controller = Hosted.controller(Sample(content: content))
        controller.view.layoutSubtreeIfNeeded()
        try await eventually { controller.preferredContentSize == CGSize(width: 348, height: 200) }
        content.height = 450
        try await eventually { controller.preferredContentSize == CGSize(width: 348, height: 450) }
    }

    /// 窓は、中身の大きさになってから真ん中に置く
    @Test func windowsOpenInTheMiddle() throws {
        _ = NSApplication.shared
        let window = Hosted.window(title: "ShotTray", content: Color.red.frame(width: 760, height: 460))
        #expect(window.contentLayoutRect.size == CGSize(width: 760, height: 460))
        guard let screen = window.screen ?? NSScreen.main else { return }
        #expect(abs(window.frame.midX - screen.visibleFrame.midX) <= 1)
        #expect(screen.visibleFrame.contains(window.frame))
    }
}
