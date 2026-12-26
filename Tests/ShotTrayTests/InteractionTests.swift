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
        let folder = FileManager.default.temporaryDirectory.appending(path: "ShotTrayWrong-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "ShotTrayTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: folder) }
        let access = FolderAccess(defaults: defaults, makeBookmark: { _ in Data([1]) })
        let recent = RecentShots()
        #expect(!recent.looksWrong(access))
        access.adopt(folder)
        recent.load(from: access.folder, includesVideos: true)
        // 探し終えるまでは、何も言わない
        #expect(!recent.looksWrong(access))
        for _ in 0..<40 where !recent.hasLoaded { try await Task.sleep(for: .milliseconds(50)) }
        #expect(recent.looksWrong(access))
        try Data().write(to: folder.appending(path: "Screenshot 1.png"))
        recent.load(from: access.folder, includesVideos: true)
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
        recent.load(from: URL(filePath: "/no/such/folder"), includesVideos: true)
        try await eventually { asked == 1 }
        #expect(!recent.hasLoaded)
    }
}
