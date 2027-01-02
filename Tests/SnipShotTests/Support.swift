import AppKit
@testable import SnipShot
import Testing

/// 画面の外に置いた画面。テストのトレイが、使っている人の画面に出ないように
let hiddenScreen = ScreenGeometry(frame: CGRect(x: -30_000, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: -30_000, y: 70, width: 1440, height: 805))

func temporaryFolder(_ name: String = "SnipShotTests") throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

/// 試験だけで使う設定。folder の中に書くので、folder を消せば残らない
/// （名前で作ると、消しても空のファイルが ~/Library/Preferences に残り、流すたびに増える）。
/// 試験の中で名前を変えたり動かしたりするフォルダには置かない（書いた値が消えることがある）
func temporaryDefaults(in folder: URL) throws -> UserDefaults {
    try #require(UserDefaults(suiteName: folder.appending(path: "defaults").path(percentEncoded: false)))
}

extension ShelfActions {
    /// 押しても何もしない
    static var none: ShelfActions {
        .init(copy: { _ in }, copyAll: {}, open: { _ in }, close: { _ in }, remove: { _ in }, reveal: { _ in }, trash: { _ in }, dragItem: { _, _, _, _ in },
              dragAll: { _, _ in }, hover: { _, _ in }, mask: { _ in }, expand: {}, clearAll: {}, putAway: {}, dismissProblem: {}, chooseFolder: {})
    }
}

extension RecentMenuActions {
    static var none: RecentMenuActions {
        .init(copy: { _ in }, place: { _ in }, toggleTray: {}, chooseFolder: {}, openFolder: {}, openSettings: {}, quit: {})
    }
}

/// そうなるまで待つ。CI の起動したての Mac では、文字を読むテストが裏のスレッドを使い切り、4秒では順番が回ってこないことがある。
/// 説明に空の文字を渡さない。Xcode 16.4 では、失敗を書き出すところでプロセスごと落ち、どのテストの失敗か分からなくなる
@MainActor
func eventually(_ what: Comment? = nil, within seconds: Double = 15, _ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
    let limit = Date().addingTimeInterval(seconds)
    while !condition(), Date() < limit { try await Task.sleep(for: .milliseconds(30)) }
    #expect(condition(), what, sourceLocation: sourceLocation)
}

func pngData(width: Int = 8, height: Int = 4, color: NSColor = .red) throws -> Data {
    let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    color.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    NSGraphicsContext.restoreGraphicsState()
    return try #require(rep.representation(using: .png, properties: [:]))
}

/// macOS のドラッグの代わり。始まった回数と、渡すものの種類だけを覚える。
/// 本物を始めると、テストの「離す」は窓にだけ送るので終わらず、残りのテストがドラッグの待ちの中で動く。そこへ人がマウスを
/// 動かすと、ドラッグの終わりにメインの RunLoop まで止まり、残りのテストを飛ばして終了コード 0 で終わる
@MainActor
enum SystemDrag {
    private(set) static var count = 0
    /// 最後に始まったドラッグが渡すもの（1つずつ）
    private(set) static var types: [[NSPasteboard.PasteboardType]] = []

    /// 触れると、このプロセスの間ずっと置き換わる
    static let stub: Void = {
        let begin: @convention(block) (NSView, NSArray, AnyObject, AnyObject) -> NSDraggingSession = { _, items, _, _ in
            MainActor.assumeIsolated {
                count += 1
                types = items.compactMap { ($0 as? NSDraggingItem)?.item as? NSPasteboardWriting }.map { $0.writableTypes(for: .general) }
            }
            return NSDraggingSession()
        }
        guard let method = class_getInstanceMethod(NSView.self, #selector(NSView.beginDraggingSession(with:event:source:))) else { return }
        method_setImplementation(method, imp_implementationWithBlock(begin))
    }()
}
