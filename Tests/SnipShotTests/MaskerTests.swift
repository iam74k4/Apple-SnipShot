import AppKit
@testable import SnipShot
import SwiftUI
import Testing

/// マスクしてコピー: 塗る所を選び、隠した写しと入れ替えてコピーする
@MainActor
@Suite struct MaskerTests {
    private final class Log: @unchecked Sendable {
        var said: [String] = []
        var written: [[URL]] = []
        var shown: [MaskEditor] = []
        var dismissed = 0
    }

    private let found = SecretReader.Reading(
        found: [.init(rect: CGRect(x: 10, y: 10, width: 60, height: 20), kind: .email)], words: [.init(rect: CGRect(x: 10, y: 60, width: 60, height: 20), line: 1)]
    )

    /// 本物のフォルダに、撮ったものを置いたトレイ
    private func make(_ count: Int = 1) async throws -> (Masker, ShelfController, Log, URL) {
        let folder = try temporaryFolder("SnipShotMask"), log = Log(), reading = found
        let shelf = ShelfController()
        shelf.screens = { [hiddenScreen] }
        shelf.mouseLocation = { CGPoint(x: hiddenScreen.frame.midX, y: 400) }
        (shelf.watchesFolder, shelf.loadsThumbnails) = (false, false)
        (shelf.expandDelay, shelf.collapseDelay) = (0, 0)
        shelf.isMouseDown = { false }
        shelf.writeToPasteboard = { log.written.append($0.map(\.url)); return true }
        shelf.moveToTrash = { try FileManager.default.removeItem(at: $0) }
        let masker = Masker(shelf: shelf)
        masker.read = { _ in reading }
        masker.say = { log.said.append($0) }
        masker.present = { log.shown.append($0) }
        masker.dismiss = { log.dismissed += 1 }
        shelf.onMask = { [weak masker] in masker?.edit($0) }
        shelf.apply(.init(), folder: folder, loss: nil)
        await shelf.waitUntilStarted()
        for number in 1...count { try pngData(width: 200, height: 100).write(to: folder.appending(path: "Screenshot \(number).png")) }
        shelf.receive(ScreenshotFolder.recent(in: folder))
        return (masker, shelf, log, folder)
    }

    private func finish(_ shelf: ShelfController, _ folder: URL) {
        shelf.apply(.init(isEnabled: false), folder: nil, loss: nil)
        try? FileManager.default.removeItem(at: folder)
    }

    private func color(at point: CGPoint, of url: URL) throws -> NSColor {
        let image = try #require(ShotFiles.picture(at: url)?.image)
        return try #require(NSBitmapImageRep(cgImage: image).colorAt(x: Int(point.x), y: Int(point.y))?.usingColorSpace(.sRGB))
    }

    private func click(_ x: CGFloat, _ y: CGFloat, _ masker: Masker) throws {
        let editor = try #require(masker.editor)
        editor.edit.press(at: CGPoint(x: x, y: y))
        editor.edit.release(slack: 4)
    }

    /// いちばん新しい1枚の、選ぶ画面を開く
    private func open(_ masker: Masker, _ shelf: ShelfController) async throws {
        masker.edit(try #require(shelf.items.first))
        await masker.waitUntilDone()
    }

    /// ふつうのコピーは、何も読まず、何も聞かない
    @Test func copyingStaysAsItWas() async throws {
        let (masker, shelf, log, folder) = try await make()
        let isRead = Log()
        masker.read = { _ in isRead.dismissed += 1; return nil }
        shelf.copy(shelf.items)
        #expect(log.written == [shelf.items.map(\.url)] && log.shown.isEmpty && log.said.isEmpty && isRead.dismissed == 0)
        finish(shelf, folder)
    }

    /// 写しを作って入れ替え、コピーする。元のファイルは変えず、新しく撮ったものとしても積まない
    @Test func maskingCopiesAndKeepsTheOriginal() async throws {
        let (masker, shelf, log, folder) = try await make()
        let original = try #require(shelf.items.first), before = try Data(contentsOf: original.url)
        try await open(masker, shelf)
        #expect(masker.editor?.edit.marks == [found.found[0].rect] && masker.editor?.isReading == false)
        masker.finish()
        await masker.waitUntilDone()
        let masked = try #require(shelf.items.first)
        #expect(shelf.items.count == 1 && masked.url.lastPathComponent == "Screenshot 1 マスク.png")
        #expect(try Data(contentsOf: original.url) == before)
        #expect(try color(at: CGPoint(x: 30, y: 20), of: masked.url).redComponent < 0.01)
        #expect(try color(at: CGPoint(x: 150, y: 80), of: masked.url).redComponent > 0.9)
        #expect(log.written == [[masked.url]] && log.dismissed == 1 && masker.editor == nil)
        shelf.receive(ScreenshotFolder.recent(in: folder))
        #expect(shelf.items.map(\.url) == [masked.url])
        finish(shelf, folder)
    }

    /// 直すときは元の画像から塗り直し、同じ名前のまま入れ替える。全部外すと、元のファイルに戻る
    @Test func editingAgainStartsFromTheOriginal() async throws {
        let (masker, shelf, _, folder) = try await make()
        let original = try #require(shelf.items.first)
        try await open(masker, shelf)
        masker.finish()
        await masker.waitUntilDone()
        let masked = try #require(shelf.items.first)
        try await open(masker, shelf)
        #expect(masker.editor?.edit.marks == [found.found[0].rect])
        try click(30, 20, masker)
        try click(30, 70, masker)
        masker.finish()
        await masker.waitUntilDone()
        #expect(shelf.items.map(\.url) == [masked.url])
        #expect(try color(at: CGPoint(x: 30, y: 20), of: masked.url).redComponent > 0.9)
        #expect(try color(at: CGPoint(x: 30, y: 70), of: masked.url).redComponent < 0.01)
        try await open(masker, shelf)
        try click(30, 70, masker)
        masker.finish()
        await masker.waitUntilDone()
        #expect(shelf.items.map(\.url) == [original.url])
        #expect(!FileManager.default.fileExists(atPath: masked.url.path(percentEncoded: false)))
        finish(shelf, folder)
    }

    /// 元のファイルが無くなっていたら、隠した写しに塗り足す
    @Test func editingWithoutTheOriginalKeepsWhatWasHidden() async throws {
        let (masker, shelf, _, folder) = try await make()
        let original = try #require(shelf.items.first)
        try await open(masker, shelf)
        masker.finish()
        await masker.waitUntilDone()
        try FileManager.default.removeItem(at: original.url)
        try await open(masker, shelf)
        try click(30, 20, masker)
        try click(30, 70, masker)
        masker.finish()
        await masker.waitUntilDone()
        let url = try #require(shelf.items.first).url
        for y in [20.0, 70] { #expect(try color(at: CGPoint(x: 30, y: y), of: url).redComponent < 0.01) }
        finish(shelf, folder)
    }

    /// 選んだ1枚だけを入れ替える。ほかの1枚と順番は変えない
    @Test func maskingAnOlderShotKeepsTheOrder() async throws {
        let (masker, shelf, log, folder) = try await make(3)
        let before = shelf.items.map(\.url)
        masker.edit(shelf.items[1])
        await masker.waitUntilDone()
        masker.finish()
        await masker.waitUntilDone()
        #expect(shelf.items.count == 3 && shelf.items[0].url == before[0] && shelf.items[2].url == before[2] && shelf.items[1].url != before[1])
        #expect(log.written == [[shelf.items[1].url]])
        finish(shelf, folder)
    }

    @Test func cancellingChangesNothing() async throws {
        let (masker, shelf, log, folder) = try await make()
        let item = try #require(shelf.items.first)
        try await open(masker, shelf)
        try click(30, 70, masker)
        // 開いたままもう一度頼まれても、塗った所は無くならない
        masker.edit(item)
        #expect(log.shown.count == 2 && masker.editor?.edit.marks.count == 2)
        masker.cancel()
        #expect(masker.editor == nil && log.dismissed == 1 && log.written.isEmpty && shelf.items == [item])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).count == 1)
        finish(shelf, folder)
    }

    @Test func aFailedSaveKeepsTheEditorOpen() async throws {
        let (masker, shelf, log, folder) = try await make()
        masker.save = { _, _, _, _ in throw CocoaError(.fileWriteNoPermission) }
        try await open(masker, shelf)
        masker.finish()
        await masker.waitUntilDone()
        #expect(log.said == ["保存できませんでした"] && masker.editor?.isSaving == false && log.written.isEmpty)
        finish(shelf, folder)
    }

    /// 塗る所が無ければ、写しは作らず、そのままコピーする
    @Test func maskingNothingMakesNoCopy() async throws {
        let (masker, shelf, log, folder) = try await make()
        let item = try #require(shelf.items.first)
        try await open(masker, shelf)
        try click(30, 20, masker)
        masker.finish()
        await masker.waitUntilDone()
        #expect(log.written == [[item.url]])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).count == 1)
        finish(shelf, folder)
    }
}

/// 画面を2倍で撮った、何も写っていない画像
private func blankPicture(_ width: Int, _ height: Int) throws -> ShotFiles.Picture {
    let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    return .init(image: try #require(context.makeImage()), scale: 2)
}

/// InteractionTests と続けて流す。どちらもマウスを押すので、重なると、片方が押している間にもう片方の「押した」が届かない
extension InteractionTests {
    /// 塗る面を、本物のクリックとドラッグで動かす
    @MainActor
    @Suite(.serialized) struct MaskCanvasTests {
        @Test func clickingAndDraggingPaint() async throws {
            let image = try #require(NSImage(size: CGSize(width: 400, height: 200), flipped: true) { NSColor.white.setFill(); $0.fill(); return true }.cgImage(forProposedRect: nil, context: nil, hints: nil))
            let words: [SecretReader.Word] = [.init(rect: CGRect(x: 20, y: 20, width: 80, height: 20), line: 0), .init(rect: CGRect(x: 110, y: 20, width: 80, height: 20), line: 0)]
            let item = ScreenshotItem(url: URL(filePath: "/tmp/Screenshot.png"), date: Date())
            let editor = MaskEditor(item: item, picture: .init(image: image, scale: 2), edit: MaskEdit(size: CGSize(width: 400, height: 200), words: words))
            // 画像の半分の大きさで見せる（2画素が1pt）
            let window = NSPanel(contentRect: CGRect(origin: hiddenScreen.frame.origin, size: CGSize(width: 200, height: 100)), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = ShelfHostingView(rootView: MaskCanvas(editor: editor, size: CGSize(width: 200, height: 100)))
            window.orderFrontRegardless()
            defer { window.close() }
            func stroke(_ points: CGPoint...) async throws {
                for (index, point) in (points + [points[points.count - 1]]).enumerated() {
                    let type: NSEvent.EventType = index == 0 ? .leftMouseDown : index == points.count ? .leftMouseUp : .leftMouseDragged
                    NSApp.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: CGPoint(x: point.x / 2, y: 100 - point.y / 2), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
                    try await Task.sleep(for: .milliseconds(30))
                }
            }
            try await Task.sleep(for: .milliseconds(200))
            try await stroke(CGPoint(x: 40, y: 30))
            #expect(editor.edit.marks == [words[0].rect])
            try await stroke(CGPoint(x: 40, y: 30))
            #expect(editor.edit.marks.isEmpty)
            try await stroke(CGPoint(x: 40, y: 30), CGPoint(x: 100, y: 30), CGPoint(x: 150, y: 30))
            #expect(editor.edit.marks == [CGRect(x: 20, y: 20, width: 170, height: 20)])
            try await stroke(CGPoint(x: 60, y: 90), CGPoint(x: 150, y: 130), CGPoint(x: 260, y: 180))
            #expect(editor.edit.marks.last == CGRect(x: 60, y: 90, width: 200, height: 90))
            editor.isSaving = true
            try await stroke(CGPoint(x: 40, y: 30))
            #expect(editor.edit.marks.count == 2)
        }

        /// 送った先でも、押した所の単語が塗れる
        @Test func paintsAfterScrolling() async throws {
            let picture = try blankPicture(1000, 6000), word = SecretReader.Word(rect: CGRect(x: 100, y: 5800, width: 400, height: 60), line: 0)
            let item = ScreenshotItem(url: URL(filePath: "/tmp/Screenshot.png"), date: Date())
            let editor = MaskEditor(item: item, picture: picture, edit: MaskEdit(size: CGSize(width: 1000, height: 6000), words: [word]))
            let hosting = NSHostingView(rootView: MaskView(editor: editor, fit: .init(picture, in: CGSize(width: 1200, height: 800)), onCancel: {}, onFinish: {}))
            let window = NSPanel(contentRect: CGRect(origin: hiddenScreen.frame.origin, size: hosting.fittingSize), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = hosting
            window.orderFrontRegardless()
            defer { window.close() }
            try await Task.sleep(for: .milliseconds(200))
            func scroller(in view: NSView) -> NSScrollView? { view as? NSScrollView ?? view.subviews.lazy.compactMap(scroller).first }
            let scroll = try #require(scroller(in: hosting)), document = try #require(scroll.documentView)
            #expect(document.frame.height == 3000)
            document.scroll(CGPoint(x: 0, y: document.isFlipped ? 3000 : 0))
            scroll.reflectScrolledClipView(scroll.contentView)
            try await Task.sleep(for: .milliseconds(200))
            let left = (document.frame.width - 500) / 2, y = 5830.0 / 2
            let point = document.convert(CGPoint(x: left + 100, y: document.isFlipped ? y : 3000 - y), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                NSApp.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
                try await Task.sleep(for: .milliseconds(30))
            }
            #expect(editor.edit.marks == [word.rect])
        }
    }
}

/// 画像を見せる大きさ
@MainActor
@Suite struct MaskFitTests {
    private let screen = CGSize(width: 1710, height: 1070)

    /// ふつうの画面は全体を見せ、縦に長いものは、字が読める大きさのまま送って見せる
    @Test func keepsTallPicturesReadable() throws {
        for (width, height) in [(3420, 2224), (2400, 1600), (5120, 2880), (300, 200)] {
            let fit = MaskView.Fit(try blankPicture(width, height), in: screen)
            #expect(!fit.scrolls && fit.size.width <= screen.width && fit.size.height <= screen.height)
        }
        let tall = MaskView.Fit(try blankPicture(1500, 6000), in: screen)
        #expect(tall.scrolls && tall.size == CGSize(width: 750, height: 3000) && tall.height < screen.height)
        // 描ける高さを超えない
        #expect(MaskView.Fit(try blankPicture(600, 30000), in: screen).size.height <= 8000)
    }
}

/// 本物の文字認識で、描いた文字を見つけて塗りつぶせる。最初の1回は準備に時間がかかるので、ほかのテストを止めないように裏で走らせる
@Suite(.serialized) struct SecretReaderTests {
    private static func picture() -> CGImage? {
        NSImage(size: CGSize(width: 1200, height: 240), flipped: true) { rect in
            NSColor.white.setFill()
            rect.fill()
            ("Email: taro.mihon@example.com" as NSString).draw(at: CGPoint(x: 40, y: 80), withAttributes: [.font: NSFont.systemFont(ofSize: 40), .foregroundColor: NSColor.black])
            return true
        }.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    @Test(.timeLimit(.minutes(3))) func hidesWhatItReads() async throws {
        let (kinds, words, left) = try await Task.detached(priority: .utility) {
            let picture = try #require(Self.picture())
            let reading = try SecretReader.read(picture)
            let masked = try #require(ShotFiles.masked(picture, reading.found.map(\.rect)))
            return (reading.found.map(\.kind), reading.words.count, try SecretReader.read(masked).found.count)
        }.value
        #expect(kinds == [.email] && words > 0 && left == 0)
    }

    /// 縦に長い画像も、文字の少ない大きな画面も、いちばん下まで読む
    @Test(.timeLimit(.minutes(3)), arguments: [CGSize(width: 1500, height: 6000), CGSize(width: 2880, height: 1800)]) func readsToTheBottom(_ size: CGSize) async throws {
        let found = try await Task.detached(priority: .utility) {
            let context = try #require(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.setFillColor(.white)
            context.fill(CGRect(origin: .zero, size: size))
            let text = NSAttributedString(string: "Email: taro.mihon@example.com", attributes: [.font: NSFont.systemFont(ofSize: 26), .foregroundColor: NSColor.black])
            for y in stride(from: 50, to: size.height - 50, by: 250) {
                context.textPosition = CGPoint(x: 60, y: size.height - y)
                CTLineDraw(CTLineCreateWithAttributedString(text), context)
            }
            return try SecretReader.read(try #require(context.makeImage())).found.map(\.rect.midY).sorted()
        }.value
        let lines = stride(from: 50, to: size.height - 50, by: 250).map { $0 - 8 }
        #expect(found.count == lines.count && zip(found, lines).allSatisfy { abs($0 - $1) < 20 })
    }

    /// 大きな画像は、行が切れないだけ重ねて分ける。どの高さの行も、どれかが受け持つ
    @Test(arguments: [CGSize(width: 1700, height: 1500), CGSize(width: 3456, height: 2234), CGSize(width: 1500, height: 20001), CGSize(width: 5120, height: 2880)], [false, true])
    func tilesCoverEverything(_ size: CGSize, _ isSmall: Bool) throws {
        let tiles = SecretReader.tiles(size, isSmall: isSmall), limit: CGSize = isSmall ? CGSize(width: 900, height: 900) : CGSize(width: 1800, height: 1600)
        if size.width <= limit.width, size.height <= limit.height { #expect(tiles == [.init(area: CGRect(origin: .zero, size: size), from: -.infinity, to: .infinity)]) }
        for tile in tiles {
            #expect(CGRect(origin: .zero, size: size).contains(tile.area) && tile.area.height <= limit.height)
            #expect(tile.area.width <= limit.width || tile.area.width == size.width)
        }
        for y in stride(from: 0, through: size.height, by: 7) {
            let owners = tiles.filter { $0.owns(y) }
            #expect(owners.contains { $0.area.width == size.width })
            for area in owners.map(\.area) {
                #expect(y - area.minY >= 30 || area.minY == 0)
                #expect(area.maxY - y >= 30 || area.maxY == size.height)
            }
        }
        let columns = SecretReader.spans(size.width, limit: limit.width, overlap: 200)
        #expect(columns.first?.lowerBound == 0 && columns.last?.upperBound == size.width)
        #expect(zip(columns, columns.dropFirst()).allSatisfy { $0.upperBound - $1.lowerBound == 200 })
    }
}
