import Darwin
import Foundation

/// フォルダの中身が変わったら知らせる（kqueue。ファイルの中身は読まない）。続けて変わったら、少しためて1回だけ知らせる
@MainActor
final class FolderWatcher {
    /// 中身が変わった
    var onChange: (() -> Void)?
    /// フォルダそのものが消えた・名前が変わった
    var onFolderGone: (() -> Void)?
    private var source: (any DispatchSourceFileSystemObject)?
    private var pending: DispatchWorkItem?
    /// ためる長さ。ほかのファイルが増え続けていても、これより遅れない
    static let settleDelay: TimeInterval = 0.3

    /// 見張り始める。開けなければ false
    @discardableResult
    func watch(_ folder: URL) -> Bool {
        stop()
        let descriptor = open(folder.path(percentEncoded: false), O_EVTONLY)
        guard descriptor >= 0 else { return false }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .delete, .rename, .revoke], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let source = self.source else { return }
                Log.shelf.debug("フォルダの変化 \(source.data.rawValue)")
                if source.data.isDisjoint(with: [.delete, .rename, .revoke]) {
                    self.scheduleChange()
                } else {
                    self.stop()
                    self.onFolderGone?()
                }
            }
        }
        source.setCancelHandler { close(descriptor) }
        self.source = source
        source.resume()
        return true
    }

    func stop() {
        pending?.cancel()
        pending = nil
        source?.cancel()
        source = nil
    }

    private func scheduleChange() {
        guard pending == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.pending = nil
                self?.onChange?()
            }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay, execute: work)
    }
}
