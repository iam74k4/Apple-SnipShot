import AppKit
import Observation

/// 小さい画像の入れ物。トレイとメニューで同じものを使う。
/// ファイルの更新時刻も覚えておき、書き込んで保存し直されたら読み直す。読めなかったもの（まだ書いている途中など）は、間を空けて試し直す
@MainActor
@Observable
final class ShotThumbnails {
    /// 誰が見せているか（どちらも見せなくなった画像は捨てる）
    enum User: Hashable { case shelf, menu }

    private(set) var images: [URL: NSImage] = [:]

    /// 読んだときの更新時刻
    @ObservationIgnored private var stamps: [URL: Date] = [:]
    @ObservationIgnored private var wanted: [User: [ScreenshotItem]] = [:]
    @ObservationIgnored private var waiting: [Request] = []
    @ObservationIgnored private var running: [URL: Task<Void, Never>] = [:]

    private struct Request {
        var item: ScreenshotItem
        /// 何回目の試し直しか
        var attempt = 0
    }

    /// 一度に読む数（大きな画像を何枚も同時に開かない）
    static let parallel = 3

    // 差し替えられるもの（テスト）
    @ObservationIgnored var modified: @Sendable (URL) -> Date? = { ShotFiles.modified($0) }
    @ObservationIgnored var read: @Sendable (ScreenshotItem) async -> ThumbnailBox = { await ShotFiles.thumbnail(of: $0) }
    /// 読めなかったときに、試し直すまでの間
    @ObservationIgnored var retryDelays: [TimeInterval] = [0.5, 1, 2, 4]

    /// 見せるものを伝える。まだ無い画像と、ファイルが新しくなった画像を読む
    func show(_ items: [ScreenshotItem], for user: User) {
        wanted[user] = items
        let urls = Set(wanted.values.joined().map(\.url))
        for url in Array(images.keys) where !urls.contains(url) { images[url] = nil }
        stamps = stamps.filter { urls.contains($0.key) }
        for (url, task) in running where !urls.contains(url) {
            task.cancel()
            running[url] = nil
        }
        waiting.removeAll { !urls.contains($0.item.url) }
        for item in items { request(.init(item: item)) }
        startNext()
    }

    /// 名前が変わったファイルの画像を引き継ぐ
    func rename(_ old: URL, to new: URL) {
        images[new] = images.removeValue(forKey: old)
        stamps[new] = stamps.removeValue(forKey: old)
    }

    private func request(_ request: Request) {
        let url = request.item.url
        guard running[url] == nil, !waiting.contains(where: { $0.item.url == url }) else { return }
        waiting.append(request)
        startNext()
    }

    private func startNext() {
        while running.count < Self.parallel, !waiting.isEmpty { start(waiting.removeFirst()) }
    }

    private func start(_ request: Request) {
        let (item, url) = (request.item, request.item.url)
        let (known, modified, read) = (images[url] == nil ? nil : stamps[url], self.modified, self.read)
        running[url] = Task { [weak self] in
            let stamp = await Task.detached(priority: .userInitiated) { modified(url) }.value
            // 前に読んだときのままなら、読み直さない
            let isCurrent = stamp != nil && stamp == known
            let box = isCurrent || stamp == nil ? nil : await read(item)
            guard let self, !Task.isCancelled else { return }
            self.running[url] = nil
            if let image = box?.image {
                self.images[url] = NSImage(cgImage: image, size: .zero)
                self.stamps[url] = stamp
            } else if !isCurrent {
                self.retry(request)
            }
            self.startNext()
        }
    }

    private func retry(_ request: Request) {
        guard request.attempt < retryDelays.count else { return }
        let delay = retryDelays[request.attempt]
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, self.wanted.values.joined().contains(where: { $0.url == request.item.url }) else { return }
            self.request(.init(item: request.item, attempt: request.attempt + 1))
        }
    }

    #if DEBUG
    /// 見た目の確認用
    func preview(_ images: [URL: NSImage]) { self.images = images }
    #endif
}
