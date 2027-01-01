import CoreGraphics
import Foundation
import Vision

/// 画像の文字を読み、隠したいものの場所を見つける。読むのはこの Mac の中だけで、外には送らない
enum SecretReader {
    /// 画像の中の1か所。場所は左上が原点で、画像の画素で数える
    struct Found: Equatable, Sendable {
        var rect: CGRect
        var kind: SecretKind
    }

    /// 押して塗れる単語。line は、同じ行の単語をつなげるための番号
    struct Word: Equatable, Sendable {
        var rect: CGRect
        var line: Int
    }

    struct Reading: Equatable, Sendable {
        var found: [Found] = []
        var words: [Word] = []
    }

    /// scale は、画面の 1pt に並ぶ画素の数。等倍の画面の小さい文字は、広げてから読む（そのままだと、番号の読み違いが増える）
    static func read(_ image: CGImage, scale: CGFloat = 2) throws -> Reading {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["ja-JP", "en-US"]
        // 直されると、番号や鍵の文字が変わる
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: scale < 1.5 ? enlarged(image) ?? image : image).perform([request])
        let size = CGSize(width: image.width, height: image.height)
        let texts = (request.results ?? []).compactMap { $0.topCandidates(1).first }
        let lines = texts.map { text in
            SecretRules.Line(text: text.string, rect: box(of: text, NSRange(location: 0, length: text.string.utf16.count), in: size) ?? .zero)
        }
        let found = SecretRules.hits(in: lines).compactMap { hit in
            box(of: texts[hit.line], hit.range, in: size).map { Found(rect: padded($0, in: size), kind: hit.kind) }
        }
        let words = texts.enumerated().flatMap { index, text in
            SecretRules.words(in: text.string).compactMap { range in box(of: text, range, in: size).map { Word(rect: padded($0, in: size), line: index) } }
        }
        return Reading(found: found, words: words)
    }

    private static func enlarged(_ image: CGImage) -> CGImage? {
        let size = CGSize(width: image.width * 2, height: image.height * 2)
        guard max(size.width, size.height) <= 8192, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }

    private static func box(of text: VNRecognizedText, _ range: NSRange, in size: CGSize) -> CGRect? {
        guard let range = Range(range, in: text.string), let box = try? text.boundingBox(for: range)?.boundingBox else { return nil }
        return CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height, width: box.width * size.width, height: box.height * size.height)
    }

    /// 文字の端が残らないように、少し広げる
    private static func padded(_ rect: CGRect, in size: CGSize) -> CGRect {
        rect.insetBy(dx: -rect.height * 0.2, dy: -rect.height * 0.12).intersection(CGRect(origin: .zero, size: size))
    }
}
