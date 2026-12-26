import AppKit
@testable import ShotTray
import Testing

/// 画面の外に置いた画面。テストのトレイが、使っている人の画面に出ないように
let hiddenScreen = ScreenGeometry(frame: CGRect(x: -30_000, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: -30_000, y: 70, width: 1440, height: 805))

func temporaryFolder(_ name: String = "ShotTrayTests") throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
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
