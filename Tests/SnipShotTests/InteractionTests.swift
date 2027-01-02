import AppKit
@testable import SnipShot
import SwiftUI
import Testing

/// 本物の窓に、マウスの出来事を送って確かめる（窓は画面の外に置くので、見えない）
@MainActor
@Suite(.serialized) struct InteractionTests {
    private let shots = (1...2).map { ScreenshotItem(url: URL(filePath: "/tmp/Screenshot \($0).png"), date: Date(timeIntervalSince1970: TimeInterval($0))) }

    final class Log { var copied: [ScreenshotItem] = []; var dragged: [ScreenshotItem] = []; var draggedTogether: [[ScreenshotItem]] = [] }

    private func makeShelf() -> (ShelfController, Log) {
        _ = NSApplication.shared
        SystemDrag.stub
        let log = Log(), shelf = ShelfController()
        shelf.screens = { [hiddenScreen] }
        shelf.loadsThumbnails = false
        shelf.fileExists = { _ in true }
        shelf.isVoiceOverOn = { false }
        shelf.writeToPasteboard = { log.copied += $0; return true }
        let drag = shelf.dragItem
        shelf.dragItem = { log.dragged.append($0); drag($0, $1, $2, $3) }
        shelf.beginDrag = { items, _, _ in log.draggedTogether.append(items) }
        return (shelf, log)
    }

    private func send(_ type: NSEvent.EventType, at point: CGPoint, to window: NSWindow) throws {
        let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        NSApp.sendEvent(event)
    }

    /// 絵の上の、時刻の札と間の高さ
    private let caption = ShelfLayout.captionHeight + ShelfLayout.captionGap

    private func settle(_ milliseconds: Int = 350) async throws { try await Task.sleep(for: .milliseconds(milliseconds)) }

    /// 束のいちばん上（新しい1枚）を、前面でないままの1回のクリックでコピーする
    @Test func clickingThePileCopiesTheNewest() async throws {
        let (shelf, log) = makeShelf()
        shelf.place(shots.reversed())
        try await settle()
        let panel = try #require(shelf.panel)
        try await click(CGPoint(x: panel.frame.width / 2, y: 70), in: panel)
        #expect(log.copied == [shots[1]])
        #expect(log.dragged.isEmpty)
        #expect(shelf.items.count == 2)
        shelf.clearAll()
    }

    /// 角の印が押せるようになるのを待つ。pointerInside で入ったことにすると、ポインタの位置は、広げるまでの待ち（0.2 秒）の後に伝わる
    private func waitForBadge(at point: CGPoint, in panel: NSWindow) async throws {
        try await eventually { panel.contentView?.hitTest(point).map { !($0 is ClickOrDragView) } == true }
    }

    private func click(_ point: CGPoint, in panel: NSWindow, whilePressed: (() async throws -> Void)? = nil) async throws {
        try send(.leftMouseDown, at: point, to: panel)
        if let whilePressed {
            try await settle(60)
            try await whilePressed()
        }
        try send(.leftMouseUp, at: point, to: panel)
        try await settle()
    }

    /// 長く押してから離しても、コピーする。押している間に少しぶれても、ドラッグにしない
    @Test(arguments: [(false, 0), (true, 0), (true, 2), (true, 4)] as [(Bool, CGFloat)]) func aLongPressStillCopies(_ isListed: Bool, _ shake: CGFloat) async throws {
        let (shelf, log) = makeShelf(), started = SystemDrag.count
        shelf.place(shots.reversed())
        shelf.setExpanded(isListed)
        try await settle()
        let panel = try #require(shelf.panel), point = CGPoint(x: 114, y: 70), end = CGPoint(x: point.x - shake, y: point.y)
        try send(.leftMouseDown, at: point, to: panel)
        if shake > 0 { try send(.leftMouseDragged, at: end, to: panel) }
        try await settle(1200)
        #expect(log.copied.isEmpty)
        try send(.leftMouseUp, at: end, to: panel)
        try await settle(100)
        #expect(log.copied == [shots[1]])
        #expect(log.dragged.isEmpty && SystemDrag.count == started)
        shelf.clearAll()
    }

    /// 押したまま、角の印の上や絵の外へずらして離したら、コピーしない（印の動きも起きない）。
    /// 印は絵に重なるので、ドラッグにならないほどわずかにずれただけでも乗る
    @Test func slidingOffThePictureDoesNotCopy() async throws {
        let (shelf, log) = makeShelf()
        var masked: [ScreenshotItem] = []
        shelf.onMask = { masked.append($0) }
        shelf.place(shots.reversed())
        shelf.setExpanded(true)
        try await settle()
        let panel = try #require(shelf.panel), edge = ShelfLayout.outer + ShelfLayout.padding
        let top = edge + shelf.store.fit.itemHeight - caption, right = panel.frame.width - edge
        shelf.mouseLocation = { CGPoint(x: panel.frame.minX + 114, y: panel.frame.minY + 70) }
        shelf.pointerInside(true)
        for x in [edge + 3, right - 3] { try await waitForBadge(at: CGPoint(x: x, y: top - 3), in: panel) }
        // ✕・目の印・絵の横
        for (from, to) in [
            (CGPoint(x: edge + 14, y: top - 4), CGPoint(x: edge + 11, y: top - 4)),
            (CGPoint(x: right - 14, y: top - 4), CGPoint(x: right - 11, y: top - 4)),
            (CGPoint(x: edge + 1, y: 70), CGPoint(x: edge - 2, y: 70))
        ] {
            try send(.leftMouseDown, at: from, to: panel)
            try send(.leftMouseDragged, at: to, to: panel)
            try send(.leftMouseUp, at: to, to: panel)
            try await settle(100)
            #expect(log.copied.isEmpty && log.dragged.isEmpty, "\(from) → \(to)")
            // 押し始めた所は、絵の上だった
            try await click(from, in: panel)
            #expect(log.copied == [shots[1]], "\(from)")
            log.copied = []
        }
        #expect(masked.isEmpty && shelf.items.count == 2)
        shelf.clearAll()
    }

    /// 絵の端でも、絵の上の時刻の札でもコピーする
    @Test(arguments: [CGPoint(x: 114, y: 26), CGPoint(x: 30, y: 30), CGPoint(x: 200, y: 130), CGPoint(x: 114, y: 150)])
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
        for point in [CGPoint(x: card.x - 6, y: card.y - caption - 24), CGPoint(x: card.x + 24, y: card.y - caption + 5), CGPoint(x: card.x + 24, y: card.y + 5)] {
            try await click(point, in: try #require(shelf.panel))
        }
        #expect(log.copied.isEmpty && shelf.items.count == 2)
        shelf.clearAll()
    }

    /// 右上の印は、隠す所を選ぶ画面を開く。コピーはしない。すぐ外を押し損ねても、コピーしない。収録には出さない
    @Test(arguments: [false, true]) func theMaskBadgeOpensTheEditorWithoutCopying(isVideo: Bool) async throws {
        let (shelf, log) = makeShelf()
        var masked: [ScreenshotItem] = []
        shelf.onMask = { masked.append($0) }
        let shot = isVideo ? ScreenshotItem(url: URL(filePath: "/tmp/Screen Recording.mov"), date: Date()) : shots[1]
        shelf.place([shot, shots[0]])
        shelf.setExpanded(true)
        try await settle()
        let panel = try #require(shelf.panel), fit = shelf.store.fit
        let corner = CGPoint(x: panel.frame.width - ShelfLayout.outer - ShelfLayout.padding, y: ShelfLayout.outer + ShelfLayout.padding + fit.itemHeight - caption)
        let badge = CGPoint(x: corner.x - 3, y: corner.y - 3)
        shelf.mouseLocation = { CGPoint(x: panel.frame.minX + badge.x, y: panel.frame.minY + badge.y) }
        shelf.pointerInside(true)
        if isVideo { try await settle() } else { try await waitForBadge(at: badge, in: panel) }
        try await click(badge, in: panel)
        #expect(masked == (isVideo ? [] : [shot]))
        #expect(log.copied == (isVideo ? [shot] : []))
        log.copied = []
        for point in [CGPoint(x: corner.x - 24, y: corner.y + 5), CGPoint(x: corner.x + 9, y: corner.y + 9)] { try await click(point, in: panel) }
        #expect(log.copied.isEmpty && shelf.items.count == 2)
        shelf.clearAll()
    }

    /// 絵に乗せてすぐ押しても、角の印が効く（印が出てくる動きの間に、下の絵のクリックにならない）
    @Test(arguments: [true, false]) func theBadgesWorkAsSoonAsThePointerArrives(_ isClose: Bool) async throws {
        let (shelf, log) = makeShelf()
        var masked: [ScreenshotItem] = []
        shelf.onMask = { masked.append($0) }
        shelf.place(shots.reversed())
        shelf.setExpanded(true)
        try await settle(500)
        let panel = try #require(shelf.panel), edge = ShelfLayout.outer + ShelfLayout.padding
        let badge = CGPoint(x: isClose ? edge + 3 : panel.frame.width - edge - 3, y: edge + shelf.store.fit.itemHeight - caption - 3)
        let hosting = try #require(panel.contentView?.subviews.first as? ShelfHostingView<ShelfView>)
        hosting.mouseMoved(with: try #require(NSEvent.mouseEvent(with: .mouseMoved, location: badge, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                                 windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)))
        try await settle(50)
        try await click(badge, in: panel)
        #expect(log.copied.isEmpty)
        #expect(masked == (isClose ? [] : [shots[1]]))
        #expect(shelf.items == (isClose ? [shots[0]] : [shots[1], shots[0]]))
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
        let point = CGPoint(x: ShelfLayout.outer + ShelfLayout.padding + 3, y: ShelfLayout.outer + ShelfLayout.padding + fit.itemHeight * 2 + fit.spacing - caption - 3)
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
        let point = CGPoint(x: ShelfLayout.outer + ShelfLayout.padding - 1, y: ShelfLayout.outer + ShelfLayout.padding + fit.itemHeight * 2 + fit.spacing - caption + 1)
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

    /// point を押したまま、左上へ引っ張って離す
    private func pull(from point: CGPoint, in panel: NSWindow, afterHolding hold: Int = 0) async throws {
        var point = point
        try send(.leftMouseDown, at: point, to: panel)
        if hold > 0 { try await settle(hold) }
        for _ in 0..<8 {
            try await settle(25)
            point.x -= 8
            point.y += 4
            try send(.leftMouseDragged, at: point, to: panel)
        }
        try await settle(100)
        try send(.leftMouseUp, at: point, to: panel)
        try await settle()
    }

    /// 広げた1枚を引っ張ると、その1枚のドラッグが始まる（クリックとは数えない）。1枚だけの束も、長く押してからでも同じ
    @Test(arguments: [(true, 0), (false, 0), (true, 1200)]) func pullingACardStartsADrag(_ isListed: Bool, _ hold: Int) async throws {
        let (shelf, log) = makeShelf(), started = SystemDrag.count
        shelf.place(isListed ? shots.reversed() : [shots[1]])
        shelf.setExpanded(isListed)
        try await settle()
        let panel = try #require(shelf.panel)
        try await pull(from: CGPoint(x: panel.frame.width / 2, y: 70), in: panel, afterHolding: hold)
        #expect(log.dragged == [shots[1]])
        #expect(SystemDrag.count == started + 1)
        #expect(log.copied.isEmpty && log.draggedTogether.isEmpty)
        shelf.clearAll()
    }

    /// 束を引っ張ると、新しい1枚だけを渡す（後ろの古いものまで渡さない）。小さい束も同じ
    @Test(arguments: [false, true]) func pullingThePileTakesTheNewest(_ isShrunk: Bool) async throws {
        let (shelf, log) = makeShelf()
        if isShrunk { shelf.shrinkDelay = 0.05 }
        shelf.place(shots.reversed())
        try await settle(isShrunk ? 700 : 350)
        #expect(shelf.store.isShrunk == isShrunk)
        let panel = try #require(shelf.panel)
        try await pull(from: CGPoint(x: panel.frame.width / 2, y: isShrunk ? 28 : 70), in: panel)
        #expect(log.dragged == [shots[1]])
        #expect(log.copied.isEmpty && log.draggedTogether.isEmpty)
        shelf.clearAll()
    }

    /// 「○枚まとめて」は、押すと全部をコピー、引っ張ると全部を渡す。隣の「すべて外す」とは混ざらない
    @Test(arguments: ShelfCorner.allCases) func takesEverythingFromTheList(_ corner: ShelfCorner) async throws {
        let (shelf, log) = makeShelf()
        shelf.apply(.init(isEnabled: false, corner: corner), folder: nil, loss: nil)
        shelf.place(shots.reversed())
        shelf.setExpanded(true)
        try await settle(500)
        let panel = try #require(shelf.panel)
        let y = panel.frame.height - ShelfLayout.outer - ShelfLayout.padding - ShelfLayout.clearButtonHeight / 2
        let edge = ShelfLayout.outer + ShelfLayout.padding
        // 札は、選んだ隅の側にそろう。右なら右端が「すべて外す」、左なら左端が「○枚まとめて」
        let (all, clear) = corner == .right ? (panel.frame.width - edge - 130, panel.frame.width - edge - 20) : (edge + 20, edge + 130)
        try await click(CGPoint(x: all, y: y), in: panel)
        #expect(log.copied == shots)
        try await pull(from: CGPoint(x: all, y: y), in: panel)
        #expect(log.draggedTogether == [shots])
        #expect(shelf.items.count == 2)
        try await click(CGPoint(x: clear, y: y), in: panel)
        #expect(shelf.items.isEmpty)
        #expect(log.copied == shots && log.draggedTogether.count == 1)
    }

    /// 小さい束を押すと広がる。何が入るか見えないので、コピーはしない
    @Test func clickingTheShrunkPileSpreadsIt() async throws {
        let (shelf, log) = makeShelf()
        shelf.shrinkDelay = 0.05
        shelf.place(shots.reversed())
        try await settle(700)
        #expect(shelf.store.isShrunk)
        let panel = try #require(shelf.panel)
        try await click(CGPoint(x: panel.frame.width / 2, y: 28), in: panel)
        #expect(shelf.store.isExpanded && !shelf.store.isShrunk)
        #expect(log.copied.isEmpty)
        shelf.clearAll()
    }

    /// 束でも、右クリックのメニューが出る
    @Test func keepsTheRightClickMenuOnThePile() async throws {
        let (shelf, _) = makeShelf()
        shelf.place(shots.reversed())
        try await settle()
        let panel = try #require(shelf.panel), point = CGPoint(x: panel.frame.width / 2, y: 70)
        let event = try #require(NSEvent.mouseEvent(with: .rightMouseDown, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                    windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        let hit = try #require(panel.contentView?.hitTest(point))
        #expect(hit.menu(for: event)?.items.contains { $0.title == tr("コピー") } == true)
        shelf.clearAll()
    }

    /// 引っ張った1枚は、ファイルとしても画像としても受け取れる
    @Test func draggingHandsOverTheFileAndThePicture() async throws {
        let (shelf, _) = makeShelf(), folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Screenshot 1.png")
        try pngData(width: 160, height: 100).write(to: url)
        shelf.place([ScreenshotItem(url: url, date: Date())])
        try await settle()
        let panel = try #require(shelf.panel)
        try await pull(from: CGPoint(x: panel.frame.width / 2, y: 70), in: panel)
        #expect(SystemDrag.types.count == 1 && SystemDrag.types[0].contains(.fileURL) && SystemDrag.types[0].contains(.png))
        shelf.clearAll()
    }

    /// メニューの1枚も、長く押して離すとコピー、引っ張るとドラッグになる
    @Test func theMenuCopiesOnALongPressAndDragsOnAPull() async throws {
        _ = NSApplication.shared
        SystemDrag.stub
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let defaults = try temporaryDefaults(in: folder), access = FolderAccess(defaults: defaults, makeBookmark: { _ in Data([1]) })
        access.adopt(folder)
        let recent = RecentShots(), started = SystemDrag.count
        recent.preview(items: shots.reversed(), now: .now)
        var copied: [ScreenshotItem] = []
        let none = RecentMenuActions.none
        let actions = RecentMenuActions(copy: { copied.append($0) }, place: none.place, toggleTray: none.toggleTray, chooseFolder: none.chooseFolder,
                                        openFolder: none.openFolder, openSettings: none.openSettings, quit: none.quit)
        let content = NSHostingView(rootView: RecentMenuView(recent: recent, access: access, tray: ShelfStore(), preferences: Preferences(defaults: defaults), actions: actions))
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: hiddenScreen.frame.minX, y: 0), size: content.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = content
        window.orderFrontRegardless()
        defer { window.close() }
        try await settle()
        let point = CGPoint(x: 60, y: window.frame.height - 75)
        try send(.leftMouseDown, at: point, to: window)
        try await settle(1200)
        try send(.leftMouseUp, at: point, to: window)
        #expect(copied == [shots[1]])
        try await pull(from: point, in: window)
        #expect(copied.count == 1 && SystemDrag.count == started + 1)
    }

    /// 中身を置く面は窓より大きいが、ポインタを見張るのは窓の中だけ。束でも、広げても、束に戻しても
    @Test(arguments: ShelfCorner.allCases) func watchesThePointerOnlyInsideTheWindow(_ corner: ShelfCorner) async throws {
        let (shelf, _) = makeShelf()
        shelf.apply(.init(isEnabled: false, corner: corner), folder: nil, loss: nil)
        shelf.place(shots.reversed())
        let panel = try #require(shelf.panel), content = try #require(panel.contentView?.subviews.first)
        for isExpanded in [false, true, false] {
            shelf.setExpanded(isExpanded)
            try await settle(500)
            #expect(content.frame.size == ShelfLayout.canvasSize(in: hiddenScreen))
            #expect(content.convert(content.visibleRect, to: nil) == CGRect(origin: .zero, size: panel.frame.size))
        }
        shelf.clearAll()
    }

    private func frame(of panel: NSWindow) throws -> NSBitmapImageRep {
        let view = try #require(panel.contentView), rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    /// 落ちたときに見るためのコマ。SNIPSHOT_FRAMES のフォルダに書く（CI が、落ちたときだけ残す）
    private func keep(_ frames: [(String, NSBitmapImageRep)], _ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["SNIPSHOT_FRAMES"].map({ URL(filePath: $0).appending(path: name) }) else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (index, frame) in frames.enumerated() {
            try frame.1.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(index) \(frame.0).png"))
        }
    }

    /// 赤い絵の枠を、画面の座標で返す
    private func redBox(in panel: NSWindow, _ frame: NSBitmapImageRep? = nil) throws -> CGRect {
        let rep = try frame ?? self.frame(of: panel)
        let data = try #require(rep.bitmapData), step = rep.bitsPerPixel / 8, scale = CGFloat(rep.pixelsWide) / panel.frame.width
        var box = CGRect.null
        for y in stride(from: 0, to: rep.pixelsHigh, by: 3) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 3) {
                let pixel = data + y * rep.bytesPerRow + x * step
                if pixel[0] > 200, pixel[1] < 60, pixel[2] < 60 { box = box.union(CGRect(x: x, y: y, width: 3, height: 3)) }
            }
        }
        return CGRect(x: panel.frame.minX + box.minX / scale, y: panel.frame.maxY - box.maxY / scale, width: box.width / scale, height: box.height / scale)
    }

    /// 広がる途中も終わったあとも、束の1枚目はポインタの下から動かない（窓が大きくなるときに、飛んだり上へずれたりしない）。
    /// 小さい束からは、元の場所から続けて大きくなる
    /// 「視差効果を減らす」がオンなら、すぐ最後の大きさになる（CI の Mac はオンになっているので、どちらも決めて試す）
    @Test(arguments: [(1, false, false), (5, false, false), (5, true, false), (5, true, true)])
    func spreadingDoesNotMoveTheNewestShot(_ count: Int, _ isShrunk: Bool, _ reducesMotion: Bool) async throws {
        let (shelf, _) = makeShelf()
        shelf.reducesMotion = { reducesMotion }
        shelf.preview.delay = 60
        shelf.isMouseDown = { false }
        if isShrunk { shelf.shrinkDelay = 0.1 }
        let items = (0..<count).map { ScreenshotItem(url: URL(filePath: "/tmp/Screenshot \($0).png"), date: Date(timeIntervalSince1970: TimeInterval(-$0))) }
        shelf.thumbnails.preview([items[0].url: NSImage(size: CGSize(width: 1600, height: 1000), flipped: true) { rect in
            NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).setFill()
            rect.fill()
            return true
        }])
        shelf.place(items)
        try await settle(700)
        #expect(shelf.store.isShrunk == isShrunk)
        let panel = try #require(shelf.panel), before = try redBox(in: panel)
        shelf.setExpanded(true)
        let start = ProcessInfo.processInfo.systemUptime
        var boxes: [CGRect] = [], widths: [String] = [], frames: [(String, NSBitmapImageRep)] = []
        for _ in 0..<12 {
            let time = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            let frame = try self.frame(of: panel), box = try redBox(in: panel, frame)
            boxes.append(box)
            widths.append("\(time)ms \(Int(box.width))")
            frames.append(("\(time)ms \(Int(box.width))x\(Int(box.height))", frame))
            try await settle(15)
        }
        try await settle()
        let after = try redBox(in: panel)
        try keep(frames, "spreading \(count) \(isShrunk) \(reducesMotion)")
        for box in boxes {
            if isShrunk {
                #expect(before.union(after).insetBy(dx: -6, dy: -6).contains(box), "\(box)")
            } else {
                #expect(abs(box.midX - before.midX) < 3 && abs(box.midY - before.midY) < 3, "\(box) \(before): \(widths)")
            }
        }
        if isShrunk {
            // 一瞬で大きくなると、途中の大きさのコマが無い（最初のコマが撮れる速さは、Mac によって違う）
            #expect(boxes.contains { $0.width < after.width * 0.9 } != reducesMotion, "\(Int(before.width)) → \(Int(after.width)): \(widths)")
        } else {
            #expect(abs(after.midY - before.midY) < 2)
        }
        shelf.clearAll()
    }

    /// 広げたまま1枚外すと、詰める動きが終わってから窓を縮める（先に縮めると、上の1枚が切れる）
    @Test(arguments: [(4, false), (4, true), (5, false)]) func spreadingTrayShrinksAfterTheRowsClose(_ count: Int, _ reducesMotion: Bool) async throws {
        let (shelf, _) = makeShelf()
        shelf.reducesMotion = { reducesMotion }
        shelf.isMouseDown = { false }
        shelf.place((0..<count).map { ScreenshotItem(url: URL(filePath: "/tmp/Screenshot \($0).png"), date: Date(timeIntervalSince1970: TimeInterval(-$0))) })
        shelf.setExpanded(true)
        try await settle(500)
        let panel = try #require(shelf.panel), before = panel.frame
        shelf.remove(shelf.items[2])
        #expect((panel.frame == before) != reducesMotion)
        try await settle(500)
        #expect(panel.frame.size == ShelfLayout.listSize(ShelfLayout.fit(count - 1, screenHeight: hiddenScreen.visibleFrame.height)))
        #expect(panel.frame.origin == before.origin)
        shelf.clearAll()
    }

    /// 広げて乗せると、その1枚を横に大きく見せる。押すか、トレイから出ると消える
    @Test(arguments: ShelfCorner.allCases) func showsTheShotUnderThePointerLarge(_ corner: ShelfCorner) async throws {
        let (shelf, _) = makeShelf()
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = try (1...2).map { number in
            let url = folder.appending(path: "Screenshot \(number).png")
            try pngData(width: 1600, height: 1000).write(to: url)
            return ScreenshotItem(url: url, date: Date(timeIntervalSince1970: TimeInterval(number)))
        }
        shelf.preview.delay = 0.05
        shelf.isMouseDown = { false }
        shelf.apply(.init(isEnabled: false, corner: corner), folder: nil, loss: nil)
        shelf.place(files.reversed())
        shelf.setExpanded(true)
        try await settle(500)
        #expect(shelf.preview.item == nil)
        let tray = try #require(shelf.panel)
        // ポインタの位置は、中身を置く面の左上から数える
        let canvas = ShelfLayout.canvasSize(in: hiddenScreen)
        let newest = CGPoint(x: corner == .right ? canvas.width - 114 : 114, y: canvas.height - 80)
        shelf.store.pointer = newest
        try await eventually { shelf.preview.item == files[1] }
        let large = try #require(shelf.preview.panel)
        #expect(large.isVisible && large.ignoresMouseEvents && large.sharingType == .none)
        #expect(!large.frame.insetBy(dx: ShelfLayout.outer, dy: 0).intersects(tray.frame.insetBy(dx: ShelfLayout.outer, dy: 0)))
        #expect(hiddenScreen.visibleFrame.contains(large.frame.insetBy(dx: ShelfLayout.outer, dy: ShelfLayout.outer)))
        // 隣の1枚へ移ると、替わる
        shelf.store.pointer = CGPoint(x: newest.x, y: newest.y - shelf.store.fit.itemHeight - shelf.store.fit.spacing)
        try await eventually { shelf.preview.item == files[0] }
        // 引っ張る先を覆わないように、押したら消す
        try send(.leftMouseDown, at: CGPoint(x: 5, y: 5), to: tray)
        #expect(shelf.preview.item == nil && !large.isVisible)
        try send(.leftMouseUp, at: CGPoint(x: 5, y: 5), to: tray)
        shelf.store.pointer = newest
        try await eventually { shelf.preview.item == files[1] }
        shelf.store.pointer = nil
        try await eventually { shelf.preview.item == nil && !large.isVisible }
        shelf.clearAll()
    }
}

/// 選んだフォルダが、スクショの保存先ではなさそうなとき
@MainActor
@Suite struct WrongFolderTests {
    @Test func noticesAFolderWithoutScreenshots() async throws {
        let folder = try temporaryFolder("SnipShotWrong")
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

    /// 塗った写しがあれば、元のほうは出さない（塗る前のほうを、間違えてコピーしないように）
    @Test func hidesTheOriginalOfAMaskedCopy() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let urls = ["Screenshot 1.png", "Screenshot 1 2.png"].map { folder.appending(path: $0) }
        for url in urls { try pngData(width: 40, height: 20).write(to: url) }
        let picture = try #require(ShotFiles.picture(at: urls[0]))
        let masked = try ShotFiles.saveMasked(picture, [CGRect(x: 0, y: 0, width: 10, height: 10)], of: urls[0], replacing: nil)
        let recent = RecentShots()
        recent.load(from: folder)
        try await eventually { Set(recent.all.map(\.url.lastPathComponent)) == [masked.lastPathComponent, "Screenshot 1 2.png"] }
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

    /// メニューが出ている間は戻さない。1枚を選んで閉じたときは、閉じる動きの途中でも戻す（すぐ押した ⌘V が届くように）
    @Test func returnsWithoutWaitingForTheMenuToFinishClosing() async throws {
        let (focus, other) = try make()
        var returned: [NSRunningApplication] = []
        focus.activate = { returned.append($0) }
        focus.isMenuShown = { true }
        focus.giveBack(pastWindows: true)
        try await Task.sleep(for: .milliseconds(50))
        #expect(returned.isEmpty)
        focus.giveBack(closingMenu: true)
        try await eventually { returned == [other] }
        focus.hasWindows = { true }
        focus.giveBack(closingMenu: true)
        try await Task.sleep(for: .milliseconds(50))
        #expect(returned.count == 1)
        focus.giveBack(pastWindows: true, closingMenu: true)
        try await eventually { returned == [other, other] }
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
        let window = Hosted.window(title: "SnipShot", content: Color.red.frame(width: 760, height: 460))
        #expect(window.contentLayoutRect.size == CGSize(width: 760, height: 460))
        guard let screen = window.screen ?? NSScreen.main else { return }
        #expect(abs(window.frame.midX - screen.visibleFrame.midX) <= 1)
        #expect(screen.visibleFrame.contains(window.frame))
    }
}

/// SwiftUI からの知らせを、どのスレッドで受けても落ちないようにする
@Suite struct OnMainTests {
    @MainActor final class Log { var values: [String] = [] }

    /// メインから呼ばれたら、その場で流す（広げたトレイの枠が、1コマ遅れない）
    @Test @MainActor func runsAtOnceOnTheMainThread() {
        let log = Log()
        onMain { log.values.append("中") }
        log.values.append("後")
        #expect(log.values == ["中", "後"])
    }

    /// 裏のスレッドから呼ばれたら、メインに渡して流す
    @Test @MainActor func movesToTheMainThread() async throws {
        let log = Log()
        Thread.detachNewThread { onMain { log.values.append(Thread.isMainThread ? "メイン" : "裏") } }
        try await eventually { !log.values.isEmpty }
        #expect(log.values == ["メイン"])
    }
}
