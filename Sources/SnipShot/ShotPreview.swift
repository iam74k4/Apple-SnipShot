import AppKit
import SwiftUI

/// 広げたトレイで、ポインタを乗せた1枚を、横に大きく見せる（トレイの絵では文字が読めず、似た2枚を見分けられない）。
/// 押すものは無く、前面にもならず、クリックは下のアプリに通す
@MainActor
final class ShotPreview {
    /// 乗せてから出すまで（コピーするつもりで乗せただけのときに、画面を覆わない）。出している間に隣の1枚へ移ったら、すぐ替える
    var delay: TimeInterval = 0.4
    /// 出す・消すときの、濃さを変える長さ
    static let fade: TimeInterval = 0.15
    /// ファイルと、長い辺の画素数（テストで差し替える）
    var read: @Sendable (ScreenshotItem, Int) async -> ThumbnailBox = { await ShotFiles.thumbnail(of: $0, pixels: $1) }
    /// 今見せているもの
    private(set) var item: ScreenshotItem?
    private(set) var panel: NSPanel?
    private var task: Task<Void, Never>?

    /// card は、トレイの中のその1枚の枠（画面の座標）
    func show(_ item: ScreenshotItem, beside card: CGRect, corner: ShelfCorner, in screen: ScreenGeometry) {
        task?.cancel()
        let room = ShelfLayout.previewRoom(in: screen)
        let pixels = Int(max(room.width, room.height) * screen.scale)
        let wait = self.item == nil ? delay : 0
        task = Task { [weak self, read] in
            async let box = read(item, pixels)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            let image = await box.image
            guard let self, !Task.isCancelled else { return }
            guard let image, let frame = ShelfLayout.previewFrame(pixels: CGSize(width: image.width, height: image.height), card: card, corner: corner, in: screen) else {
                self.fadeOut()
                return
            }
            self.open(item, image: image, frame: frame)
        }
    }

    /// すぐ消す（引っ張る先や、右クリックのメニューを覆わない）
    func hide() {
        stop()
        close()
    }

    /// ポインタが離れた。ふわっと消す
    func fadeOut() {
        guard panel?.isVisible == true, item != nil else {
            // まだ出していないか、もう消し始めている
            stop()
            return
        }
        stop()
        fade(to: 0) { [weak self] in
            // 消えていく間に、次の1枚を出していなければ
            if let self, self.item == nil { self.close() }
        }
    }

    private func stop() {
        task?.cancel()
        task = nil
        item = nil
    }

    private func close() {
        panel?.orderOut(nil)
        // 大きな絵を持ち続けない
        panel?.contentView = nil
    }

    private func fade(to alpha: CGFloat, then finish: @escaping @MainActor () -> Void = {}) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fade
            panel?.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { finish() }
        }
    }

    private func open(_ item: ScreenshotItem, image: CGImage, frame: CGRect) {
        let panel = self.panel ?? NSPanel.passive()
        self.panel = panel
        self.item = item
        if !panel.isVisible { panel.alphaValue = 0 }
        panel.contentView = NSHostingView(rootView: ShotPreviewView(image: NSImage(cgImage: image, size: .zero), isVideo: item.isVideo))
        panel.setFrame(frame.insetBy(dx: -ShelfLayout.outer, dy: -ShelfLayout.outer), display: true)
        panel.orderFrontRegardless()
        fade(to: 1)
    }
}

struct ShotPreviewView: View {
    let image: NSImage
    let isVideo: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ShelfView.cardRadius, style: .continuous)
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            // ウインドウだけを撮ったものは、周りが透けている
            .background(Color(white: 0.16))
            .overlay { if isVideo { PlayMark(size: 56) } }
            .clipShape(shape)
            .overlay(shape.strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
            .background(shape.fill(.black.opacity(0.18)).padding(-0.5))
            .shadow(color: .black.opacity(0.35), radius: 7, y: 3)
            .padding(ShelfLayout.outer)
            .accessibilityHidden(true)
    }
}

/// 動画の印
struct PlayMark: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "play.circle.fill")
            .font(.system(size: size))
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, .black.opacity(0.55))
            .accessibilityHidden(true)
    }
}
