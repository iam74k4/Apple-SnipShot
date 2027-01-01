import SwiftUI

/// アプリの色。差し色は、システム設定のアクセントカラーに従う
enum Style {
    /// 枠や印の線
    static let accent = Color(nsColor: .controlAccentColor)
    /// 文字をのせる差し色の地と、その文字
    static let accentFill = Color(nsColor: NSColor(name: nil) { AccentPair.current(in: $0).fill })
    static let onAccent = Color(nsColor: NSColor(name: nil) { AccentPair.current(in: $0).text })
    /// ファイルも消すボタンの地。白い印が読める濃さの赤
    static let destructive = Color(red: 0.78, green: 0.16, blue: 0.14)
    /// 札（時刻・すべて外す・知らせ）の地と文字。明るい画面では白、暗い画面では灰色。デスクトップの上でも読めるように、ほとんど透かさない
    static let chip = dynamic(light: NSColor(white: 1, alpha: 0.94), dark: NSColor(white: 0.22, alpha: 0.94))
    static let chipHovered = dynamic(light: NSColor(white: 0.9, alpha: 1), dark: NSColor(white: 0.32, alpha: 1))
    static let chipEdge = dynamic(light: NSColor(white: 0, alpha: 0.16), dark: NSColor(white: 1, alpha: 0.24))
    static let onChip = dynamic(light: NSColor(white: 0.11, alpha: 1), dark: NSColor(white: 1, alpha: 0.92))
    /// 枠と形の違う絵の、余った所
    static let mat = dynamic(light: NSColor(white: 0.89, alpha: 1), dark: NSColor(white: 0.17, alpha: 1))

    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
}

/// 差し色の地と、その上の文字。明るい差し色（黄・橙・緑など）には墨、ほかには白をのせる。
/// 白が読みにくい差し色は、読める濃さ（4.5:1）まで地を暗くする
struct AccentPair: Equatable {
    static let ink = NSColor(srgbRed: 0.102, green: 0.102, blue: 0.114, alpha: 1)

    let fill: NSColor
    let text: NSColor

    init(_ accent: NSColor) {
        let accent = accent.usingColorSpace(.sRGB) ?? .black
        guard Self.luminance(accent) < 0.34 else { (fill, text) = (accent, Self.ink); return }
        var fill = accent
        for step in 1...20 where Self.contrast(fill, .white) < 4.5 {
            fill = accent.blended(withFraction: CGFloat(step) * 0.03, of: .black) ?? accent
        }
        (self.fill, text) = (fill, .white)
    }

    static func current(in appearance: NSAppearance) -> AccentPair {
        var accent = NSColor.controlAccentColor
        appearance.performAsCurrentDrawingAppearance { accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? accent }
        return AccentPair(accent)
    }

    static func contrast(_ a: NSColor, _ b: NSColor) -> CGFloat {
        let (a, b) = (luminance(a), luminance(b))
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private static func luminance(_ color: NSColor) -> CGFloat {
        guard let color = color.usingColorSpace(.sRGB) else { return 0 }
        func linear(_ value: CGFloat) -> CGFloat { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        let red = linear(color.redComponent) * 0.2126
        let green = linear(color.greenComponent) * 0.7152
        return red + green + linear(color.blueComponent) * 0.0722
    }
}

/// 差し色の、押すと進むボタン
struct AccentButtonStyle: ButtonStyle {
    var height: CGFloat = 32
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isEnabled ? AnyShapeStyle(Style.onAccent) : AnyShapeStyle(.secondary))
            .padding(.horizontal, 16)
            .frame(height: height)
            .background(isEnabled ? AnyShapeStyle(Style.accentFill) : AnyShapeStyle(.quaternary), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
    }
}

extension View {
    /// 押すもの。macOS 26 からは Liquid Glass にし、それより前は今までの形のまま
    @ViewBuilder func pressable(isMain: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            if isMain {
                buttonStyle(.glassProminent).tint(Style.accentFill).foregroundStyle(Style.onAccent).controlSize(.large)
            } else {
                buttonStyle(.glass).controlSize(.large)
            }
        } else {
            plainPressable(isMain: isMain)
        }
        #else
        plainPressable(isMain: isMain)
        #endif
    }

    @ViewBuilder private func plainPressable(isMain: Bool) -> some View {
        if isMain { buttonStyle(AccentButtonStyle(height: 28)) } else { controlSize(.large) }
    }
}

/// アプリの印（重なったカード）。メニューバーにも使う
enum TrayGlyph {
    static let menuBarImage: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.set()
            NSBezierPath(roundedRect: NSRect(x: 2.2, y: 7, width: 13.6, height: 8.6), xRadius: 2, yRadius: 2).fill()
            for (from, to, y) in [(4.0, 14.0, 4.7), (5.8, 12.2, 2.4)] {
                let line = NSBezierPath()
                line.lineWidth = 1.4
                line.lineCapStyle = .round
                line.move(to: NSPoint(x: from, y: y))
                line.line(to: NSPoint(x: to, y: y))
                line.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }()
}
