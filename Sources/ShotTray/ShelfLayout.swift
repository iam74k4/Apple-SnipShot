import SwiftUI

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

/// 広げたときの、絵の大きさと間。画面が低いときは、間を詰めてから絵を縮め、なるべく全部を並べる
struct ShelfFit: Equatable {
    var scale: CGFloat = 1
    var spacing: CGFloat = ShelfLayout.itemSpacing
    /// 並べる枚数（縮めても収まらない、ごく低い画面でだけ減る）
    var count = 5

    var thumbnailSize: CGSize { CGSize(width: ShelfLayout.thumbnailSize.width * scale, height: ShelfLayout.thumbnailSize.height * scale) }
    var itemHeight: CGFloat { thumbnailSize.height + ShelfLayout.captionGap + ShelfLayout.captionHeight }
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
    static let itemSpacing: CGFloat = 10
    /// 低い画面での、いちばん狭い間と、いちばん小さい絵
    static let minimumSpacing: CGFloat = 6
    static let minimumScale: CGFloat = 0.55
    /// 束で、後ろの1枚が上にのぞく高さと、のぞかせる枚数
    static let peek: CGFloat = 7
    static let peekingCount = 2
    /// 画面の使える範囲の隅から、見える面までの間（macOS のサムネイルと同じくらい）
    static let margin: CGFloat = 16
    /// フォルダを読めないときの知らせの大きさ（見える面）
    static let problemSize = CGSize(width: 264, height: 150)

    /// 絵のほかに、縦に要る分（余白と「すべて外す」）
    private static var listChrome: CGFloat { (outer + padding) * 2 + clearButtonHeight }

    static func fit(_ count: Int, screenHeight: CGFloat) -> ShelfFit {
        guard count > 0 else { return ShelfFit(count: 0) }
        let room = screenHeight - (margin - outer) * 2 - listChrome
        let each = room / CGFloat(count) - captionGap - captionHeight
        var fit = ShelfFit()
        fit.spacing = min(max((each - thumbnailSize.height).rounded(.down), minimumSpacing), itemSpacing)
        fit.scale = min(max((each - fit.spacing) / thumbnailSize.height, minimumScale), 1)
        fit.count = min(count, max(Int(room / (fit.itemHeight + fit.spacing) + 0.001), 1))
        return fit
    }

    /// 広げた1枚の、光る範囲に足す分。絵と札の周りの間を、隣と重ならないように分ける。✕ がはみ出す上の側に多く取る
    static func reach(spacing: CGFloat) -> EdgeInsets {
        let above = min(spacing, 8)
        return EdgeInsets(top: above, leading: 8, bottom: spacing - above, trailing: 8)
    }

    static func pileSize(count: Int) -> CGSize {
        let peeking = CGFloat(min(max(count - 1, 0), peekingCount))
        return CGSize(
            width: (outer + padding) * 2 + thumbnailSize.width,
            height: (outer + padding) * 2 + thumbnailSize.height + peek * peeking
        )
    }

    static func listSize(_ fit: ShelfFit) -> CGSize {
        CGSize(
            width: (outer + padding) * 2 + thumbnailSize.width,
            height: listChrome + CGFloat(fit.count) * (fit.spacing + fit.itemHeight)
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
