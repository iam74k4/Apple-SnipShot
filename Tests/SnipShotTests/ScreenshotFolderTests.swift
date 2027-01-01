import Foundation
@testable import SnipShot
import Testing

@Suite struct ScreenshotFolderTests {
    private func withFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "SnipShotTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    private func write(_ name: String, in folder: URL, at seconds: TimeInterval) throws {
        let url = folder.appending(path: name)
        try Data().write(to: url)
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSince1970: seconds), .modificationDate: Date(timeIntervalSince1970: seconds)], ofItemAtPath: url.path(percentEncoded: false))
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

    /// 名前を変えていても、macOS の印のどれか1つがあればスクリーンショットか収録とみなす
    @Test(arguments: ScreenshotFolder.marks) func recognizesTheMarkOnRenamedFiles(_ mark: String) throws {
        try withFolder { folder in
            try write("納品前の確認.png", in: folder, at: 1000)
            let url = folder.appending(path: "納品前の確認.png")
            #expect(!ScreenshotFolder.hasScreenCaptureMark(url))
            let value: [UInt8] = [1]
            #expect(setxattr(url.path(percentEncoded: false), mark, value, value.count, 0, 0) == 0)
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

    /// 名前を変えた・上書き保存したものは、見たもの。同じ名前で撮り直したものは、新しいもの
    @Test func arrivalsKnowAFileByItsBirthAndItsPlaceOrNumber() {
        let start = Date(timeIntervalSince1970: 1000)
        func shot(_ name: String, _ offset: TimeInterval, _ number: UInt64) -> ScreenshotItem {
            ScreenshotItem(url: URL(filePath: "/s/\(name)"), date: start.addingTimeInterval(offset), number: number)
        }
        var arrivals = ScreenshotArrivals(existing: [], since: start) { $0.lastPathComponent == "a.png" }
        #expect(arrivals.take(from: [shot("a.png", 1, 11)]).count == 1)
        #expect(arrivals.take(from: [shot("改名.png", 1, 11)]).isEmpty)
        #expect(arrivals.take(from: [shot("改名.png", 1, 12)]).isEmpty, "保存し直すと番号だけが変わる")
        // 一覧からいったん消えても、覚えている
        #expect(arrivals.take(from: []).isEmpty)
        #expect(arrivals.take(from: [shot("a.png", 1, 11)]).isEmpty)
        #expect(arrivals.take(from: [shot("a.png", 9, 13)]).count == 1, "撮り直し")
        #expect(arrivals.take(from: [shot("改名.png", 10, 16)]).isEmpty, "別のファイルで置き換えて保存すると、作った時刻も変わるが、macOS の印が消える")
        // 時計が1時間戻っても、その後に撮ったものは新しい
        #expect(arrivals.take(from: [shot("b.png", -3600, 14)]).isEmpty)
        arrivals.clockChanged(to: start.addingTimeInterval(-3700))
        #expect(arrivals.take(from: [shot("c.png", -3600, 15)]).count == 1)
    }

    /// フォルダが動いた後も、もう見たものの上書きを新しいとはみなさない。まだ見ていない1枚は新しい
    @Test func arrivalsFollowAMovedFolder() {
        let start = Date(timeIntervalSince1970: 1000)
        func shot(_ path: String, _ offset: TimeInterval, _ number: UInt64) -> ScreenshotItem {
            ScreenshotItem(url: URL(filePath: path), date: start.addingTimeInterval(offset), number: number)
        }
        var arrivals = ScreenshotArrivals(existing: [shot("/a/old.png", -500, 1)], since: start) { _ in false }.moved(to: [shot("/b/new.png", 5, 2), shot("/b/old.png", -500, 1)])
        #expect(arrivals.take(from: [shot("/b/new.png", 5, 2), shot("/b/old.png", 9, 3)]) == [shot("/b/new.png", 5, 2)])
    }

    /// 長い収録は、撮り終えた時刻で並べる
    @Test func datesARecordingByWhenItEnded() throws {
        try withFolder { folder in
            try write("Screen Recording 1.mov", in: folder, at: 1000)
            let url = folder.appending(path: "Screen Recording 1.mov")
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1600)], ofItemAtPath: url.path(percentEncoded: false))
            let item = try #require(ScreenshotFolder.item(at: url))
            #expect(item.date.timeIntervalSince1970 == 1600 && item.created.timeIntervalSince1970 == 1000 && item.number != nil)
        }
    }

    @Test func agesFollowTheLanguageOfTheApp() {
        let now = Date(timeIntervalSince1970: 100_000_000)
        #expect(ScreenshotLabel.age(of: now.addingTimeInterval(-86_400), now: now, locale: Locale(identifier: "en")) == "Yesterday")
        // 1週間より前は、日付で出す
        #expect(ScreenshotLabel.age(of: now.addingTimeInterval(-20 * 86_400), now: now, locale: Locale(identifier: "ja")).contains("1973"))
        #expect(ScreenshotLabel.age(of: now.addingTimeInterval(-180), now: now, locale: Locale(identifier: "ja")).contains("分前"))
        #expect(ScreenshotLabel.age(of: now.addingTimeInterval(-180), now: now, locale: Locale(identifier: "en")).contains("min"))
    }
}
