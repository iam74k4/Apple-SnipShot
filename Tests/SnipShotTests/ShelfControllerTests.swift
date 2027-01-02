import AppKit
@testable import SnipShot
import os
import Testing

/// トレイ: 新しく撮ったものだけを積む・残す・外す・置き場所
@MainActor
@Suite struct ShelfControllerTests {
    private let screen = hiddenScreen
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
        shelf.mouseLocation = { CGPoint(x: screen.frame.midX, y: 400) }
        shelf.now = { start }
        shelf.list = { _, _ in log.listing }
        shelf.watchesFolder = false
        shelf.loadsThumbnails = false
        shelf.fileExists = { !log.missing.contains($0) }
        shelf.writeToPasteboard = { log.written += $0; return true }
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
        shelf.apply(options, folder: folder, loss: nil)
        await shelf.waitUntilStarted()
        return (shelf, log)
    }

    private func finish(_ shelf: ShelfController) { shelf.apply(.init(isEnabled: false), folder: nil, loss: nil) }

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
        shelf.apply(.init(limit: 3), folder: folder, loss: nil)
        #expect(shelf.items == shots(5...7))
        finish(shelf)
    }

    /// 1日たったものは、トレイからだけ外す。広げて見ている間は待つ。設定がオフなら残す
    @Test func dropsShotsAfterADay() async {
        let day = ShelfController.lifetime
        let (shelf, log) = await started(.init(trashesOnClose: true))
        shelf.receive(.found(shots(1...2)))
        shelf.now = { [start] in start.addingTimeInterval(day + 1) }
        shelf.setExpanded(true)
        shelf.refresh()
        #expect(shelf.items == shots(1...2))
        shelf.setExpanded(false)
        shelf.refresh()
        #expect(shelf.items == [shot(2)])
        shelf.apply(.init(dropsOld: false), folder: folder, loss: nil)
        shelf.now = { [start] in start.addingTimeInterval(day * 3) }
        shelf.refresh()
        #expect(shelf.items == [shot(2)])
        shelf.apply(.init(), folder: folder, loss: nil)
        #expect(shelf.items.isEmpty && !shelf.isVisible && log.trashed.isEmpty)
        finish(shelf)
    }

    /// メニューから並べた古いものは、並べてから1日残す。開き直しても続きから数える
    @Test func countsADayFromPlacing() async {
        let day = ShelfController.lifetime, old = shot(-400_000)
        let (shelf, _) = await started(existing: [old])
        var saved: TrayMemory?
        shelf.remember = { saved = $0 }
        shelf.place([old])
        shelf.now = { [start] in start.addingTimeInterval(day - 1) }
        shelf.refresh()
        #expect(shelf.items == [old] && saved?.placedAt == start)
        finish(shelf)

        for (seconds, isLeft) in [(day - 1, true), (day + 1, false)] {
            let (next, _) = makeShelf(existing: [old])
            next.itemAt = { $0 == old.url ? old : nil }
            next.memory = TrayMemory(names: [old.url.lastPathComponent], placedAt: start)
            next.now = { [start] in start.addingTimeInterval(seconds) }
            next.apply(.init(), folder: folder, loss: nil)
            await next.waitUntilStarted()
            #expect(next.items == (isLeft ? [old] : []))
            finish(next)
        }
    }

    /// しまってある間に1日たったら、「しまったトレイを戻す」を出さない
    @Test func dropsShotsWhileHidden() async {
        let (shelf, _) = await started()
        shelf.receive(.found([shot(1)]))
        shelf.putAway()
        shelf.now = { [start] in start.addingTimeInterval(ShelfController.lifetime * 2) }
        shelf.dropOld()
        #expect(shelf.items.isEmpty && !shelf.store.isPutAway)
        finish(shelf)
    }

    /// 「撮ったスクショをすぐコピーする」: 新しく撮ったものだけをコピーする。起動したときに戻したもの・メニューから並べたもの・収録は、コピーしない
    @Test func copiesEachNewShotWhenAsked() async {
        let (off, offLog) = await started()
        off.receive(.found([shot(1)]))
        #expect(offLog.written.isEmpty)
        finish(off)

        let (shelf, log) = makeShelf(existing: [shot(-900)])
        shelf.itemAt = { [shot] in $0 == shot(-900).url ? shot(-900) : nil }
        shelf.memory = TrayMemory(names: [shot(-900).url.lastPathComponent])
        shelf.apply(.init(copiesOnCapture: true), folder: folder, loss: nil)
        await shelf.waitUntilStarted()
        #expect(shelf.items == [shot(-900)] && log.written.isEmpty)
        shelf.receive(.found([shot(1), shot(-900)]))
        #expect(log.written == [shot(1)])
        // 変わりの無い一覧を読み直しても、もう一度はコピーしない（その間にコピーしたほかのものを消さない）
        shelf.receive(.found([shot(1), shot(-900)]))
        #expect(log.written == [shot(1)])
        // 一度に届いたら、最後に撮ったもの
        shelf.receive(.found(shots(1...3)))
        #expect(log.written == [shot(1), shot(3)] && shelf.items.prefix(3) == shots(1...3)[...])
        let video = ScreenshotItem(url: folder.appending(path: "Screen Recording 4.mov"), date: start.addingTimeInterval(4))
        shelf.receive(.found([video] + shots(1...3)))
        #expect(shelf.items.first == video && log.written.count == 2)
        shelf.place([shot(2)])
        #expect(log.written.count == 2)
        finish(shelf)
    }

    @Test func copyingKeepsItAndRemovingNeverTouchesTheFile() async {
        let (shelf, log) = await started()
        shelf.receive(.found(shots(1...2)))
        shelf.copy([shot(1)])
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

    /// ✕: 初めはトレイから外すだけ。設定を変えると、ファイルもゴミ箱に入れる
    @Test func closingFollowsTheSetting() async {
        let (shelf, log) = await started()
        var uptime: TimeInterval = 100
        shelf.uptime = { uptime }
        shelf.receive(.found(shots(1...4)))
        // 並びが変わった直後の1回は、2度押しとみなして受けない
        shelf.close(shot(4))
        #expect(shelf.items == shots(1...4))
        uptime += ShelfController.removeGuard
        #expect(shelf.close(shot(4)) == nil)
        #expect(shelf.items == shots(1...3))
        #expect(log.trashed.isEmpty)

        shelf.apply(.init(trashesOnClose: true), folder: folder, loss: nil)
        #expect(shelf.store.trashesOnClose)
        uptime += 1
        await shelf.close(shot(3))?.value
        #expect(log.trashed == [shot(3).url])
        #expect(shelf.items == shots(1...2))
        // 続けて押した勢いで、ずれてきた隣の1枚まで消さない
        uptime += ShelfController.closeGuard / 2
        #expect(shelf.close(shot(2)) == nil)
        #expect(shelf.items == shots(1...2))
        // 時刻の札を新しくしただけでは、並びは変わらない
        uptime += ShelfController.closeGuard
        shelf.receive(.found(shots(1...2)))
        await shelf.close(shot(2))?.value
        #expect(log.trashed == [shot(3).url, shot(2).url])
        // 束から広がった直後も受けない
        uptime += 1
        shelf.setExpanded(true)
        #expect(shelf.close(shot(1)) == nil)
        #expect(shelf.items == [shot(1)])
        // 「すべて外す」は、この設定でもファイルを消さない
        shelf.clearAll()
        #expect(log.trashed.count == 2)
        finish(shelf)
    }

    /// 収録を残さない設定にしたら、もうトレイにある収録も外す
    @Test func turningOffRecordingsRemovesThem() async {
        let (shelf, _) = await started()
        let video = ScreenshotItem(url: folder.appending(path: "Screen Recording 1.mov"), date: shot(2).date)
        shelf.place([shot(3), video, shot(1)])
        shelf.apply(.init(includesVideos: false), folder: folder, loss: nil)
        #expect(shelf.items == [shot(3), shot(1)])
        finish(shelf)
    }

    /// 入れ終わる前にもう一度押しても、2度目は頼まない（できなかったという知らせを出さない）
    @Test func trashingTheSameShotTwiceAsksOnce() async {
        let (shelf, log) = await started()
        shelf.receive(.found(shots(1...2)))
        shelf.moveToTrash = { url in
            try await Task.sleep(for: .milliseconds(50))
            guard !log.trashed.contains(url) else { throw CocoaError(.fileNoSuchFile) }
            log.trashed.append(url)
        }
        async let first: Void = shelf.trash(shot(2))
        async let second: Void = shelf.trash(shot(2))
        _ = await (first, second)
        #expect(log.trashed == [shot(2).url])
        #expect(log.trashFailed == 0)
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

    /// 一覧を読んだすぐ後に名前が変わっても、消えたとみなさない。次の一覧で付け替わる
    @Test func waitsForTheNextListingWhenAFileMovesWhileReading() async {
        let (shelf, log) = await started()
        let before = ScreenshotItem(url: folder.appending(path: "Screenshot 1.png"), date: start, number: 1)
        let after = ScreenshotItem(url: folder.appending(path: "Screenshot 見積.png"), date: start, number: 1)
        shelf.receive(.found([before]))
        log.missing = [before.url]
        shelf.receive(.found([before]))
        #expect(shelf.items == [before])
        shelf.receive(.found([after]))
        #expect(shelf.items == [after])
        // 本当に消えたものは、次の一覧で外れる
        log.missing = [before.url, after.url]
        shelf.receive(.found([]))
        #expect(shelf.items.isEmpty)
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
        let screen = self.screen
        #expect(corner == .right ? pile.maxX == screen.frame.maxX - 4 : pile.minX == screen.frame.minX + 4)
        shelf.pointerInside(false)
        #expect(shelf.panelFrame == pile)
        finish(shelf)
    }

    /// 見張り直したときに遅れて届く「出た」では閉じず、乗せている1枚もそのまま。本当に出たら閉じる
    @Test func aLateExitDoesNotCloseTheTray() async throws {
        let (shelf, _) = await started()
        shelf.receive(.found(shots(1...3)))
        let pile = try #require(shelf.panelFrame)
        shelf.pointerInside(true)
        let list = try #require(shelf.panelFrame)
        let hosting = try #require(shelf.panel?.contentView?.subviews.first as? ShelfHostingView<ShelfView>)
        shelf.mouseLocation = { CGPoint(x: list.midX, y: list.midY) }
        hosting.onPointerInside?(false)
        hosting.onPointerMoved?(nil)
        #expect(shelf.store.pointer != nil)
        try await Task.sleep(for: .milliseconds(200))
        #expect(shelf.store.isExpanded)
        shelf.mouseLocation = { CGPoint(x: list.minX - 300, y: list.midY) }
        try await eventually { shelf.panelFrame == pile }
        #expect(shelf.store.pointer == nil)
        finish(shelf)
    }

    /// 並べ直しても、枠が同じならポインタを見張り直さない（見張り直すと「入った」が届き、乗せている間ずっと並べ直し続ける）
    @Test(arguments: ShelfCorner.allCases) func watchesThePointerAgainOnlyWhenTheFrameChanges(_ corner: ShelfCorner) {
        final class Counter: NSView {
            var count = 0
            override func updateTrackingAreas() {
                super.updateTrackingAreas()
                count += 1
            }
        }
        let content = Counter(), canvas = ShelfCanvas(content), size = CGSize(width: 288, height: 1000)
        canvas.setFrameSize(CGSize(width: 228, height: 600))
        canvas.fit(size: size, corner: corner)
        let count = content.count
        #expect(count > 0)
        canvas.fit(size: size, corner: corner)
        canvas.setFrameSize(CGSize(width: 228, height: 600))
        #expect(content.count == count)
        canvas.setFrameSize(CGSize(width: 228, height: 170))
        #expect(content.count > count)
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

    /// メニューの「新しい○枚をトレイに並べる」は、残す設定がオフでも使える
    @Test func placesRecentShotsEvenWhenOff() async {
        let (shelf, _) = makeShelf()
        shelf.apply(.init(isEnabled: false), folder: folder, loss: nil)
        shelf.place(shots(1...6))
        #expect(shelf.store.newestPlaced == shots(1...6)[0].date)
        #expect(shelf.items == shots(2...6))
        #expect(shelf.isVisible)
        shelf.clearAll()
        #expect(!shelf.isVisible)
    }

    @Test func asksForTheFolderAgainWhenItIsLost() async {
        let (shelf, log) = makeShelf()
        log.listing = .unreadable
        shelf.apply(.init(), folder: folder, loss: nil)
        await shelf.waitUntilStarted()
        #expect(log.lost == 1)
        shelf.apply(.init(), folder: nil, loss: .moved)
        #expect(shelf.isVisible)
        #expect(shelf.store.showsProblem)
        // オフなら知らせも出さない
        finish(shelf)
        shelf.apply(.init(isEnabled: false), folder: nil, loss: .moved)
        #expect(!shelf.isVisible)
    }

    /// 名前を変えたものは、トレイの同じ場所に残る。上書き保存しても増えない
    @Test func followsRenamedAndRewrittenFiles() async {
        let (shelf, log) = await started()
        func file(_ name: String, _ number: Int) -> ScreenshotItem {
            ScreenshotItem(url: folder.appending(path: name), date: start.addingTimeInterval(TimeInterval(number)), number: UInt64(number))
        }
        shelf.receive(.found([file("b.png", 2), file("a.png", 1)]))
        log.missing = [file("a.png", 1).url]
        shelf.receive(.found([file("b.png", 2), file("見積.png", 1)]))
        #expect(shelf.items.map(\.url.lastPathComponent) == ["b.png", "見積.png"])
        // 外してから名前を変えても、戻らない
        shelf.remove(file("b.png", 2))
        shelf.receive(.found([file("別名.png", 2), file("見積.png", 1)]))
        #expect(shelf.items.map(\.url.lastPathComponent) == ["見積.png"])
        finish(shelf)
    }

    /// 見張りが気づく前にメニューから出したものを、二重に積まない
    @Test func neverShowsTheSameFileTwice() async {
        let (shelf, _) = await started()
        shelf.place(shots(1...2))
        shelf.receive(.found(shots(1...3)))
        #expect(shelf.items == shots(1...3))
        finish(shelf)
    }

    /// 一覧を読んでいる間に撮ったものも、見落とさない
    @Test func catchesAShotTakenWhileReadingTheFolder() async {
        let (shelf, _) = await started(existing: [shot(0), shot(-900)])
        shelf.receive(.found([shot(0), shot(-900)]))
        #expect(shelf.items == [shot(0)])
        finish(shelf)
    }

    /// しばらく触らないと、同じ隅で小さくなる。乗せる・次に撮る・しまって戻すと、元の大きさに戻る
    @Test(arguments: ShelfCorner.allCases) func shrinksWhenLeftAlone(_ corner: ShelfCorner) async throws {
        let (shelf, _) = await started(.init(corner: corner))
        shelf.shrinkDelay = 0.05
        shelf.receive(.found(shots(1...3)))
        let pile = try #require(shelf.panelFrame)
        #expect(!shelf.store.isShrunk)
        try await eventually { shelf.store.isShrunk }
        let small = try #require(shelf.panelFrame)
        #expect(small.width * small.height < pile.width * pile.height / 5)
        #expect(small.minY == pile.minY)
        #expect(corner == .right ? small.maxX == pile.maxX : small.minX == pile.minX)
        // 広げている間は小さくせず、束に戻ってから数え直す
        shelf.pointerInside(true)
        #expect(shelf.store.isExpanded && !shelf.store.isShrunk)
        try await Task.sleep(for: .milliseconds(150))
        #expect(!shelf.store.isShrunk)
        shelf.pointerInside(false)
        #expect(shelf.panelFrame == pile)
        try await eventually { shelf.store.isShrunk }
        // 次に撮ると戻る
        shelf.receive(.found(shots(1...4)))
        #expect(!shelf.store.isShrunk)
        #expect(shelf.panelFrame == pile)
        try await eventually { shelf.store.isShrunk }
        shelf.putAway()
        shelf.bringBack()
        #expect(!shelf.store.isShrunk && shelf.isVisible)
        finish(shelf)
    }

    /// 出したままにする設定・引っ張っている間・ポインタが乗っている間・VoiceOver では、小さくしない
    @Test func staysFullSizeWhenItShould() async throws {
        let (shelf, _) = await started()
        shelf.shrinkDelay = 0.03
        func staysFull(_ what: Comment) async throws {
            try await Task.sleep(for: .milliseconds(150))
            #expect(!shelf.store.isShrunk, what)
        }
        shelf.isMouseDown = { true }
        shelf.receive(.found(shots(1...2)))
        try await staysFull("押している間")
        let frame = try #require(shelf.panelFrame)
        shelf.mouseLocation = { CGPoint(x: frame.midX, y: frame.midY) }
        shelf.isMouseDown = { false }
        try await staysFull("ポインタが乗っている間")
        shelf.mouseLocation = { CGPoint(x: frame.midX, y: frame.maxY + 300) }
        try await eventually { shelf.store.isShrunk }
        // 設定を切ると、その場で元に戻る
        shelf.apply(.init(shrinksWhenIdle: false), folder: folder, loss: nil)
        #expect(!shelf.store.isShrunk)
        #expect(shelf.panelFrame == frame)
        try await staysFull("出したままにする設定")
        shelf.isVoiceOverOn = { true }
        shelf.apply(.init(), folder: folder, loss: nil)
        try await staysFull("VoiceOver")
        finish(shelf)
    }

    /// 「○枚まとめて」は撮った順に、無くなったファイルを除いてコピーする
    @Test func copiesEverythingInTheOrderTaken() async {
        let (shelf, log) = await started()
        var uptime: TimeInterval = 100
        shelf.uptime = { uptime }
        var copied: [Int] = []
        shelf.onCopied = { copied.append($0.count) }
        shelf.receive(.found(shots(1...4)))
        // 並びが変わった直後は受けない（1枚のときと同じ）
        shelf.clickAll()
        #expect(log.written.isEmpty)
        uptime += 1
        log.missing = [shot(2).url]
        shelf.clickAll()
        #expect(log.written == [shot(1), shot(3), shot(4)])
        #expect(copied == [3])
        finish(shelf)
    }

    /// 知らせは、残す設定をオフにすると消え、オンに戻すとまた出る（✕ で閉じてあっても）。トレイの中身は、オフにしたときに空になる
    @Test func showsTheProblemAgainWhenTurnedBackOn() async {
        let (shelf, _) = await started()
        shelf.receive(.found(shots(1...2)))
        shelf.apply(.init(), folder: nil, loss: .disconnected("外付け"))
        shelf.dismissProblem()
        shelf.apply(.init(isEnabled: false), folder: nil, loss: .disconnected("外付け"))
        #expect(!shelf.isVisible && shelf.items.isEmpty)
        shelf.apply(.init(), folder: nil, loss: .disconnected("外付け"))
        #expect(shelf.isVisible && shelf.store.showsProblem)
        finish(shelf)
    }

    /// 次のスクショに写らないように、撮影から外しておく
    @Test func isLeftOutOfScreenshots() async throws {
        let (shelf, _) = await started()
        shelf.receive(.found(shots(1...1)))
        #expect(try #require(shelf.panel).sharingType == .none)
        finish(shelf)
    }

    /// VoiceOver を使っているときは、束の後ろのものにも届くように、いつも広げておく
    @Test func staysSpreadOutForVoiceOver() async throws {
        let (shelf, _) = await started()
        shelf.isVoiceOverOn = { true }
        shelf.receive(.found(shots(1...3)))
        #expect(shelf.store.showsList && !shelf.store.isExpanded)
        #expect(try #require(shelf.panelFrame).height > ShelfLayout.pileSize(count: 3).height)
        finish(shelf)
    }

    @Test func putAwayKeepsTheShotsUntilTheNextOne() async {
        let (shelf, _) = await started()
        shelf.receive(.found(shots(1...2)))
        shelf.putAway()
        #expect(!shelf.isVisible && shelf.items.count == 2)
        // 一覧を読み直しても、設定を変えても、勝手には出ない
        shelf.receive(.found(shots(1...2)))
        shelf.apply(.init(corner: .left), folder: folder, loss: nil)
        #expect(!shelf.isVisible)
        shelf.bringBack()
        #expect(shelf.isVisible)
        shelf.putAway()
        shelf.receive(.found(shots(1...3)))
        #expect(shelf.isVisible && shelf.items == shots(1...3))
        // 空にしたら、しまった印も消える
        shelf.putAway()
        shelf.clearAll()
        #expect(!shelf.store.isPutAway)
        finish(shelf)
    }

    /// ディスクを外している間は積んだものを隠し、つないだら戻す。知らせは ✕ で閉じられ、わけが変わるまで出し直さない
    @Test func hidesTheTrayWhileTheFolderIsAway() async {
        let (shelf, log) = await started()
        shelf.receive(.found(shots(1...2)))
        log.missing = Set(shots(1...2).map(\.url))
        shelf.apply(.init(), folder: nil, loss: .disconnected("外付け"))
        #expect(shelf.store.showsProblem && !shelf.store.showsTray && shelf.items.count == 2)
        shelf.dismissProblem()
        shelf.apply(.init(limit: 5), folder: nil, loss: .disconnected("外付け"))
        #expect(!shelf.isVisible)
        shelf.apply(.init(), folder: nil, loss: .moved)
        #expect(shelf.isVisible && shelf.store.showsProblem)
        log.missing = []
        shelf.apply(.init(), folder: folder, loss: nil)
        await shelf.waitUntilStarted()
        #expect(shelf.items == shots(1...2) && shelf.store.showsTray)
        finish(shelf)
    }

    /// 画面が2つあるとき、新しく撮ったものはポインタのある画面に出る。広げている間と、引っ張っている間は動かない
    @Test func comesToTheScreenWithThePointer() async throws {
        let (shelf, _) = await started()
        let second = ScreenGeometry(frame: screen.frame.offsetBy(dx: -2000, dy: 0), visibleFrame: screen.visibleFrame.offsetBy(dx: -2000, dy: 0))
        let first = screen
        shelf.screens = { [first, second] }
        func isOn(_ screen: ScreenGeometry) throws -> Bool { screen.frame.contains(try #require(shelf.panelFrame)) }
        shelf.receive(.found(shots(1...1)))
        #expect(try isOn(first))
        shelf.mouseLocation = { CGPoint(x: second.frame.midX, y: 400) }
        shelf.receive(.found(shots(1...1)))
        #expect(try isOn(first))
        shelf.isMouseDown = { true }
        shelf.receive(.found(shots(1...2)))
        #expect(try isOn(first))
        shelf.isMouseDown = { false }
        shelf.pointerInside(true)
        shelf.receive(.found(shots(1...3)))
        #expect(try isOn(first))
        shelf.pointerInside(false)
        shelf.receive(.found(shots(1...4)))
        #expect(try isOn(second))
        finish(shelf)
    }

    /// 前に開いていたときのトレイを、フォルダを開けたときに1回だけ戻す
    @Test func restoresTheTrayOnce() async {
        let (shelf, log) = makeShelf(existing: shots(1...2))
        // 一覧を読むのに1秒を超えても、前からある2枚を「読んでいる間に撮ったもの」と数えないように、時計を離す
        shelf.now = { [start] in start.addingTimeInterval(-60) }
        var saved: [TrayMemory] = []
        let folder = self.folder
        shelf.remember = { saved.append($0) }
        shelf.memory = TrayMemory(names: ["Screenshot 2.png", "消した.png", "Screenshot 1.png"], isPutAway: true)
        shelf.itemAt = { url in
            url.lastPathComponent.hasPrefix("Screenshot") ? ScreenshotItem(url: folder.appending(path: url.lastPathComponent), date: Date(timeIntervalSince1970: 1)) : nil
        }
        // フォルダを開けないうちは、覚えたものを空で上書きしない
        shelf.apply(.init(), folder: nil, loss: .moved)
        #expect(saved.isEmpty)
        shelf.apply(.init(), folder: folder, loss: nil)
        await shelf.waitUntilStarted()
        #expect(shelf.items.map(\.url.lastPathComponent) == ["Screenshot 2.png", "Screenshot 1.png"])
        #expect(!shelf.isVisible && shelf.store.isPutAway)
        log.listing = .found(shots(1...3))
        shelf.receive(log.listing)
        #expect(saved.last == TrayMemory(names: ["Screenshot 3.png", "Screenshot 2.png", "Screenshot 1.png"]))
        finish(shelf)
        #expect(saved.last == TrayMemory())
        // 残す設定がオフなら、戻さない
        let (off, _) = makeShelf()
        off.memory = TrayMemory(names: ["Screenshot 1.png"])
        off.apply(.init(isEnabled: false), folder: folder, loss: nil)
        #expect(off.items.isEmpty && off.memory == nil)
    }
}

@Suite struct ShelfLayoutTests {
    /// 画面が低いほど、間を詰め、絵を縮めて、5枚とも並べる。パネルは画面からはみ出さない
    @Test(arguments: [480, 537, 697, 797, 805, 840, 1000, 1400] as [CGFloat]) func fitsEveryShotOnTheScreen(_ height: CGFloat) {
        let fit = ShelfLayout.fit(5, screenHeight: height)
        #expect(fit.count == (height < 530 ? 4 : 5))
        #expect(ShelfLayout.listSize(fit).height <= height - 8)
        #expect(fit.spacing >= ShelfLayout.minimumSpacing && fit.spacing <= ShelfLayout.itemSpacing)
    }

    @Test func shrinksOnlyWhenItMust() {
        #expect(ShelfLayout.fit(5, screenHeight: 1000) == ShelfFit(count: 5))
        // 1440x900 の Mac では、絵は元の大きさのまま
        #expect(ShelfLayout.fit(5, screenHeight: 805).scale == 1)
        #expect(ShelfLayout.fit(5, screenHeight: 697).scale < 1)
        #expect(ShelfLayout.fit(3, screenHeight: 697).scale == 1)
        #expect(ShelfLayout.fit(5, screenHeight: 100).count == 1)
    }

    /// 大きく見せる1枚は、トレイの横で、画面の中に収まる。画素より大きくはしない
    @Test(arguments: ShelfCorner.allCases) func placesTheLargeShotBesideTheTray(_ corner: ShelfCorner) throws {
        let screen = ScreenGeometry(frame: CGRect(x: 0, y: 0, width: 1470, height: 956), visibleFrame: CGRect(x: 0, y: 70, width: 1470, height: 848))
        let tray = ShelfLayout.frame(size: ShelfLayout.listSize(ShelfLayout.fit(5, screenHeight: 848)), corner: corner, in: screen)
        for y in [tray.minY + 30, tray.midY, tray.maxY - 150] {
            let card = CGRect(x: tray.minX + 22, y: y, width: 184, height: 137)
            for pixels in [CGSize(width: 2940, height: 1912), CGSize(width: 900, height: 2600), CGSize(width: 5120, height: 700)] {
                let frame = try #require(ShelfLayout.previewFrame(pixels: pixels, card: card, corner: corner, in: screen))
                #expect(screen.visibleFrame.contains(frame))
                #expect(!frame.intersects(card.insetBy(dx: -ShelfLayout.previewGap + 1, dy: 0)))
                #expect(frame.width <= pixels.width / 2 + 1 && frame.height <= pixels.height / 2 + 1)
                #expect(abs(frame.width / frame.height - pixels.width / pixels.height) < 0.05 * pixels.width / pixels.height)
            }
            // 画面全体を撮ったものは、トレイの絵の4倍より大きい（文字が読める）
            #expect(try #require(ShelfLayout.previewFrame(pixels: CGSize(width: 2940, height: 1912), card: card, corner: corner, in: screen)).width > 184 * 4)
            // トレイの絵で足りる小さなものは、出さない
            #expect(ShelfLayout.previewFrame(pixels: CGSize(width: 300, height: 120), card: card, corner: corner, in: screen) == nil)
        }
    }

    @Test func picksTheScreenUnderThePointerOrTheNearest() {
        let left = ScreenGeometry(frame: CGRect(x: 0, y: 0, width: 100, height: 100), visibleFrame: .zero)
        let right = ScreenGeometry(frame: CGRect(x: 100, y: 0, width: 100, height: 100), visibleFrame: .zero)
        #expect(ScreenGeometry.containing(CGPoint(x: 150, y: 50), in: [left, right]) == right)
        #expect(ScreenGeometry.containing(CGPoint(x: -40, y: 50), in: [left, right]) == left)
        #expect(ScreenGeometry.containing(.zero, in: []) == nil)
    }
}

/// 本物のフォルダとファイルで、アプリと同じつなぎ方で確かめる
@MainActor
@Suite struct RealFolderTests {
    private func makeAccess(_ defaults: UserDefaults) -> FolderAccess {
        FolderAccess(defaults: defaults, makeBookmark: { try $0.bookmarkData() }, resolveBookmark: {
            var isStale = false
            return (try URL(resolvingBookmarkData: $0, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &isStale), isStale)
        })
    }

    private func withShelf(_ body: (URL, FolderAccess, ShelfController) async throws -> Void) async throws {
        let base = try temporaryFolder("SnipShotReal"), settings = try temporaryFolder("SnipShotSettings")
        defer { for folder in [base, settings] { try? FileManager.default.removeItem(at: folder) } }
        let folder = base.appending(path: "before", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: "Screenshot old.png"))
        let access = makeAccess(try temporaryDefaults(in: settings)), shelf = ShelfController()
        shelf.screens = { [hiddenScreen] }
        shelf.loadsThumbnails = false
        shelf.connect(to: access) { .init() }
        // 前からあったものと、これから撮るものの時刻を離す
        try await Task.sleep(for: .milliseconds(50))
        #expect(access.adopt(folder))
        await shelf.waitUntilStarted()
        #expect(shelf.items.isEmpty)
        try await body(folder, access, shelf)
        shelf.apply(.init(isEnabled: false), folder: nil, loss: nil)
    }

    private func names(_ shelf: ShelfController) -> [String] { shelf.items.map(\.url.lastPathComponent) }

    @Test func followsARenamedFolderAndNoticesADeletedOne() async throws {
        try await withShelf { folder, access, shelf in
            let moved = folder.deletingLastPathComponent().appending(path: "after", directoryHint: .isDirectory)
            try Data().write(to: folder.appending(path: "Screenshot 1.png"))
            try await eventually("撮ったものが積まれる") { names(shelf) == ["Screenshot 1.png"] }
            try FileManager.default.moveItem(at: folder, to: moved)
            try await eventually("動いた先に付け替わる") { shelf.items.first?.url.deletingLastPathComponent().lastPathComponent == "after" }
            #expect(access.folder?.lastPathComponent == "after")
            await shelf.waitUntilStarted()
            try Data().write(to: moved.appending(path: "Screenshot 2.png"))
            try await eventually("動いた先でも積まれる") { names(shelf) == ["Screenshot 2.png", "Screenshot 1.png"] }
            try FileManager.default.removeItem(at: moved)
            try await eventually("消えたら知らせる") { access.loss == .moved && shelf.store.showsProblem }
        }
    }

    @Test func forgetsTheOldFolderWhenAnotherIsChosen() async throws {
        try await withShelf { folder, access, shelf in
            try Data().write(to: folder.appending(path: "Screenshot 1.png"))
            try await eventually { names(shelf) == ["Screenshot 1.png"] }
            let other = folder.deletingLastPathComponent().appending(path: "other", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
            #expect(access.adopt(other))
            #expect(shelf.items.isEmpty && !shelf.isVisible)
        }
    }

    /// 名前を変える・外してから変える・消して同じ名前で撮り直す
    @Test func tellsRenamesFromNewShots() async throws {
        try await withShelf { folder, _, shelf in
            func at(_ name: String) -> URL { folder.appending(path: name) }
            try Data([1]).write(to: at("Screenshot 1.png"))
            try await eventually { names(shelf) == ["Screenshot 1.png"] }
            try FileManager.default.moveItem(at: at("Screenshot 1.png"), to: at("Screenshot 見積.png"))
            try await eventually("その場で名前が変わる") { names(shelf) == ["Screenshot 見積.png"] }
            shelf.remove(shelf.items[0])
            try FileManager.default.moveItem(at: at("Screenshot 見積.png"), to: at("Screenshot 完成.png"))
            try await Task.sleep(for: .milliseconds(700))
            #expect(shelf.items.isEmpty, "外したものは、名前を変えても戻らない")
            try FileManager.default.removeItem(at: at("Screenshot 完成.png"))
            try writeCapture([2], to: at("Screenshot 完成.png"))
            try await eventually("同じ名前で撮り直したものは新しい") { names(shelf) == ["Screenshot 完成.png"] }
        }
    }

    /// macOS が撮ったものと同じ印を付けて書く
    private func writeCapture(_ bytes: [UInt8], to url: URL) throws {
        try FileManager.default.moveItem(atPath: hiddenCapture(bytes, beside: url), toPath: url.path(percentEncoded: false))
    }

    /// 名前を付ける前の、隠しファイルの場所
    private func hiddenCapture(_ bytes: [UInt8], beside url: URL) throws -> String {
        let path = url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent)").path(percentEncoded: false)
        try Data(bytes).write(to: URL(filePath: path))
        #expect(setxattr(path, ScreenshotFolder.marks[0], [1], 1, 0, 0) == 0)
        return path
    }

    /// 画像を縮めるアプリなどが、別のファイルで置き換えて保存しても、新しいものとして積まない。外したものも戻らない
    @Test func ignoresShotsThatAreReplacedWhenSaved() async throws {
        try await withShelf { folder, _, shelf in
            func at(_ name: String) -> URL { folder.appending(path: name) }
            try writeCapture([1], to: at("Screenshot 1.png"))
            try await eventually { names(shelf) == ["Screenshot 1.png"] }
            shelf.remove(shelf.items[0])
            try Data([2]).write(to: at("Screenshot 1.png"), options: .atomic)
            try Data([2]).write(to: at("Screenshot old.png"), options: .atomic)
            try await Task.sleep(for: .milliseconds(700))
            #expect(shelf.items.isEmpty)
            try writeCapture([3], to: at("Screenshot 2.png"))
            try await eventually { names(shelf) == ["Screenshot 2.png"] }
        }
    }

    /// 見張っている間に見分けるのは新しい30件だけでも、奥にあった古いものの上書きを、新しいとはみなさない
    @Test func ignoresOldShotsBeyondTheScanLimit() async throws {
        try await withShelf { folder, access, shelf in
            let other = folder.deletingLastPathComponent().appending(path: "many", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
            for number in 0..<(ShelfController.scanLimit + 5) {
                let url = other.appending(path: "Screenshot \(number).png")
                try Data().write(to: url)
                try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: -3600 + Double(number))], ofItemAtPath: url.path(percentEncoded: false))
            }
            #expect(access.adopt(other))
            await shelf.waitUntilStarted()
            try Data([1]).write(to: other.appending(path: "Screenshot 0.png"), options: .atomic)
            try await Task.sleep(for: .milliseconds(700))
            #expect(shelf.items.isEmpty)
        }
    }

    /// 後からたくさん撮っても、トレイに残した1枚は、名前を変えたときに付け替わる（消えたとみなさない）
    @Test func followsARenameBeyondTheScanLimit() async throws {
        try await withShelf { folder, _, shelf in
            func at(_ name: String) -> URL { folder.appending(path: name) }
            shelf.place([try #require(ScreenshotFolder.item(at: at("Screenshot old.png")))])
            for number in 0..<(ShelfController.scanLimit + 5) { try Data().write(to: at("Screenshot \(number).png")) }
            try await eventually { shelf.items.count == 5 }
            // 古い1枚だけを残す
            shelf.place([try #require(ScreenshotFolder.item(at: at("Screenshot old.png")))])
            try FileManager.default.moveItem(at: at("Screenshot old.png"), to: at("Screenshot 見積.png"))
            try await eventually { names(shelf) == ["Screenshot 見積.png"] }
        }
    }

    /// 一覧を読んでいる最中に名前が変わっても、前か後のどちらかの名前で載る（どちらでも載らないと、消えたとみなしてトレイから外れる）
    @Test func listsAFileThatIsBeingRenamed() async throws {
        let folder = try temporaryFolder("SnipShotRename")
        defer { try? FileManager.default.removeItem(at: folder) }
        for index in 0..<30 { try Data().write(to: folder.appending(path: "Screenshot old \(index).png")) }
        let before = folder.appending(path: "Screenshot 1.png"), after = folder.appending(path: "Screenshot 2.png")
        try Data([1]).write(to: before)
        let number = try #require(ScreenshotFolder.item(at: before)?.number)
        let renaming = Task.detached {
            while !Task.isCancelled {
                rename(before.path(percentEncoded: false), after.path(percentEncoded: false))
                usleep(200)
                rename(after.path(percentEncoded: false), before.path(percentEncoded: false))
                usleep(200)
            }
        }
        // 裏で読む（主スレッドを塞ぐと、並んで流れるほかの試験が遅れる）
        let missed = await Task.detached {
            (0..<200).count { _ in
                guard case .found(let items) = ScreenshotFolder.recent(in: folder) else { return true }
                return !items.contains { $0.number == number }
            }
        }.value
        renaming.cancel()
        await renaming.value
        #expect(missed == 0)
    }

    /// 名前が変わった1枚が、読んでいる最中だったために一覧から漏れても、もう一度読んで付け替える（トレイから外さない）
    @Test func readsAgainBeforeRemovingAMissingFile() async throws {
        try await withShelf { folder, _, shelf in
            func at(_ name: String) -> URL { folder.appending(path: name) }
            try Data([1]).write(to: at("Screenshot 1.png"))
            try await eventually { names(shelf) == ["Screenshot 1.png"] }
            let hasSkipped = OSAllocatedUnfairLock(initialState: false), read = shelf.list
            shelf.list = { folder, includesVideos in
                let listing = read(folder, includesVideos)
                guard case .found(let items) = listing, let index = items.firstIndex(where: { $0.url.lastPathComponent == "Screenshot 2.png" }),
                      hasSkipped.withLock({ old in defer { old = true }; return !old }) else { return listing }
                var rest = items
                rest.remove(at: index)
                return .found(rest)
            }
            try FileManager.default.moveItem(at: at("Screenshot 1.png"), to: at("Screenshot 2.png"))
            try await eventually { names(shelf) == ["Screenshot 2.png"] }
            #expect(hasSkipped.withLock { $0 })
            // 本当に消えたものは外れる
            try FileManager.default.removeItem(at: at("Screenshot 2.png"))
            try await eventually { shelf.items.isEmpty }
        }
    }

    /// 開き直して戻した1枚も、名前を変えたときに付け替わる（覚えた名前から作った場所が、一覧の場所と同じになる）
    @Test func followsARenameAfterReopening() async throws {
        try await withShelf { folder, access, first in
            func at(_ name: String) -> URL { folder.appending(path: name) }
            try Data([1]).write(to: at("Screenshot 1.png"))
            try await eventually { names(first) == ["Screenshot 1.png"] }
            let second = ShelfController()
            second.screens = { [hiddenScreen] }
            second.loadsThumbnails = false
            second.memory = TrayMemory(names: names(first))
            second.apply(.init(), folder: access.folder, loss: nil)
            await second.waitUntilStarted()
            #expect(second.items.map(\.url) == first.items.map(\.url))
            try FileManager.default.moveItem(at: at("Screenshot 1.png"), to: at("Screenshot 見積.png"))
            try await eventually { names(second) == ["Screenshot 見積.png"] }
            second.apply(.init(isEnabled: false), folder: nil, loss: nil)
        }
    }

    /// いつも同じ名前で撮り直しても、新しい1枚が上に来て、しまったトレイも戻る
    @Test func bringsAReshotOfTheSameNameToTheTop() async throws {
        try await withShelf { folder, _, shelf in
            func at(_ name: String) -> URL { folder.appending(path: name) }
            try writeCapture([1], to: at("Screenshot 1.png"))
            try await eventually { names(shelf) == ["Screenshot 1.png"] }
            try writeCapture([2], to: at("Screenshot 2.png"))
            try await eventually { names(shelf) == ["Screenshot 2.png", "Screenshot 1.png"] }
            shelf.putAway()
            #expect(rename(try hiddenCapture([3], beside: at("Screenshot 1.png")), at("Screenshot 1.png").path(percentEncoded: false)) == 0)
            try await eventually { names(shelf) == ["Screenshot 1.png", "Screenshot 2.png"] && shelf.isVisible }
        }
    }

    /// 1枚を別の1枚の名前へ上書きで移しても、同じファイルを2つ並べない
    @Test func movingOneShotOverAnotherLeavesOne() async throws {
        try await withShelf { folder, _, shelf in
            func at(_ name: String) -> URL { folder.appending(path: name) }
            try Data([1]).write(to: at("Screenshot 1.png"))
            try await eventually { shelf.items.count == 1 }
            try Data([2]).write(to: at("Screenshot 1-fs8.png"))
            try await eventually { shelf.items.count == 2 }
            #expect(rename(at("Screenshot 1-fs8.png").path(percentEncoded: false), at("Screenshot 1.png").path(percentEncoded: false)) == 0)
            try await eventually { names(shelf) == ["Screenshot 1.png"] }
        }
    }

    /// 上のフォルダの名前が変わっても、「開けません」と言わずに、動いた先で続ける
    @Test func followsARenamedParentFolder() async throws {
        try await withShelf { folder, access, shelf in
            let parent = folder.deletingLastPathComponent()
            let moved = parent.deletingLastPathComponent().appending(path: parent.lastPathComponent + "-2", directoryHint: .isDirectory)
            defer { try? FileManager.default.removeItem(at: moved) }
            var losses = 0
            let onChange = access.onChange
            access.onChange = { onChange?(); if access.isLost { losses += 1 } }
            try FileManager.default.moveItem(at: parent, to: moved)
            let after = moved.appending(path: folder.lastPathComponent, directoryHint: .isDirectory)
            try Data().write(to: after.appending(path: "Screenshot 1.png"))
            try await eventually("気づくきっかけの1枚も積む") { names(shelf) == ["Screenshot 1.png"] }
            #expect(access.folder?.deletingLastPathComponent().lastPathComponent == moved.lastPathComponent)
            try Data().write(to: after.appending(path: "Screenshot 2.png"))
            try await eventually { names(shelf) == ["Screenshot 2.png", "Screenshot 1.png"] }
            #expect(losses == 0)
        }
    }

    /// 残す設定がオフでも、メニューから出したものは、ファイルやフォルダの名前が変わっても消えない。新しいものは積まない
    @Test func followsRenamesEvenWhenNotKeepingShots() async throws {
        try await withShelf { folder, access, shelf in
            access.onChange = { [weak access] in shelf.apply(.init(isEnabled: false), folder: access?.folder, loss: access?.loss) }
            access.onChange?()
            func at(_ name: String) -> URL { folder.appending(path: name) }
            shelf.place([try #require(ScreenshotFolder.item(at: at("Screenshot old.png")))])
            try FileManager.default.moveItem(at: at("Screenshot old.png"), to: at("Screenshot 見積.png"))
            try Data().write(to: at("Screenshot 2.png"))
            shelf.refresh()
            try await eventually { names(shelf) == ["Screenshot 見積.png"] }
            let moved = folder.deletingLastPathComponent().appending(path: "after", directoryHint: .isDirectory)
            try FileManager.default.moveItem(at: folder, to: moved)
            shelf.refresh()
            try await eventually { shelf.items.first?.url.deletingLastPathComponent().lastPathComponent == "after" }
            #expect(names(shelf) == ["Screenshot 見積.png"])
        }
    }

    /// 残す設定がオフのとき、フォルダを開けない間は、押しても使えないカードを隠す。開けたらまた見せる
    @Test func hidesUnusableCardsWhenNotKeepingShots() async throws {
        try await withShelf { folder, access, shelf in
            access.onChange = { [weak access] in shelf.apply(.init(isEnabled: false), folder: access?.folder, loss: access?.loss) }
            access.onChange?()
            shelf.place([try #require(ScreenshotFolder.item(at: folder.appending(path: "Screenshot old.png")))])
            #expect(shelf.isVisible)
            access.markLost()
            #expect(!shelf.isVisible && !shelf.store.showsProblem && shelf.items.count == 1)
            access.restore()
            #expect(shelf.isVisible)
            shelf.clearAll()
        }
    }

    /// リンクのフォルダを選んだら、指す先を見張る
    @Test func watchesTheTargetOfALinkedFolder() async throws {
        try await withShelf { folder, access, shelf in
            let link = folder.deletingLastPathComponent().appending(path: "link")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder)
            #expect(access.adopt(URL(filePath: link.path(percentEncoded: false), directoryHint: .isDirectory)))
            #expect(access.folder?.lastPathComponent == "before")
            access.restore()
            #expect(!access.isLost && access.folder?.lastPathComponent == "before")
            // 一度読めなくなっても、読めるようになれば戻る
            access.markLost()
            access.restore()
            #expect(!access.isLost && access.folder?.lastPathComponent == "before")
            await shelf.waitUntilStarted()
            try Data().write(to: folder.appending(path: "Screenshot 1.png"))
            try await eventually { names(shelf) == ["Screenshot 1.png"] }
        }
    }

    /// ほかのファイルが増え続けていても、撮ったものが遅れない
    @Test func isNotHeldUpByABusyFolder() async throws {
        try await withShelf { folder, _, shelf in
            let busy = Task.detached {
                for number in 0..<60 where !Task.isCancelled {
                    try? Data().write(to: folder.appending(path: "メモ \(number).txt"))
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
            defer { busy.cancel() }
            try await Task.sleep(for: .milliseconds(250))
            try Data().write(to: folder.appending(path: "Screenshot 1.png"))
            try await eventually("1.5秒以内に積まれる", within: 1.5) { names(shelf) == ["Screenshot 1.png"] }
        }
    }
}
