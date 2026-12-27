import AppKit
@testable import SnipTuck
import Testing

/// 小さい画像: 保存し直されたら読み直す・書いている途中なら試し直す・要らなくなったら捨てる
@MainActor
@Suite struct ThumbnailTests {
    private func item(_ url: URL) -> ScreenshotItem { ScreenshotItem(url: url, date: .now) }

    private func color(_ image: NSImage?) -> NSColor? {
        image?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?.colorAt(x: 2, y: 2)?.usingColorSpace(.sRGB)
    }

    @Test func readsAgainWhenTheFileIsRewritten() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let shot = item(folder.appending(path: "Screenshot 1.png"))
        try pngData(color: .red).write(to: shot.url)
        let thumbnails = ShotThumbnails()
        thumbnails.show([shot], for: .shelf)
        thumbnails.show([shot], for: .menu)
        try await eventually { (color(thumbnails.images[shot.url])?.redComponent ?? 0) > 0.9 }
        try pngData(color: .blue).write(to: shot.url, options: .atomic)
        thumbnails.show([shot], for: .shelf)
        try await eventually("新しい絵に替わる") { (color(thumbnails.images[shot.url])?.blueComponent ?? 0) > 0.9 }
        // 片方が見せなくなっても残り、両方が見せなくなったら捨てる
        thumbnails.show([], for: .shelf)
        #expect(thumbnails.images[shot.url] != nil)
        thumbnails.show([], for: .menu)
        #expect(thumbnails.images.isEmpty)
    }

    @Test func triesAgainWhileTheFileIsBeingWritten() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let shot = item(folder.appending(path: "Screenshot 1.png"))
        try Data().write(to: shot.url)
        let thumbnails = ShotThumbnails()
        thumbnails.retryDelays = [0.1, 0.2, 0.4, 0.8]
        thumbnails.show([shot], for: .shelf)
        try await Task.sleep(for: .milliseconds(200))
        #expect(thumbnails.images.isEmpty)
        try pngData().write(to: shot.url)
        try await eventually { thumbnails.images[shot.url] != nil }
    }

    /// 変わっていないファイルは読み直さない。一度に読むのは決まった数まで
    @Test func readsOnlyWhatChangedAndAFewAtATime() async throws {
        actor Counter {
            var (running, most, total) = (0, 0, 0)
            func begin() { running += 1; total += 1; most = max(most, running) }
            func end() { running -= 1 }
        }
        let counter = Counter()
        let image = try #require(NSBitmapImageRep(data: pngData())?.cgImage)
        let box = ThumbnailBox(image: image)
        let shots = (1...8).map { item(URL(filePath: "/tmp/Screenshot \($0).png")) }
        let thumbnails = ShotThumbnails()
        thumbnails.modified = { _ in Date(timeIntervalSince1970: 1) }
        thumbnails.read = { _ in
            await counter.begin()
            try? await Task.sleep(for: .milliseconds(30))
            await counter.end()
            return box
        }
        thumbnails.show(shots, for: .menu)
        try await eventually { thumbnails.images.count == 8 }
        thumbnails.show(shots, for: .menu)
        try await Task.sleep(for: .milliseconds(150))
        #expect(await counter.total == 8)
        #expect(await counter.most <= ShotThumbnails.parallel)
    }
}
