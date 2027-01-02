import SwiftUI

/// 隠す所を選ぶ画面
struct MaskView: View {
    let editor: MaskEditor
    let fit: Fit
    let onCancel: () -> Void
    let onFinish: () -> Void

    private var canFinish: Bool { !editor.isReading && !editor.isSaving }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("文字はクリックかなぞる、写真は四角で囲む")).font(.system(size: 13, weight: .semibold))
                    Label(tr("名前・住所・写真は見落とすことがあります。目で確かめてください"), systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(tr("%lldか所", editor.edit.marks.count)).font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
                Button(tr("元に戻す")) { editor.edit.undo() }
                    .pressable()
                    .keyboardShortcut("z")
                    .disabled(!editor.edit.canUndo)
            }
            picture.frame(maxWidth: .infinity)
            HStack(spacing: 10) {
                Button(tr("キャンセル"), action: onCancel).pressable().keyboardShortcut(.cancelAction)
                Spacer(minLength: 0)
                Button(tr("マスクしてコピー"), action: onFinish).pressable(isMain: true).keyboardShortcut(.defaultAction).disabled(!canFinish)
            }
        }
        .padding(16)
        .frame(minWidth: 560)
        .background {
            // 見えないボタンで、⇧⌘Z と ⌘C を受ける
            Group {
                Button("") { editor.edit.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
                Button("") { if canFinish { onFinish() } }.keyboardShortcut("c")
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var picture: some View {
        Group {
            if fit.scrolls {
                ScrollView(.vertical) { MaskCanvas(editor: editor, size: fit.size).frame(maxWidth: .infinity) }
                    .scrollIndicatorsFlash(onAppear: true)
                    // スクロールバーを、絵に重ねない
                    .frame(width: fit.size.width + 36, height: fit.height)
            } else {
                MaskCanvas(editor: editor, size: fit.size)
            }
        }
        .overlay {
            if editor.isReading {
                ProgressView(tr("文字を読んでいます…")).padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    /// 画像を見せる大きさと、そのうち一度に見える高さ
    struct Fit: Equatable {
        var size: CGSize
        var height: CGFloat
        var scrolls: Bool { size.height > height }

        /// 画面に収まる、いちばん大きい絵。画面で見たのと同じ大きさまで（小さい絵は、文字を選べるように2倍まで広げる）。
        /// 縦に長くて、収めると字が読めなくなるものは、幅に合わせて、送って見せる
        init(_ picture: ShotFiles.Picture, in screen: CGSize) {
            let natural = CGSize(width: CGFloat(picture.image.width) / picture.scale, height: CGFloat(picture.image.height) / picture.scale)
            let room = CGSize(width: max(screen.width * 0.85 - 68, 200), height: max(screen.height * 0.9 - 170, 160))
            let wide = min(max(min(480 / natural.width, 2), 1), room.width / natural.width), whole = min(wide, room.height / natural.height)
            // 描ける高さには限りがある（16384画素）
            let scale = whole >= wide * 0.6 ? whole : max(min(wide, 8000 / natural.height), whole)
            size = CGSize(width: (natural.width * scale).rounded(), height: (natural.height * scale).rounded())
            height = min(size.height, room.height.rounded())
        }
    }
}

/// 隠す所を塗る面。押す・なぞる・囲む
struct MaskCanvas: View {
    let editor: MaskEditor
    let size: CGSize

    @State private var isPressing = false
    @State private var hovered: CGRect?

    /// 1pt に入る画素の数
    private var density: CGFloat { editor.edit.size.width / max(size.width, 1) }

    var body: some View {
        Image(decorative: editor.picture.image, scale: 1)
            .resizable()
            .interpolation(.high)
            .frame(width: size.width, height: size.height)
            .background(Color(white: 0.16))
            .overlay {
                Canvas { context, _ in
                    for mark in editor.edit.marks { context.fill(Path(onScreen(mark)), with: .color(.black)) }
                    // 暗い画像の上でも、塗った所が分かるように
                    for mark in editor.edit.marks { context.stroke(Path(onScreen(mark)), with: .color(.white.opacity(0.35)), lineWidth: 0.5) }
                    for mark in editor.edit.draft {
                        context.fill(Path(onScreen(mark)), with: .color(.black.opacity(0.75)))
                        context.stroke(Path(onScreen(mark)), with: .color(Style.accent), lineWidth: 1.5)
                    }
                    if let hovered { context.stroke(Path(roundedRect: onScreen(hovered), cornerRadius: 2), with: .color(Style.accent), lineWidth: 1.5) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
            .contentShape(Rectangle())
            .gesture(stroke)
            .onContinuousHover { phase in
                guard !isPressing, case .active(let point) = phase else {
                    hovered = nil
                    return
                }
                let pixel = inPixels(point)
                hovered = editor.edit.mark(at: pixel).map { editor.edit.marks[$0] } ?? editor.edit.word(at: pixel)
            }
            .accessibilityElement()
            .accessibilityLabel(tr("%lldか所をマスク", editor.edit.marks.count))
    }

    private var stroke: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !editor.isReading, !editor.isSaving else { return }
                if !isPressing {
                    (isPressing, hovered) = (true, nil)
                    editor.edit.press(at: inPixels(value.startLocation))
                }
                editor.edit.drag(to: inPixels(value.location), slack: 4 * density)
            }
            .onEnded { _ in
                isPressing = false
                editor.edit.release(slack: 4 * density)
            }
    }

    private func inPixels(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x * density, y: point.y * density) }
    private func onScreen(_ rect: CGRect) -> CGRect { CGRect(x: rect.minX / density, y: rect.minY / density, width: rect.width / density, height: rect.height / density) }
}
