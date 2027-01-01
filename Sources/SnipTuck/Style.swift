import SwiftUI

/// アプリの色。差し色の上の文字は、どの明るさの画面でも読めるように墨にする
enum Style {
    static let accent = Color(red: 1, green: 0.702, blue: 0.251)
    static let onAccent = Color(red: 0.102, green: 0.102, blue: 0.114)
    /// ファイルも消すボタンの地。白い印が読める濃さの赤
    static let destructive = Color(red: 0.78, green: 0.16, blue: 0.14)
    /// 札（時刻・すべて外す）の地。デスクトップの上でも読めるように、暗く敷く
    static let chip = Color(white: 0.09).opacity(0.92)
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
            .background(isEnabled ? AnyShapeStyle(Style.accent) : AnyShapeStyle(.quaternary), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                buttonStyle(.glassProminent).tint(Style.accent).foregroundStyle(Style.onAccent).controlSize(.large)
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
