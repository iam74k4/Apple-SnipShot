// アプリのアイコンを描く: swift scripts/make-icon.swift <書き出す .iconset>
// 墨の地に、重なったカード。いちばん手前の1枚が差し色で、撮る範囲の角の印が付く
import AppKit

let output = URL(filePath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func gray(_ value: CGFloat) -> NSColor { NSColor(srgbRed: value, green: value, blue: value * 1.02, alpha: 1) }
let ink = NSColor(srgbRed: 0.09, green: 0.09, blue: 0.102, alpha: 1)
let accent = NSColor(srgbRed: 1, green: 0.702, blue: 0.251, alpha: 1)

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // 1024 の図を縮める。左上が原点
    let transform = NSAffineTransform()
    transform.translateX(by: 0, yBy: CGFloat(pixels))
    transform.scaleX(by: CGFloat(pixels) / 1024, yBy: -CGFloat(pixels) / 1024)
    transform.concat()
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
    }
    box(100, 100, 824, 824, 186, gray(0.27))
    box(106, 106, 812, 812, 180, ink)
    box(362, 282, 300, 120, 36, gray(0.44))
    box(310, 344, 404, 140, 42, gray(0.70))
    box(256, 414, 512, 340, 58, accent)
    ink.setStroke()
    for (x, y, dx, dy) in [(344.0, 502.0, 1.0, 1.0), (680.0, 666.0, -1.0, -1.0)] {
        let mark = NSBezierPath()
        mark.lineWidth = 34
        mark.lineCapStyle = .round
        mark.lineJoinStyle = .round
        mark.move(to: NSPoint(x: x, y: y + 62 * dy))
        mark.line(to: NSPoint(x: x, y: y))
        mark.line(to: NSPoint(x: x + 62 * dx, y: y))
        mark.stroke()
    }
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: output.appending(path: "icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: output.appending(path: "icon_\(size)x\(size)@2x.png"))
}
