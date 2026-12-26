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

    private func makeAccess(_ defaults: UserDefaults, isStale: Bool = false, isReadable: @escaping (URL) -> Bool = { _ in true }) -> FolderAccess {
        FolderAccess(
            defaults: defaults,
            makeBookmark: { Data($0.path(percentEncoded: false).utf8) },
            resolveBookmark: { (URL(filePath: String(decoding: $0, as: UTF8.self), directoryHint: .isDirectory), isStale) },
            isReadable: isReadable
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

    @Test func copiesTheImageAndTheFileTogether() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "Screenshot \(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let png = try #require(rep.representation(using: .png, properties: [:]))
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
