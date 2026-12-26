import AppKit
import SwiftUI

/// 画面の下に短く出す知らせ（「スクリーンショットをコピーしました」）。前面のアプリは替えない
@MainActor
final class Toast {
    private var panel: NSPanel?
    private var hideTimer: Timer?
    static let duration: TimeInterval = 1.8
    static let bottomInset: CGFloat = 80

    func show(_ text: String) {
        let hosting = NSHostingView(rootView: ToastView(text: text))
        let size = hosting.fittingSize
        let panel = self.panel ?? makePanel()
        panel.contentView = hosting
        if let screen = ScreenGeometry.containing(NSEvent.mouseLocation, in: ScreenGeometry.current()) {
            let visible = screen.visibleFrame
            panel.setFrame(CGRect(x: visible.midX - size.width / 2, y: visible.minY + Self.bottomInset, width: size.width, height: size.height).integral, display: true)
        }
        panel.orderFrontRegardless()
        VoiceOver.announce(text, priority: .high)
        hideTimer?.invalidate()
        let timer = Timer(timeInterval: Self.duration, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.panel?.orderOut(nil) }
        }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.animationBehavior = .none
        panel.hideFromCaptures()
        self.panel = panel
        return panel
    }
}

enum VoiceOver {
    static func announce(_ text: String, priority: NSAccessibilityPriorityLevel = .medium) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: text, .priority: priority.rawValue,
        ])
    }
}

struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(height: 42)
            .background(Color(white: 0.07).opacity(0.95), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.24), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
            .padding(14)
            .fixedSize()
    }
}
