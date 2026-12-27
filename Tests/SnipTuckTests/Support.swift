import AppKit
@testable import SnipTuck
import Testing

/// 画面の外に置いた画面。テストのトレイが、使っている人の画面に出ないように
let hiddenScreen = ScreenGeometry(frame: CGRect(x: -30_000, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: -30_000, y: 70, width: 1440, height: 805))

func temporaryFolder(_ name: String = "SnipTuckTests") throws -> URL {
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
        .init(copy: { _ in }, copyAll: {}, open: { _ in }, close: { _ in }, remove: { _ in }, reveal: { _ in }, trash: { _ in }, dragItem: { _ in NSItemProvider() },
              dragAll: { _, _ in }, hover: { _, _ in }, expand: {}, clearAll: {}, putAway: {}, dismissProblem: {}, chooseFolder: {})
    }
}

extension RecentMenuActions {
    static var none: RecentMenuActions {
        .init(copy: { _ in }, place: { _ in }, toggleTray: {}, chooseFolder: {}, openFolder: {}, openSettings: {}, quit: {})
    }
}

@MainActor
func eventually(_ what: Comment = "", within seconds: Double = 4, _ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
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
