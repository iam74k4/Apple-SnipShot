import AppKit
@testable import SnipTuck
import ServiceManagement
import SwiftUI
import Testing

@MainActor
@Suite struct SettingsTests {
    private func withDefaults(_ body: (UserDefaults) -> Void) throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        body(try temporaryDefaults(in: folder))
    }

    @Test func remembersPreferences() throws {
        try withDefaults { defaults in
            let first = Preferences(defaults: defaults)
            #expect(first.keepsShots && first.includesVideos && first.corner == .right && first.limit == 5 && first.dropsOld && !first.trashesOnClose && first.shrinksWhenIdle && !first.tracesToCapture && !first.copiesOnCapture)
            var changes = 0
            first.onChange = { changes += 1 }
            first.corner = .left
            first.limit = 3
            first.dropsOld = false
            first.trashesOnClose = true
            first.shrinksWhenIdle = false
            first.tracesToCapture = true
            first.copiesOnCapture = true
            first.keepsShots = false
            first.keepsShots = false
            #expect(changes == 8)
            let second = Preferences(defaults: defaults)
            #expect(!second.keepsShots && second.corner == .left && second.limit == 3 && !second.dropsOld && second.trashesOnClose && !second.shrinksWhenIdle && second.tracesToCapture && second.copiesOnCapture)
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

    /// 低い画面でも、設定の窓は画面に収まる。高い画面では、全部を一度に見せる
    @Test func settingsFitLowScreens() throws {
        try withDefaults { defaults in
            @MainActor func height(on screen: CGFloat) -> CGFloat {
                NSHostingView(rootView: SettingsView(
                    preferences: Preferences(defaults: defaults), access: FolderAccess(defaults: defaults), recent: RecentShots(),
                    launchAtLogin: LaunchAtLogin(), permission: ScreenPermission(check: { false }), onChooseFolder: {}, maxHeight: SettingsView.maxHeight(on: screen)
                )).fittingSize.height
            }
            #expect(height(on: 600) <= 552)
            #expect(height(on: 1400) == height(on: 1100))
            #expect(height(on: 1100) > 552)
        }
    }

    /// ログイン項目: 許可を待つだけなら失敗とは言わない。断られたら言い、後で変わったら消す
    @Test func reportsLoginItemFailuresOnlyWhenNothingChanged() {
        var status = SMAppService.Status.notRegistered
        var next = SMAppService.Status.requiresApproval
        let login = LaunchAtLogin(service: LoginItem(
            status: { status },
            register: { status = next; throw CocoaError(.userCancelled) },
            unregister: { status = .notRegistered }
        ))
        login.set(true)
        #expect(login.isOn && login.needsApproval && !login.hasFailed)
        status = .enabled
        login.refresh()
        #expect(login.isOn && !login.needsApproval && !login.hasFailed)
        login.set(false)
        #expect(!login.isOn && !login.hasFailed)
        next = .notRegistered
        login.set(true)
        #expect(!login.isOn && login.hasFailed)
        login.refresh()
        #expect(login.hasFailed)
        status = .enabled
        login.refresh()
        #expect(!login.hasFailed)
    }

    /// 開けるのに一覧を読めないフォルダ: 確かめ直すたびに「開けた」と言って、知らせを出し直さない。読めるようになったら開く
    @Test func staysLostUntilTheFolderCanBeListed() throws {
        try withDefaults { defaults in
            var canList = false, changes = 0
            let folder = URL(filePath: "/SnipTuckTests/shots", directoryHint: .isDirectory)
            let access = FolderAccess(defaults: defaults, makeBookmark: { _ in Data([1]) }, resolveBookmark: { _ in (folder, false) },
                                      isReadable: { _ in true }, canList: { _ in canList }, disconnectedVolume: { _ in nil })
            access.adopt(folder)
            access.onChange = { changes += 1 }
            access.markLost()
            for _ in 0..<3 { access.restore() }
            #expect(access.isLost && changes == 1)
            canList = true
            access.restore()
            #expect(!access.isLost && access.folder == folder && changes == 2)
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
            isReadable: isReadable, canList: isReadable,
            disconnectedVolume: { _ in volume() }
        )
    }

    @Test func remembersTheChosenFolder() throws {
        try withDefaults { defaults in
            let first = makeAccess(defaults)
            first.restore()
            #expect(first.folder == nil && !first.isLost && !first.hasChosen)
            let folder = URL(filePath: "/SnipTuckTests/shots", directoryHint: .isDirectory)
            #expect(first.adopt(folder))
            let second = makeAccess(defaults)
            second.restore()
            #expect(second.folder == folder && !second.isLost && second.hasChosen)
        }
    }

    /// 保存先を替えたら、1枚届くまで「まだ届いていない」とする（開き直しても続く）。同じフォルダを選び直しただけなら、変えない
    @Test func waitsForTheFirstShotAfterChoosingAFolder() throws {
        try withDefaults { defaults in
            let first = makeAccess(defaults)
            #expect(!first.awaitsFirstShot)
            let folder = URL(filePath: "/SnipTuckTests/shots", directoryHint: .isDirectory)
            first.adopt(folder)
            #expect(first.awaitsFirstShot && makeAccess(defaults).awaitsFirstShot)
            first.shotArrived()
            #expect(!first.awaitsFirstShot && !makeAccess(defaults).awaitsFirstShot)
            first.adopt(folder)
            #expect(!first.awaitsFirstShot)
            first.adopt(URL(filePath: "/SnipTuckTests/other", directoryHint: .isDirectory))
            #expect(first.awaitsFirstShot)
        }
    }

    /// 開けなくなったら知らせ、また開けるようになったら戻る。同じ状態のままなら、何度確かめても知らせない
    @Test func noticesWhenTheFolderIsLostAndComesBack() throws {
        try withDefaults { defaults in
            var isReadable = true
            let access = makeAccess(defaults, isReadable: { _ in isReadable })
            var changes = 0
            access.onChange = { changes += 1 }
            access.adopt(URL(filePath: "/SnipTuckTests/shots", directoryHint: .isDirectory))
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
        let pasteboard = NSPasteboard(name: .init("SnipTuckTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        #expect(ShotFiles.write([ScreenshotItem(url: url, date: .now)], to: pasteboard))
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
        let pasteboard = NSPasteboard(name: .init("SnipTuckTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        #expect(ShotFiles.write([ScreenshotItem(url: url, date: .now)], to: pasteboard))
        #expect(pasteboard.data(forType: .png) == png)
        #expect(pasteboard.string(forType: .fileURL) == url.absoluteString)
        #expect(ShotFiles.imageThumbnail(of: url)?.width == 8)
        // まとめてコピーすると、1枚ずつ別の項目になる。順番も変わらない
        let other = FileManager.default.temporaryDirectory.appending(path: "Screenshot \(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: other) }
        try pngData(width: 9).write(to: other)
        #expect(ShotFiles.write([other, url].map { ScreenshotItem(url: $0, date: .now) }, to: pasteboard))
        #expect(pasteboard.pasteboardItems?.map { $0.string(forType: .fileURL) } == [other.absoluteString, url.absoluteString])
        #expect(!ShotFiles.write([url, URL(filePath: "/no/such.png")].map { ScreenshotItem(url: $0, date: .now) }, to: pasteboard))
        #expect(pasteboard.pasteboardItems?.count == 2)
        #expect(ShotFiles.write([ScreenshotItem(url: url, date: .now)], to: pasteboard))
        // 無くなったファイルでは、クリップボードを空にしない
        #expect(!ShotFiles.write([ScreenshotItem(url: URL(filePath: "/no/such.png"), date: .now)], to: pasteboard))
        #expect(pasteboard.data(forType: .png) == png)
    }
}
