import AppKit
import SwiftUI
import Testing
@testable import SnipShot

/// 差し色は使う人が選ぶので、どれを選んでも、その上の文字が読めることを確かめる
@MainActor
struct StyleTests {
    /// システム設定で選べるアクセントカラー（明るい画面）
    private static let accents: [String: NSColor] = [
        "blue": color(0x007AFF), "purple": color(0xA550A7), "pink": color(0xF74F9E), "red": color(0xFF5257),
        "orange": color(0xF7821B), "yellow": color(0xFFC600), "green": color(0x62BA46), "graphite": color(0x8C8C8C),
    ]

    nonisolated private static func color(_ hex: Int) -> NSColor {
        let parts = [16, 8, 0].map { CGFloat((hex >> $0) & 0xFF) / 255 }
        return NSColor(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: 1)
    }

    @Test func textIsReadableOnEveryAccent() {
        for (name, accent) in Self.accents {
            let pair = AccentPair(accent)
            #expect(AccentPair.contrast(pair.fill, pair.text) >= 4.5, "\(name)")
        }
    }

    /// 青には白、黄には墨。黄の地は、暗くして茶色にしない
    @Test func picksTheTextByBrightness() {
        #expect(AccentPair(Self.color(0x007AFF)).text == .white)
        #expect(AccentPair(Self.color(0xFFC600)).text == AccentPair.ink)
        #expect(AccentPair(Self.color(0xFFC600)).fill == Self.color(0xFFC600))
    }

    /// 札は、明るい画面では明るく、暗い画面では暗い。どちらでも文字が読める
    @Test func chipsFollowTheAppearance() throws {
        func white(_ color: Color, _ name: NSAppearance.Name) throws -> CGFloat {
            var value: CGFloat?
            try #require(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                value = NSColor(color).usingColorSpace(.sRGB)?.redComponent
            }
            return try #require(value)
        }
        #expect(try white(Style.chip, .aqua) > 0.9)
        #expect(try white(Style.chip, .darkAqua) < 0.3)
        #expect(try white(Style.onChip, .aqua) < 0.2)
        #expect(try white(Style.onChip, .darkAqua) > 0.9)
    }
}
