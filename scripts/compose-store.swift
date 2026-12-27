// App Store の画像（2880×1800、透明なしの PNG）を作る。make store-images が呼ぶ。
// 共通の背景（make-backdrop.swift）の上に、左に文、右にアプリの画面（StoreImageTests が書き出した PNG）を置く。
// 文と配置は store-images.json。左の文の位置・字・色は、全アプリで同じ決まり（skill app-promo-media の4）で、変えてよいのは差し色だけ。
// 座標は、左下が原点の pt（1440×900）。
// 使い方: compose-store <store-images.json> <ja か en> <部品のフォルダ> <出力のフォルダ>
import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers

struct Visual: Decodable {
    var image: String
    var width: Double
    // 置き方はどれか1つ: 真ん中、右下の角、上の辺の真ん中
    var center: [Double]?
    var corner: [Double]?
    var top: [Double]?
    var shadow: Bool?
}
struct Words: Decodable {
    var eyebrow: String
    var headline: [String]
    var description: [String]
    /// 記号（SF Symbols）・文・札
    var bullets: [[String]]
}
struct Page: Decodable {
    var visuals: [Visual]
    var isMenuOpen: Bool?
    var pointer: [Double]?
    var keys: [[String]]?
    var ja: Words
    var en: Words
}
struct Spec: Decodable { var accent: String; var images: [Page] }

func fail(_ message: String) -> Never { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(2) }
let args = CommandLine.arguments
guard args.count == 5, ["ja", "en"].contains(args[2]) else { fail("使い方: compose-store <store-images.json> <ja か en> <部品のフォルダ> <出力のフォルダ>") }
let (isJapanese, parts, output) = (args[2] == "ja", URL(fileURLWithPath: args[3]), URL(fileURLWithPath: args[4]))
let spec: Spec
do { spec = try JSONDecoder().decode(Spec.self, from: Data(contentsOf: URL(fileURLWithPath: args[1]))) } catch { fail("\(args[1]) を読めません: \(error)") }
guard let accent = Int(spec.accent, radix: 16) else { fail("accent は 16 進 6 桁で") }

let size = CGSize(width: 1440, height: 900)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha) }
func load(_ name: String) -> CGImage {
    let url = parts.appendingPathComponent(name + ".png")
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fail("画像を読めません: \(url.path)") }
    return image
}
/// 日本語はヒラギノ角ゴ、英語は macOS の字
func font(_ size: CGFloat, _ japanese: String, _ latin: NSFont.Weight) -> CTFont {
    isJapanese ? CTFontCreateWithName("HiraginoSans-\(japanese)" as CFString, size, nil) : NSFont.systemFont(ofSize: size, weight: latin) as CTFont
}
func line(_ string: String, _ font: CTFont, _ color: CGColor) -> (line: CTLine, width: CGFloat) {
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.init(kCTFontAttributeName as String): font, .init(kCTForegroundColorAttributeName as String): color]))
    return (line, CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)))
}

func draw(_ page: Page, in context: CGContext) {
    func text(_ string: String, _ font: CTFont, _ color: CGColor, x: CGFloat, y: CGFloat, limit: CGFloat = 600) {
        let (line, width) = line(string, font, color)
        // 右の画面に掛かる長さの文は、見つけて直す
        if x + width > limit { fail("「\(string)」が長すぎます（右端 \(Int(x + width))、\(Int(limit)) まで）") }
        context.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(line, context)
    }
    func box(_ rect: CGRect, radius: CGFloat, _ color: CGColor) {
        context.setFillColor(color)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
    }
    func symbol(_ name: String, center: CGPoint, size: CGFloat, _ color: NSColor) {
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: .semibold).applying(.init(paletteColors: [color]))) else { fail("SF Symbols に \(name) がありません") }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: CGRect(x: center.x - image.size.width / 2, y: center.y - image.size.height / 2, width: image.size.width, height: image.size.height))
    }

    context.draw(load(page.isMenuOpen == true ? "backdrop-open" : "backdrop"), in: CGRect(origin: .zero, size: size))
    for visual in page.visuals {
        let image = load(visual.image)
        let width = CGFloat(visual.width), height = width * CGFloat(image.height) / CGFloat(image.width)
        let origin: CGPoint
        if let center = visual.center { origin = CGPoint(x: center[0] - width / 2, y: center[1] - height / 2) }
        else if let corner = visual.corner { origin = CGPoint(x: corner[0] - width, y: corner[1]) }
        else if let top = visual.top { origin = CGPoint(x: top[0] - width / 2, y: top[1] - height) }
        else { fail("\(visual.image) の置き場所がありません") }
        context.saveGState()
        if visual.shadow == true { context.setShadow(offset: CGSize(width: 0, height: -18), blur: 44, color: rgb(0x000000, 0.5)) }
        context.draw(image, in: CGRect(origin: origin, size: CGSize(width: width, height: height)))
        context.restoreGState()
    }

    let words = isJapanese ? page.ja : page.en
    text(words.eyebrow, font(17, "W6", .semibold), rgb(accent), x: 80, y: 636)
    for (index, string) in words.headline.enumerated() { text(string, font(46, "W7", .bold), rgb(0xFFFFFF), x: 78, y: 582 - 60 * CGFloat(index)) }
    for (index, string) in words.description.enumerated() { text(string, font(17, "W3", .regular), rgb(0xB9BEC4), x: 80, y: 444 - 33 * CGFloat(index)) }
    // 説明が1行なら、箇条をその分だけ上げる
    let first: CGFloat = words.description.count > 1 ? 348 : 381
    let light = NSColor(cgColor: rgb(accent))!.blended(withFraction: 0.37, of: .white)!
    for (index, bullet) in words.bullets.enumerated() {
        let y = first - 52 * CGFloat(index)
        let square = CGRect(x: 80, y: y - 11, width: 36, height: 36)
        box(square, radius: 8, rgb(accent, 0.22))
        symbol(bullet[0], center: CGPoint(x: square.midX, y: square.midY), size: 15, light)
        let tag = line(bullet[2], font(14, "W6", .semibold), rgb(0xFFFFFF))
        let pill = CGRect(x: 580 - tag.width - 28, y: y - 9, width: tag.width + 28, height: 32)
        text(bullet[1], font(18, "W6", .semibold), rgb(0xFFFFFF), x: 132, y: y, limit: pill.minX - 12)
        box(pill, radius: 16, rgb(0xFFFFFF, 0.1))
        context.textPosition = CGPoint(x: pill.minX + 14, y: y + 2)
        CTLineDraw(tag.line, context)
    }

    // 押しているキーの図（右下）
    if let keys = page.keys {
        var x: CGFloat = 1380
        for key in keys.reversed() {
            let cap = CGRect(x: x - 132, y: 96, width: 132, height: 84)
            box(cap.offsetBy(dx: 0, dy: -4), radius: 14, rgb(0x000000, 0.45))
            box(cap, radius: 14, rgb(accent))
            let sign = line(key[0], NSFont.systemFont(ofSize: 26, weight: .semibold), rgb(0x1A1A1D)), name = line(key[1], NSFont.systemFont(ofSize: 17, weight: .semibold), rgb(0x1A1A1D))
            context.textPosition = CGPoint(x: cap.midX - sign.width / 2, y: cap.minY + 44)
            CTLineDraw(sign.line, context)
            context.textPosition = CGPoint(x: cap.midX - name.width / 2, y: cap.minY + 16)
            CTLineDraw(name.line, context)
            x = cap.minX - 16
        }
    }

    // ポインタ（macOS の矢印。先端を指定の位置に）
    if let point = page.pointer {
        let height: CGFloat = 30
        let path = CGMutablePath()
        path.addLines(between: [(0, 0), (0, 0.80), (0.20, 0.62), (0.33, 0.95), (0.46, 0.90), (0.33, 0.58), (0.58, 0.58)].map { CGPoint(x: point[0] + $0.0 * height, y: point[1] - $0.1 * height) })
        path.closeSubpath()
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -1.5), blur: 3, color: rgb(0x000000, 0.45))
        context.addPath(path); context.setFillColor(rgb(0x000000)); context.fillPath()
        context.restoreGState()
        context.addPath(path); context.setStrokeColor(rgb(0xFFFFFF)); context.setLineWidth(1.8); context.setLineJoin(.round); context.strokePath()
    }
}

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for (index, page) in spec.images.enumerated() {
    // App Store は、透明のある画像を受け付けない
    guard let context = CGContext(data: nil, width: 2880, height: 1800, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fail("画像を用意できません") }
    context.scaleBy(x: 2, y: 2)
    context.interpolationQuality = .high
    draw(page, in: context)
    let url = output.appendingPathComponent("\(index + 1).png")
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { fail("書き出せません: \(url.path)") }
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { fail("書き出せません: \(url.path)") }
}
print("\(output.path): \(spec.images.count)枚")
