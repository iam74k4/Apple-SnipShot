import AppKit
import SwiftUI

/// なぞっている間、始めた画面に重ねる幕。選んだところだけを明るく残す。
/// 形（path）を変えるだけにして、大きい画面でも全体を描き直さない
@MainActor
final class TraceShade {
    private let panel: NSPanel
    private let dim = CAShapeLayer()
    private let edge = CAShapeLayer()
    private let label = CATextLayer()

    init(_ area: Trace.Area) {
        panel = NSPanel(contentRect: area.screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hideFromCaptures()
        // 隠したアプリを、幕を出すだけで起こさない
        panel.canHide = false
        // はっきり書かないと、透明な所のクリックは下のアプリに届く。やめるクリックは、幕で受け取る
        panel.ignoresMouseEvents = false

        let view = NSView()
        view.layer = CALayer()
        view.wantsLayer = true
        dim.fillRule = .evenOdd
        dim.fillColor = NSColor.black.withAlphaComponent(0.3).cgColor
        edge.fillColor = nil
        edge.strokeColor = NSColor.controlAccentColor.cgColor
        edge.lineWidth = 1.5
        label.backgroundColor = NSColor.black.withAlphaComponent(0.75).cgColor
        label.cornerRadius = 4
        label.alignmentMode = .center
        for layer in [dim, edge, label] {
            layer.contentsScale = area.screen.scale
            view.layer?.addSublayer(layer)
        }
        panel.contentView = view
        panel.setFrame(area.screen.frame, display: false)
        show(area)
    }

    func open() { panel.orderFrontRegardless() }
    func close() { panel.orderOut(nil) }

    func show(_ area: Trace.Area) {
        let size = area.screen.frame.size
        let path = CGMutablePath()
        path.addRects([CGRect(origin: .zero, size: size), area.rect])
        let text = Self.text(area)
        let textSize = CGSize(width: ceil(text.size().width) + 12, height: ceil(text.size().height))
        still {
            dim.path = path
            edge.path = CGPath(rect: area.rect, transform: nil)
            label.string = text
            label.frame = Self.labelFrame(textSize, beside: area.rect, in: size)
        }
    }

    /// 離した後は、画像ができるまで枠だけ残す。もうやめるクリックは無いので、下のアプリへ通す
    func leaveEdge() {
        still { (dim.isHidden, label.isHidden) = (true, true) }
        panel.ignoresMouseEvents = true
    }

    /// 「1200 × 800　クリックでやめる」
    static func text(_ area: Trace.Area) -> NSAttributedString {
        NSAttributedString(string: "\(area.pixelWidth) × \(area.pixelHeight)  " + tr("クリックでやめる"), attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white,
        ])
    }

    /// 札は、ポインタに隠れないだけ離して右下に置く。右に入らなければポインタの左、下に入らなければ上に置き、選んだ中身を隠さない
    static func labelFrame(_ label: CGSize, beside rect: CGRect, in screen: CGSize) -> CGRect {
        let below = rect.minY - label.height - 6, right = rect.maxX + 16
        return CGRect(
            x: right + label.width <= screen.width - 4 ? right : max(rect.maxX - label.width - 6, 4),
            y: below >= 4 ? below : min(rect.maxY + 6, screen.height - label.height - 4),
            width: label.width,
            height: label.height
        )
    }

    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    #if DEBUG
    /// 見た目の確認用
    var view: NSView? { panel.contentView }
    #endif
}
