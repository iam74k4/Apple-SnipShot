import SwiftUI

/// ディスプレイ1台分の座標（AppKit のグローバル座標。原点は主画面の左下）
struct ScreenGeometry: Equatable {
    var frame: CGRect
    /// メニューバーと Dock を除いた範囲
    var visibleFrame: CGRect
    /// 1pt に並ぶ画素の数
    var scale: CGFloat = 2

    @MainActor
    static func current() -> [ScreenGeometry] {
        NSScreen.screens.map { ScreenGeometry(frame: $0.frame, visibleFrame: $0.visibleFrame, scale: $0.backingScaleFactor) }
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
    /// 上の2つの札の、左右の余白（日本語でも、2つ並べて絵の幅に収まるように）
    static let chipPadding: CGFloat = 8
    /// 画像の上に出す時刻の札
    static let captionHeight: CGFloat = 18
    static let captionGap: CGFloat = 4
    static let itemSpacing: CGFloat = 10
    /// 低い画面での、いちばん狭い間と、いちばん小さい絵
    static let minimumSpacing: CGFloat = 6
    static let minimumScale: CGFloat = 0.55
    /// 束で、後ろの1枚が上にのぞく高さと、のぞかせる枚数
    static let peek: CGFloat = 7
    static let peekingCount = 2
    /// しばらく触らないときの、小さい束の絵と、後ろの1枚がのぞく高さ
    static let shrunkSize = CGSize(width: 56, height: 35)
    static let shrunkPeek: CGFloat = 3
    /// 画面の使える範囲の隅から、見える面までの間（macOS のサムネールと同じくらい）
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

    /// 広げた1枚の、光る範囲に足す分。絵と札の周りの間を、隣と半分ずつ分ける。横は ✕ がはみ出す分も足す
    static func reach(spacing: CGFloat) -> EdgeInsets {
        EdgeInsets(top: spacing / 2, leading: 8, bottom: spacing / 2, trailing: 8)
    }

    private static func peeking(_ count: Int) -> CGFloat { CGFloat(min(max(count - 1, 0), peekingCount)) }

    static func pileSize(count: Int) -> CGSize {
        CGSize(
            width: (outer + padding) * 2 + thumbnailSize.width,
            height: (outer + padding) * 2 + thumbnailSize.height + peek * peeking(count)
        )
    }

    /// 小さい束は、内側の余白を持たず、隅に寄せる
    static func shrunkPileSize(count: Int) -> CGSize {
        CGSize(width: outer * 2 + shrunkSize.width, height: outer * 2 + shrunkSize.height + shrunkPeek * peeking(count))
    }

    static func listSize(_ fit: ShelfFit) -> CGSize {
        CGSize(
            width: (outer + padding) * 2 + thumbnailSize.width,
            height: listChrome + CGFloat(fit.count) * (fit.spacing + fit.itemHeight)
        )
    }

    /// 中身を置く面。どの見せ方でも収まる大きさ
    static func canvasSize(in screen: ScreenGeometry) -> CGSize {
        CGSize(width: max(problemPanelSize.width, pileSize(count: 1).width), height: screen.visibleFrame.height)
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

    // MARK: 大きく見せる1枚

    /// トレイの絵と、大きく見せる1枚の間（✕ が絵からはみ出す分も空ける）
    static let previewGap: CGFloat = 20
    /// 画面の幅の、どこまで使うか（作業中の画面を覆いきらない）
    static let previewWidthShare: CGFloat = 0.6
    /// トレイの絵より、これだけ大きく見せられなければ出さない（小さい範囲を撮ったものは、トレイの絵で足りる）
    static let previewWorth: CGFloat = 1.3

    /// 大きく見せられる、いちばん大きい絵
    static func previewRoom(in screen: ScreenGeometry) -> CGSize {
        let visible = screen.visibleFrame
        let trayWidth = margin + padding + thumbnailSize.width + previewGap
        return CGSize(
            width: max(min(visible.width * previewWidthShare, visible.width - trayWidth - margin), 0),
            height: max(visible.height - margin * 2, 0)
        )
    }

    /// 乗せた1枚（card。画面の座標）の横に、高さの真ん中をそろえて置く。画素より大きくは引き伸ばさない。出すほど大きくならなければ nil
    static func previewFrame(pixels: CGSize, card: CGRect, corner: ShelfCorner, in screen: ScreenGeometry) -> CGRect? {
        guard pixels.width > 0, pixels.height > 0, card.width > 0 else { return nil }
        let natural = CGSize(width: pixels.width / screen.scale, height: pixels.height / screen.scale)
        let room = previewRoom(in: screen)
        let scale = min(1, room.width / natural.width, room.height / natural.height)
        // トレイの絵は、元が小さければ引き伸ばしてある
        let inTray = min(thumbnailSize.width / natural.width, thumbnailSize.height / natural.height)
        guard scale >= inTray * previewWorth else { return nil }
        let size = CGSize(width: natural.width * scale, height: natural.height * scale)
        let visible = screen.visibleFrame
        return CGRect(
            x: corner == .right ? card.minX - previewGap - size.width : card.maxX + previewGap,
            y: min(max(card.midY - size.height / 2, visible.minY + margin), visible.maxY - margin - size.height),
            width: size.width,
            height: size.height
        ).integral
    }
}
