import AppKit
@testable import ShotTray
import Testing

@MainActor
@Suite struct SettingsTests {
    private func withDefaults(_ body: (UserDefaults) -> Void) throws {
        let name = "ShotTrayTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        body(defaults)
    }

    @Test func remembersPreferences() throws {
        try withDefaults { defaults in
            let first = Preferences(defaults: defaults)
            #expect(first.keepsShots && first.includesVideos && first.corner == .right && first.limit == 5 && !first.hasFinishedWelcome)
            var changes = 0
            first.onChange = { changes += 1 }
            first.corner = .left
            first.limit = 3
            first.keepsShots = false
            first.keepsShots = false
            #expect(changes == 3)
            let second = Preferences(defaults: defaults)
            #expect(!second.keepsShots && second.corner == .left && second.limit == 3)
        }
    }

    @Test func ignoresValuesItDoesNotKnow() throws {
        try withDefaults { defaults in
            defaults.set(40, forKey: "limit")
            defaults.set("middle", forKey: "corner")
            let preferences = Preferences(defaults: defaults)
            #expect(preferences.limit == 5)
            #expect(preferences.corner == .right)
        }
    }

    @Test func remembersTheTray() throws {
        try withDefaults { defaults in
            let first = Preferences(defaults: defaults)
            #expect(first.trayMemory == nil)
            var changes = 0
            first.onChange = { changes += 1 }
            first.trayMemory = TrayMemory(names: ["Screenshot 1.png"], isPutAway: true)
            #expect(changes == 0)
            #expect(Preferences(defaults: defaults).trayMemory == TrayMemory(names: ["Screenshot 1.png"], isPutAway: true))
        }
    }

    private func makeAccess(_ defaults: UserDefaults, isStale: Bool = false, isReadable: @escaping (URL) -> Bool = { _ in true }, volume: @escaping () -> String? = { nil }) -> FolderAccess {
        FolderAccess(
            defaults: defaults,
            makeBookmark: { Data($0.path(percentEncoded: false).utf8) },
            resolveBookmark: { (URL(filePath: String(decoding: $0, as: UTF8.self), directoryHint: .isDirectory), isStale) },
            isReadable: isReadable,
            disconnectedVolume: { _ in volume() }
        )
    }

    @Test func remembersTheChosenFolder() throws {
        try withDefaults { defaults in
            let first = makeAccess(defaults)
            first.restore()
            #expect(first.folder == nil && !first.isLost && !first.hasChosen)
            let folder = URL(filePath: "/tmp/shots", directoryHint: .isDirectory)
            #expect(first.adopt(folder))
            let second = makeAccess(defaults)
            second.restore()
            #expect(second.folder == folder && !second.isLost && second.hasChosen)
        }
    }

    /// 開けなくなったら知らせ、また開けるようになったら戻る。同じ状態のままなら、何度確かめても知らせない
    @Test func noticesWhenTheFolderIsLostAndComesBack() throws {
        try withDefaults { defaults in
            var isReadable = true
            let access = makeAccess(defaults, isReadable: { _ in isReadable })
            var changes = 0
            access.onChange = { changes += 1 }
            access.adopt(URL(filePath: "/tmp/shots", directoryHint: .isDirectory))
            isReadable = false
            access.markLost()
            #expect(access.isLost && access.folder == nil && access.hasChosen)
            access.restore()
            access.restore()
            #expect(changes == 2)
            isReadable = true
            access.restore()
            #expect(!access.isLost && access.folder != nil)
            #expect(changes == 3)
        }
    }

    /// ディスクが外れているだけなら、その名前を出す。ゴミ箱に入れたフォルダは、開けても使わない
    @Test func tellsWhyTheFolderIsGone() throws {
        try withDefaults { defaults in
            var volume: String? = "外付け"
            let access = makeAccess(defaults, isReadable: { _ in volume == nil }, volume: { volume })
            access.adopt(URL(filePath: "/Volumes/外付け/shots", directoryHint: .isDirectory))
            access.restore()
            #expect(access.loss == .disconnected("外付け"))
            volume = nil
            access.restore()
            #expect(access.loss == nil && access.folder != nil)
            // 読めるはずなのに読めなかったら、開けないとみなす
            access.recheck()
            #expect(access.loss == .moved)
            access.adopt(URL(filePath: "/Users/someone/.Trash/shots", directoryHint: .isDirectory))
            access.restore()
            #expect(access.loss == .moved && access.folder == nil)
        }
    }

    @Test func readsTheVolumeFromARealBookmark() throws {
        let folder = try temporaryFolder()
        let bookmark = try folder.bookmarkData()
        try FileManager.default.removeItem(at: folder)
        // 内蔵ディスクのフォルダを消しただけなら、ディスクのせいにしない
        #expect(FolderAccess.disconnectedVolume(bookmark) == nil)
    }

    /// 写真の形式は元のデータのまま渡し、TIFF は求められたときに作る。コピーした後にファイルを消しても貼り付けられる
    @Test(arguments: ["heic", "jpg"]) func copiesPhotosAsTheyAre(_ ext: String) throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "Screenshot \(UUID().uuidString).\(ext)")
        let type = ext == "heic" ? "public.heic" : "public.jpeg"
        let source = try #require(CGImageSourceCreateWithData(pngData(width: 64, height: 32) as CFData, nil))
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type as CFString, 1, nil))
        CGImageDestinationAddImageFromSource(destination, source, 0, nil)
        try #require(CGImageDestinationFinalize(destination))
        let original = try Data(contentsOf: url)
        let pasteboard = NSPasteboard(name: .init("ShotTrayTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        #expect(ShotFiles.write(ScreenshotItem(url: url, date: .now), to: pasteboard))
        try FileManager.default.removeItem(at: url)
        #expect(pasteboard.data(forType: .init(type)) == original)
        let tiff = try #require(pasteboard.data(forType: .tiff))
        #expect(NSBitmapImageRep(data: tiff)?.pixelsWide == 64)
    }

    @Test func copiesTheImageAndTheFileTogether() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "Screenshot \(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let png = try pngData()
        try png.write(to: url)
        let pasteboard = NSPasteboard(name: .init("ShotTrayTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        #expect(ShotFiles.write(ScreenshotItem(url: url, date: .now), to: pasteboard))
        #expect(pasteboard.data(forType: .png) == png)
        #expect(pasteboard.string(forType: .fileURL) == url.absoluteString)
        #expect(ShotFiles.imageThumbnail(of: url)?.width == 8)
        // 無くなったファイルでは、クリップボードを空にしない
        #expect(!ShotFiles.write(ScreenshotItem(url: URL(filePath: "/no/such.png"), date: .now), to: pasteboard))
        #expect(pasteboard.data(forType: .png) == png)
    }
}
