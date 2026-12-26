import AppKit

/// ディスプレイ1台分の座標（AppKit のグローバル座標。原点は主画面の左下）
struct ScreenGeometry: Equatable {
    var frame: CGRect
    /// メニューバーと Dock を除いた範囲
    var visibleFrame: CGRect

    @MainActor
    static func current() -> [ScreenGeometry] {
        NSScreen.screens.map { ScreenGeometry(frame: $0.frame, visibleFrame: $0.visibleFrame) }
    }

    /// point のある画面。どこにも入っていなければ、一番近い画面
    static func containing(_ point: CGPoint, in screens: [ScreenGeometry]) -> ScreenGeometry? {
        screens.first { $0.frame.contains(point) } ?? screens.min { distance(point, $0.frame) < distance(point, $1.frame) }
    }

    private static func distance(_ point: CGPoint, _ rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return hypot(dx, dy)
    }
}

/// トレイの寸法と置き場所。画面に触れない純粋な計算。
/// ふだんは1枚分の「束」（新しい1枚の後ろに古いものが少しのぞく）。ポインタを乗せると、上へ広げて1枚ずつ浮かせて並べる
enum ShelfLayout {
    static let thumbnailSize = CGSize(width: 184, height: 115)
    static let padding: CGFloat = 10
    /// 影を描くための、パネルの外側の透明な余白
    static let outer: CGFloat = 12
    static let clearButtonHeight: CGFloat = 24
    /// 画像の下に出す時刻の札
    static let captionHeight: CGFloat = 18
    static let captionGap: CGFloat = 4
    static var itemHeight: CGFloat { thumbnailSize.height + captionGap + captionHeight }
    static let itemSpacing: CGFloat = 10
    /// 束で、後ろの1枚が上にのぞく高さと、のぞかせる枚数
    static let peek: CGFloat = 7
    static let peekingCount = 2
    /// 画面の使える範囲の隅から、見える面までの間（macOS のサムネイルと同じくらい）
    static let margin: CGFloat = 16
    /// フォルダを読めないときの知らせの大きさ（見える面）
    static let problemSize = CGSize(width: 264, height: 150)

    /// 広げたときに、画面の高さに収まる枚数
    static func visibleCount(_ count: Int, screenHeight: CGFloat) -> Int {
        let room = screenHeight - margin * 2 - padding * 2 - clearButtonHeight
        let fits = Int((room / (itemHeight + itemSpacing)).rounded(.down))
        return min(count, max(fits, 1))
    }

    static func pileSize(count: Int) -> CGSize {
        let peeking = CGFloat(min(max(count - 1, 0), peekingCount))
        return CGSize(
            width: (outer + padding) * 2 + thumbnailSize.width,
            height: (outer + padding) * 2 + thumbnailSize.height + peek * peeking
        )
    }

    static func listSize(visible: Int) -> CGSize {
        CGSize(
            width: (outer + padding) * 2 + thumbnailSize.width,
            height: (outer + padding) * 2 + clearButtonHeight + CGFloat(visible) * (itemSpacing + itemHeight)
        )
    }

    static var problemPanelSize: CGSize {
        CGSize(width: problemSize.width + outer * 2, height: problemSize.height + outer * 2)
    }

    /// 使える範囲の下の隅に置く。大きさが変わっても下の端は動かさず、上へ伸び縮みする。
    /// 透明な余白（outer）の分だけ隅に寄せ、見える面と隅の間を margin にする
    static func frame(size: CGSize, corner: ShelfCorner, in screen: ScreenGeometry) -> CGRect {
        let visible = screen.visibleFrame
        let inset = margin - outer
        return CGRect(
            x: corner == .right ? visible.maxX - inset - size.width : visible.minX + inset,
            y: visible.minY + inset,
            width: size.width,
            height: min(size.height, visible.height - inset * 2)
        ).integral
    }
}
