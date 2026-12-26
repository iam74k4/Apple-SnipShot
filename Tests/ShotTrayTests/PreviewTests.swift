import AppKit
@testable import ShotTray
import SwiftUI
import Testing

/// 見た目の確認用に、画面を PNG に書き出す: SHOTTRAY_PREVIEWS=<フォルダ> swift test --filter PreviewTests（英語は SHOTTRAY_LANGUAGE=en も付ける）
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SHOTTRAY_PREVIEWS"] != nil)) struct PreviewTests {
    private let now = Date(timeIntervalSince1970: 100_000)

    init() {
        let language = ProcessInfo.processInfo.environment["SHOTTRAY_LANGUAGE"] ?? "ja"
        translationLocale = Locale(identifier: language)
        guard language != "ja" else { return }
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        translationBundle = Bundle(url: root.appending(path: "bundle/\(language).lproj")) ?? .main
    }

    private func samples() -> ([ScreenshotItem], [URL: NSImage]) {
        let specs: [(String, TimeInterval, CGSize, NSColor)] = [
            ("1.png", 5, .init(width: 1600, height: 1000), .systemTeal), ("2.png", 200, .init(width: 900, height: 1300), .systemIndigo),
            ("3.mov", 750, .init(width: 1920, height: 1080), .systemPink), ("4.png", 2400, .init(width: 1600, height: 400), .systemGreen),
            ("5.png", 4000, .init(width: 1200, height: 900), .systemBrown), ("6.png", 90_000, .init(width: 1600, height: 1000), .systemBlue),
        ]
        var images: [URL: NSImage] = [:]
        let items = specs.map { name, age, size, color in
            let url = URL(filePath: "/tmp/Screenshot \(name)")
            images[url] = NSImage(size: size, flipped: true) { rect in
                NSColor.white.setFill(); rect.fill()
                color.setFill(); NSRect(x: 0, y: 0, width: rect.width, height: rect.height * 0.16).fill()
                for row in 0..<5 { NSRect(x: rect.width * 0.08, y: rect.height * (0.27 + 0.13 * CGFloat(row)), width: rect.width * (0.8 - 0.11 * CGFloat(row)), height: rect.height * 0.05).fill() }
                return true
            }
            return ScreenshotItem(url: url, date: now.addingTimeInterval(-age))
        }
        return (items, images)
    }

    private func save(_ name: String, _ view: some View, size: CGSize? = nil, dark: Bool = true) async throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["SHOTTRAY_PREVIEWS"] ?? "/tmp")
        let hosting = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size ?? hosting.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(700))
        let rep = try #require(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        try #require(rep.representation(using: .png, properties: [:])).write(to: folder.appending(path: name + ".png"))
        window.close()
    }

    private func access(chosen: Bool) throws -> FolderAccess {
        let defaults = try #require(UserDefaults(suiteName: "ShotTrayPreview"))
        defaults.removePersistentDomain(forName: "ShotTrayPreview")
        let access = FolderAccess(defaults: defaults, makeBookmark: { _ in Data([1]) }, resolveBookmark: { _ in throw CocoaError(.fileNoSuchFile) })
        if chosen, let desktop = FolderAccess.desktop { access.adopt(desktop) }
        return access
    }

    @Test func shelf() async throws {
        let (items, images) = samples()
        let store = ShelfStore()
        (store.items, store.thumbnails, store.now) = (Array(items.prefix(5)), images, now)
        try await save("shelf-pile", ShelfView(store: store, actions: .init()), size: ShelfLayout.pileSize(count: 5))
        store.isExpanded = true
        let size = ShelfLayout.listSize(visible: 5)
        store.pointer = CGPoint(x: size.width / 2, y: size.height - 230)
        try await save("shelf-list", ShelfView(store: store, actions: .init()), size: size)
        store.hasProblem = true
        try await save("shelf-problem", ShelfView(store: store, actions: .init()), size: ShelfLayout.problemPanelSize)
    }

    @Test func menu() async throws {
        let (items, images) = samples()
        let recent = RecentShots()
        recent.preview(items: items, thumbnails: images, now: now)
        let preferences = Preferences(defaults: try #require(UserDefaults(suiteName: "ShotTrayPreview")))
        try await save("menu", RecentMenuView(recent: recent, access: access(chosen: true), preferences: preferences, actions: .init()))
        try await save("menu-no-folder", RecentMenuView(recent: RecentShots(), access: access(chosen: false), preferences: preferences, actions: .init()))
    }

    @Test func windows() async throws {
        try await save("welcome", WelcomeView(access: access(chosen: false), recent: RecentShots(), onChooseFolder: {}, onStart: {}))
        try await save("welcome-light", WelcomeView(access: access(chosen: true), recent: RecentShots(), onChooseFolder: {}, onStart: {}), dark: false)
        let preferences = Preferences(defaults: try #require(UserDefaults(suiteName: "ShotTrayPreview")))
        try await save("settings", SettingsView(preferences: preferences, access: access(chosen: true), recent: RecentShots(), launchAtLogin: LaunchAtLogin(), onChooseFolder: {}))
        try await save("toast", ToastView(text: "スクリーンショットをコピーしました"))
    }

    /// スクショが1枚も無いフォルダを選んだとき
    @Test func wrongFolder() async throws {
        let recent = RecentShots()
        recent.preview(items: [], thumbnails: [:], now: now)
        let access = try access(chosen: false)
        access.adopt(URL(filePath: "/Users/Shared", directoryHint: .isDirectory))
        let preferences = Preferences(defaults: try #require(UserDefaults(suiteName: "ShotTrayPreview")))
        try await save("wrong-menu", RecentMenuView(recent: recent, access: access, preferences: preferences, actions: .init()))
        try await save("wrong-welcome", WelcomeView(access: access, recent: recent, onChooseFolder: {}, onStart: {}))
        try await save("wrong-settings", SettingsView(preferences: preferences, access: access, recent: recent, launchAtLogin: LaunchAtLogin(), onChooseFolder: {}))
    }
}
