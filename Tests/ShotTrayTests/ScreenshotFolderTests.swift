import Foundation
@testable import ShotTray
import Testing

@Suite struct ScreenshotFolderTests {
    private func withFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ShotTrayTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    private func write(_ name: String, in folder: URL, at seconds: TimeInterval) throws {
        let url = folder.appending(path: name)
        try Data().write(to: url)
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSince1970: seconds)], ofItemAtPath: url.path(percentEncoded: false))
    }

    private func names(_ listing: ScreenshotListing) -> [String]? {
        guard case .found(let items) = listing else { return nil }
        return items.map(\.url.lastPathComponent)
    }

    @Test func findsScreenshotsNewestFirst() throws {
        try withFolder { folder in
            try write("Screenshot 1.png", in: folder, at: 1000)
            try write("スクリーンショット 2.png", in: folder, at: 3000)
            try write("画面収録 3.mov", in: folder, at: 2000)
            try write("休みの写真.png", in: folder, at: 4000)
            try write("Screenshot のメモ.txt", in: folder, at: 5000)
            try write(".Screenshot 書きかけ.png", in: folder, at: 6000)
            #expect(names(ScreenshotFolder.recent(in: folder, limit: 10)) == ["スクリーンショット 2.png", "画面収録 3.mov", "Screenshot 1.png"])
            #expect(names(ScreenshotFolder.recent(in: folder, limit: 10, includesVideos: false)) == ["スクリーンショット 2.png", "Screenshot 1.png"])
            #expect(names(ScreenshotFolder.recent(in: folder, limit: 1)) == ["スクリーンショット 2.png"])
        }
    }

    /// 名前を変えていても、macOS の印があればスクリーンショットとみなす
    @Test func recognizesTheMarkOnRenamedFiles() throws {
        try withFolder { folder in
            try write("納品前の確認.png", in: folder, at: 1000)
            let url = folder.appending(path: "納品前の確認.png")
            #expect(!ScreenshotFolder.hasScreenCaptureMark(url))
            let value: [UInt8] = [1]
            #expect(setxattr(url.path(percentEncoded: false), ScreenshotFolder.screenCaptureAttribute, value, value.count, 0, 0) == 0)
            #expect(ScreenshotFolder.hasScreenCaptureMark(url))
            #expect(names(ScreenshotFolder.recent(in: folder, limit: 10)) == ["納品前の確認.png"])
        }
    }

    @Test func reportsAFolderItCannotRead() {
        #expect(ScreenshotFolder.recent(in: URL(filePath: "/no/such/folder"), limit: 10) == .unreadable)
    }

    @Test func arrivalsIgnoreWhatWasThereAndOldFilesThatWereRenamed() {
        let start = Date(timeIntervalSince1970: 1000)
        func shot(_ name: String, _ offset: TimeInterval) -> ScreenshotItem { ScreenshotItem(url: URL(filePath: "/s/\(name)"), date: start.addingTimeInterval(offset)) }
        let old = shot("old.png", -500)
        var arrivals = ScreenshotArrivals(existing: [old], since: start)
        let first = shot("1.png", 1), second = shot("2.png", 2)
        #expect(arrivals.take(from: [second, first, shot("renamed.png", -400), old]) == [first, second])
        #expect(arrivals.take(from: [second, first, old]).isEmpty)
    }

    @Test func agesFollowTheLanguageOfTheApp() {
        let now = Date(timeIntervalSince1970: 100_000)
        #expect(ScreenshotLabel.age(of: now.addingTimeInterval(-180), now: now, locale: Locale(identifier: "ja")).contains("分前"))
        #expect(ScreenshotLabel.age(of: now.addingTimeInterval(-180), now: now, locale: Locale(identifier: "en")).contains("min"))
    }
}
