import AppKit
@testable import SnipTuck
import SwiftUI
import Testing

/// 見た目の確認用に、画面を PNG に書き出す: SNIPTUCK_PREVIEWS=<フォルダ> swift test --filter PreviewTests（英語は SNIPTUCK_LANGUAGE=en も付ける）
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SNIPTUCK_PREVIEWS"] != nil)) struct PreviewTests {
    private let now = Date(timeIntervalSince1970: 100_000)

    init() {
        let language = ProcessInfo.processInfo.environment["SNIPTUCK_LANGUAGE"] ?? "ja"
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
        let folder = URL(filePath: ProcessInfo.processInfo.environment["SNIPTUCK_PREVIEWS"] ?? "/tmp")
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

    /// まっさらな設定。置いた一時フォルダは、macOS が片づける
    private func defaults() throws -> UserDefaults { try temporaryDefaults(in: temporaryFolder("SnipTuckPreview")) }

    private func access(chosen: Bool, awaits: Bool = false) throws -> FolderAccess {
        let access = FolderAccess(defaults: try defaults(), makeBookmark: { _ in Data([1]) }, resolveBookmark: { _ in throw CocoaError(.fileNoSuchFile) })
        if chosen, let desktop = FolderAccess.desktop { access.adopt(desktop) }
        if !awaits { access.shotArrived() }
        return access
    }

    @Test func shelf() async throws {
        let (items, images) = samples()
        let store = ShelfStore()
        let thumbnails = ShotThumbnails()
        thumbnails.preview(images)
        (store.items, store.now) = (Array(items.prefix(5)), now)
        try await save("shelf-pile", ShelfView(store: store, thumbnails: thumbnails, actions: .none), size: ShelfLayout.pileSize(count: 5))
        store.isShrunk = true
        try await save("shelf-shrunk", ShelfView(store: store, thumbnails: thumbnails, actions: .none), size: ShelfLayout.shrunkPileSize(count: 5))
        try await save("shelf-shrunk-light", ShelfView(store: store, thumbnails: thumbnails, actions: .none), size: ShelfLayout.shrunkPileSize(count: 5), dark: false)
        try await save("shot-preview", ShotPreviewView(image: try #require(images[items[0].url]), isVideo: false), size: CGSize(width: 824, height: 524))
        store.isExpanded = true
        for (name, height, dark) in [("shelf-list", 805, true), ("shelf-list-light", 805, false), ("shelf-list-low", 560, true)] as [(String, CGFloat, Bool)] {
            store.fit = ShelfLayout.fit(5, screenHeight: height)
            let size = ShelfLayout.listSize(store.fit)
            store.pointer = CGPoint(x: size.width / 2, y: size.height - 230 * store.fit.scale)
            try await save(name, ShelfView(store: store, thumbnails: thumbnails, actions: .none), size: size, dark: dark)
        }
        // ✕ で、ファイルもゴミ箱に入れる設定
        store.trashesOnClose = true
        store.fit = ShelfLayout.fit(5, screenHeight: 805)
        store.pointer = CGPoint(x: ShelfLayout.listSize(store.fit).width / 2, y: ShelfLayout.listSize(store.fit).height - 230)
        try await save("shelf-list-trash", ShelfView(store: store, thumbnails: thumbnails, actions: .none), size: ShelfLayout.listSize(store.fit))
        for (name, loss, dark) in [("shelf-problem", .moved, true), ("shelf-disconnected", .disconnected("撮影用の外付けディスク"), false),
                                    ("shelf-disconnected-long", .disconnected("社内マニュアル撮影用の外付けディスク（二〇二六年度・予備その二）"), true)] as [(String, FolderAccess.Loss, Bool)] {
            store.loss = loss
            try await save(name, ShelfView(store: store, thumbnails: thumbnails, actions: .none), size: ShelfLayout.problemPanelSize, dark: dark)
        }
    }

    @Test func menu() async throws {
        let (items, images) = samples()
        let recent = RecentShots()
        recent.preview(items: items, now: now)
        recent.thumbnails.preview(images)
        let tray = ShelfStore()
        tray.items = items
        let preferences = Preferences(defaults: try defaults())
        try await save("menu", RecentMenuView(recent: recent, access: access(chosen: true), tray: tray, preferences: preferences, actions: .none))
        try await save("menu-light", RecentMenuView(recent: recent, access: access(chosen: true), tray: tray, preferences: preferences, actions: .none), dark: false)
        try await save("menu-empty-tray", RecentMenuView(recent: recent, access: access(chosen: true), tray: ShelfStore(), preferences: preferences, actions: .none))
        try await save("menu-no-folder", RecentMenuView(recent: RecentShots(), access: access(chosen: false), tray: ShelfStore(), preferences: preferences, actions: .none))
    }

    private func welcome(_ access: FolderAccess, _ recent: RecentShots, hasArrived: Bool = false) -> WelcomeView {
        let progress = WelcomeProgress()
        progress.hasArrived = hasArrived
        return WelcomeView(access: access, recent: recent, progress: progress, launchAtLogin: LaunchAtLogin(), onChooseFolder: {}, onStart: {})
    }

    @Test func windows() async throws {
        let recent = RecentShots()
        recent.preview(items: samples().0.reversed(), now: now)
        try await save("welcome", welcome(access(chosen: false), RecentShots()))
        try await save("welcome-light", welcome(access(chosen: true), recent), dark: false)
        try await save("welcome-arrived", welcome(access(chosen: true), recent, hasArrived: true))
        let preferences = Preferences(defaults: try defaults())
        for (name, dark) in [("settings", true), ("settings-light", false)] {
            try await save(name, SettingsView(preferences: preferences, access: access(chosen: true), recent: RecentShots(), launchAtLogin: LaunchAtLogin(), permission: ScreenPermission(check: { false }), onChooseFolder: {}), dark: dark)
        }
        // 保存先を替えて、まだ1枚も届いていないとき
        for (name, dark) in [("settings-awaiting", true), ("settings-awaiting-light", false)] {
            try await save(name, SettingsView(preferences: preferences, access: access(chosen: true, awaits: true), recent: RecentShots(), launchAtLogin: LaunchAtLogin(), permission: ScreenPermission(check: { false }), onChooseFolder: {}), dark: dark)
        }
        preferences.trashesOnClose = true
        try await save("settings-trash", SettingsView(preferences: preferences, access: access(chosen: true), recent: RecentShots(), launchAtLogin: LaunchAtLogin(), permission: ScreenPermission(check: { false }), onChooseFolder: {}))
        preferences.trashesOnClose = false
        // なぞって撮る設定を入れて、まだ許可していないとき
        preferences.tracesToCapture = true
        try await save("settings-permission", SettingsView(preferences: preferences, access: access(chosen: true), recent: RecentShots(), launchAtLogin: LaunchAtLogin(), permission: ScreenPermission(check: { false }), onChooseFolder: {}))
        try await save("toast", ToastView(text: tr("スクリーンショットをコピーしました"), isCopy: true))
        try await save("toast-light", ToastView(text: tr("スクリーンショットをコピーしました"), isCopy: true), dark: false)
    }

    @Test func mask() async throws {
        let image = try #require(samples().1.values.first { $0.size.width == 900 }?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let picture = ShotFiles.Picture(image: image, scale: 2)
        let edit = MaskEdit(size: CGSize(width: image.width, height: image.height), marks: [CGRect(x: 80, y: 380, width: 420, height: 50), CGRect(x: 80, y: 560, width: 300, height: 50)])
        let editor = MaskEditor(item: ScreenshotItem(url: URL(filePath: "/tmp/Screenshot 1.png"), date: now), picture: picture, edit: edit)
        for (name, dark) in [("mask", true), ("mask-light", false)] {
            try await save(name, MaskView(editor: editor, fit: .init(picture, in: CGSize(width: 1440, height: 805)), onCancel: {}, onFinish: {}), dark: dark)
        }
        // 縦に長い画像（送って見せる）
        let context = try #require(CGContext(data: nil, width: image.width, height: image.height * 4, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for index in 0..<4 { context.draw(image, in: CGRect(x: 0, y: image.height * index, width: image.width, height: image.height)) }
        let tall = ShotFiles.Picture(image: try #require(context.makeImage()), scale: 2)
        let long = MaskEditor(item: editor.item, picture: tall, edit: MaskEdit(size: CGSize(width: image.width, height: image.height * 4), marks: edit.marks))
        try await save("mask-tall", MaskView(editor: long, fit: .init(tall, in: CGSize(width: 1440, height: 805)), onCancel: {}, onFinish: {}))
    }

    /// なぞっている間の幕（明るい地の上。窓は出さない）
    @Test func shade() throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["SNIPTUCK_PREVIEWS"] ?? "/tmp")
        let screen = Trace.Screen(id: 0, frame: CGRect(x: 0, y: 0, width: 900, height: 560), scale: 2)
        let shade = TraceShade(.init(CGPoint(x: 180, y: 420), CGPoint(x: 620, y: 150), on: screen))
        let layer = try #require(shade.view?.layer)
        let context = try #require(CGContext(data: nil, width: 1800, height: 1120, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: 2, y: 2)
        context.setFillColor(NSColor(white: 0.95, alpha: 1).cgColor)
        context.fill(screen.frame)
        for case let sublayer in layer.sublayers ?? [] {
            sublayer.displayIfNeeded()
            context.saveGState()
            context.translateBy(x: sublayer.frame.minX, y: sublayer.frame.minY)
            sublayer.render(in: context)
            context.restoreGState()
        }
        let image = try #require(context.makeImage())
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])).write(to: folder.appending(path: "shade.png"))
    }

    /// スクショが1枚も無いフォルダを選んだとき
    @Test func wrongFolder() async throws {
        let recent = RecentShots()
        recent.preview(items: [], now: now)
        let access = try access(chosen: false)
        access.adopt(URL(filePath: "/Users/Shared", directoryHint: .isDirectory))
        let preferences = Preferences(defaults: try defaults())
        try await save("wrong-menu", RecentMenuView(recent: recent, access: access, tray: ShelfStore(), preferences: preferences, actions: .none))
        try await save("wrong-welcome", welcome(access, recent))
        try await save("wrong-settings", SettingsView(preferences: preferences, access: access, recent: recent, launchAtLogin: LaunchAtLogin(), permission: ScreenPermission(check: { false }), onChooseFolder: {}))
    }
}
