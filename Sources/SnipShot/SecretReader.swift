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
        let size = CGSize(width: image.width, height: image.height), isSmall = scale < 1.5
        var texts: [Text] = []
        for tile in tiles(size, isSmall: isSmall) { merge(try recognize(image, in: tile.area, isSmall: isSmall).filter { tile.owns($0.rect.midY) }, into: &texts) }
        let found = SecretRules.hits(in: texts.map { .init(text: $0.text.string, rect: $0.rect) }).compactMap { hit in
            texts[hit.line].box(hit.range).map { Found(rect: padded($0, in: size), kind: hit.kind) }
        }
        let words = texts.enumerated().flatMap { index, text in
            SecretRules.words(in: text.text.string).compactMap { range in text.box(range).map { Word(rect: padded($0, in: size), line: index) } }
        }
        return Reading(found: found, words: words)
    }

    /// 1つずつ読む。読んでいる途中でやめて別の1枚を開くと、前の分がまだ動いていることがある
    private static let turn = NSLock()

    private static func recognize(_ image: CGImage, in area: CGRect, isSmall: Bool) throws -> [Text] {
        guard let part = image.cropping(to: area) else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["ja-JP", "en-US"]
        // 直されると、番号や鍵の文字が変わる
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: isSmall ? enlarged(part) ?? part : part)
        try turn.withLock { try handler.perform([request]) }
        return (request.results ?? []).compactMap { $0.topCandidates(1).first }.map { Text(text: $0, area: area) }
    }

    // MARK: 分けて読む

    /// 一度に読む所。大きな画像をまるごと読ませると、縦長では下のほうが抜け、広くて文字の少ない画面では1行も読まれないことがある。
    /// 大きさは、架空の画面20枚（そのまま・縦に積む・2列に並べる）と、数行だけの画面で測って決めた
    struct Tile: Equatable {
        var area: CGRect
        /// 受け持つ高さ。上下の隣とは重ねて読み、重なりの真ん中で分ける（端で切れた行を使わない）
        var from: CGFloat
        var to: CGFloat

        /// 同じ行でも、読む所によって高さが少しずれる。境目の行がどこからも漏れないように、少し広く受け持つ
        func owns(_ y: CGFloat) -> Bool { y >= from - 10 && y < to + 10 }
    }

    /// 上から帯に分け、幅が広ければ、帯の全体と、横に分けたものの両方を読む（全体だけでは抜け、分けるだけでは長い行が切れる）
    static func tiles(_ size: CGSize, isSmall: Bool) -> [Tile] {
        let limit = isSmall ? CGSize(width: 900, height: 900) : CGSize(width: 1800, height: 1600)
        let overlap = isSmall ? CGSize(width: 200, height: 80) : CGSize(width: 400, height: 160)
        let rows = spans(size.height, limit: limit.height, overlap: overlap.height)
        var columns = spans(size.width, limit: limit.width, overlap: overlap.width)
        if columns.count > 1 { columns.insert(0...size.width, at: 0) }
        var tiles: [Tile] = []
        for (index, row) in rows.enumerated() {
            let from: CGFloat = index == 0 ? -.infinity : row.lowerBound + overlap.height / 2
            let to: CGFloat = index == rows.count - 1 ? .infinity : row.upperBound - overlap.height / 2
            for column in columns {
                let area = CGRect(x: column.lowerBound, y: row.lowerBound, width: column.upperBound - column.lowerBound, height: row.upperBound - row.lowerBound)
                tiles.append(Tile(area: area, from: from, to: to))
            }
        }
        return tiles
    }

    /// 0 から length までを、limit 以下の長さで、overlap ずつ重ねて分ける
    static func spans(_ length: CGFloat, limit: CGFloat, overlap: CGFloat) -> [ClosedRange<CGFloat>] {
        guard length > limit else { return [0...length] }
        let count = Int(((length - overlap) / (limit - overlap)).rounded(.up))
        let step: CGFloat = (length - overlap) / CGFloat(count)
        var spans: [ClosedRange<CGFloat>] = []
        for index in 0..<count {
            let start: CGFloat = (step * CGFloat(index)).rounded(.down)
            let next: CGFloat = (step * CGFloat(index + 1)).rounded(.down)
            spans.append(start...(index == count - 1 ? length : next + overlap))
        }
        return spans
    }

    /// 2回読んだ行は、長く読めたほうを残す
    private static func merge(_ new: [Text], into texts: inout [Text]) {
        let old = texts
        for text in new where !old.contains(where: { $0.isSame(as: text) && $0.rect.width * 1.1 >= text.rect.width }) {
            texts.removeAll { $0.isSame(as: text) && $0.rect.width * 1.1 < text.rect.width }
            texts.append(text)
        }
    }

    /// 読めた1行と、それを読んだ所
    private struct Text {
        let text: VNRecognizedText
        let area: CGRect
        let rect: CGRect

        init(text: VNRecognizedText, area: CGRect) {
            (self.text, self.area) = (text, area)
            rect = SecretReader.box(of: text, NSRange(location: 0, length: text.string.utf16.count), in: area) ?? .zero
        }

        func box(_ range: NSRange) -> CGRect? { SecretReader.box(of: text, range, in: area) }

        func isSame(as other: Text) -> Bool {
            let shared = rect.intersection(other.rect)
            return !shared.isNull && shared.width * shared.height > min(rect.width * rect.height, other.rect.width * other.rect.height) / 2
        }
    }

    private static func enlarged(_ image: CGImage) -> CGImage? {
        let size = CGSize(width: image.width * 2, height: image.height * 2)
        guard max(size.width, size.height) <= 8192, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }

    private static func box(of text: VNRecognizedText, _ range: NSRange, in area: CGRect) -> CGRect? {
        guard let range = Range(range, in: text.string), let box = try? text.boundingBox(for: range)?.boundingBox else { return nil }
        return CGRect(x: area.minX + box.minX * area.width, y: area.minY + (1 - box.maxY) * area.height, width: box.width * area.width, height: box.height * area.height)
    }

    /// 文字の端が残らないように、少し広げる
    private static func padded(_ rect: CGRect, in size: CGSize) -> CGRect {
        rect.insetBy(dx: -rect.height * 0.2, dy: -rect.height * 0.12).intersection(CGRect(origin: .zero, size: size))
    }
}
