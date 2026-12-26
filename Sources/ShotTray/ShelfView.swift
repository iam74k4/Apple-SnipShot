import SwiftUI

/// トレイの中の操作
struct ShelfActions {
    var copy: (ScreenshotItem) -> Void = { _ in }
    var open: (ScreenshotItem) -> Void = { _ in }
    /// ✕ を押した
    var close: (ScreenshotItem) -> Void = { _ in }
    var remove: (ScreenshotItem) -> Void = { _ in }
    var reveal: (ScreenshotItem) -> Void = { _ in }
    var trash: (ScreenshotItem) -> Void = { _ in }
    var dragItem: (ScreenshotItem) -> NSItemProvider = { _ in NSItemProvider() }
    var clearAll: () -> Void = {}
    var putAway: () -> Void = {}
    var dismissProblem: () -> Void = {}
    var chooseFolder: () -> Void = {}
    var turnOff: () -> Void = {}
}

struct ShelfView: View {
    let store: ShelfStore
    let thumbnails: ShotThumbnails
    let actions: ShelfActions

    @Namespace private var cards
    /// 「視差効果を減らす」がオンなら、動かさずに切り替える
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// 広げたときの、1枚ずつの画像と「すべて外す」の枠（ポインタがどれに乗っているかを見る）
    @State private var frames: [AnyHashable: CGRect] = [:]

    typealias Layout = ShelfLayout
    static let cardRadius: CGFloat = 10
    static let space = "shelf"
    static let clearAllKey = "clearAll"
    /// 広げるときに、1枚ずつずらして出す間
    static let stagger: TimeInterval = 0.045

    private var edge: HorizontalAlignment { store.corner == .right ? .trailing : .leading }

    var body: some View {
        Group {
            if let loss = store.loss {
                problem(loss)
            } else if store.showsList {
                list
            } else {
                pile
            }
        }
        .padding(Layout.outer)
        // パネルは下の端を動かさずに上へ伸び縮みするので、下に寄せる
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Alignment(horizontal: edge, vertical: .bottom))
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(ShelfFrames.self) { value in MainActor.assumeIsolated { frames = value } }
        .animation(motion(.snappy(duration: ShelfController.collapseAnimation)), value: store.showsList)
        .animation(motion(.snappy(duration: ShelfController.collapseAnimation)), value: store.items)
    }

    private func motion(_ animation: Animation) -> Animation? { reducesMotion ? nil : animation }

    /// ポインタが乗っているもの。1枚ずつの範囲は、✕ に届くように周りの間も含め、隣とは重ねない。
    /// 押してコピーになるのは絵と札だけ（✕ を押し損ねたときに、クリップボードを書き換えない）
    private var hovered: AnyHashable? {
        guard store.showsList, let pointer = store.pointer else { return nil }
        let reach = Layout.reach(spacing: store.fit.spacing)
        if let item = store.items.first(where: { frames[$0.id].map { reach.expand($0).contains(pointer) } == true }) { return item.id }
        return frames[Self.clearAllKey]?.contains(pointer) == true ? Self.clearAllKey : nil
    }

    // MARK: 束

    private var pile: some View {
        let shown = Array(store.items.prefix(Layout.peekingCount + 1).enumerated())
        return ZStack(alignment: .bottom) {
            ForEach(shown.reversed(), id: \.element.id) { depth, item in
                Group {
                    if depth == 0 {
                        card(item)
                    } else {
                        thumbnail(item).matchedGeometryEffect(id: item.id, in: cards).accessibilityHidden(true)
                    }
                }
                .scaleEffect(1 - 0.05 * CGFloat(depth), anchor: .top)
                .offset(y: -Layout.peek * CGFloat(depth))
                .shadow(color: .black.opacity(depth == 0 ? 0.32 : 0.18), radius: depth == 0 ? 6 : 3, y: depth == 0 ? 3 : 1)
            }
        }
        .overlay(alignment: .topTrailing) {
            if store.items.count > 1 {
                Text(verbatim: "\(store.items.count)")
                    .font(.system(size: 11, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Style.onAccent)
                    .frame(width: 20, height: 20)
                    .background(Style.accent, in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                    .offset(x: 7, y: -7)
                    .accessibilityHidden(true)
            }
        }
        .padding(.top, Layout.peek * CGFloat(max(shown.count - 1, 0)))
        .padding(Layout.padding)
    }

    // MARK: 広げたところ

    /// 面を敷かず、1枚ずつ浮かせて並べる。新しいものを下（束の1枚目の近く）に、いちばん上に「すべて外す」
    private var list: some View {
        let shown = Array(store.items.prefix(store.fit.count))
        return VStack(alignment: edge, spacing: store.fit.spacing) {
            clearAllButton
            ForEach(Array(shown.enumerated()).reversed(), id: \.element.id) { index, item in
                card(item, isListed: true, isHovered: hovered == AnyHashable(item.id), size: store.fit.thumbnailSize)
                // 新しい1枚から順に、少しずつずらして出す
                .animation(motion(.snappy(duration: 0.3, extraBounce: 0.12).delay(store.isExpanded ? Double(index) * Self.stagger : 0)), value: store.showsList)
            }
        }
        .padding(Layout.padding)
    }

    private var clearAllButton: some View {
        Button(action: actions.clearAll) {
            HStack(spacing: 5) {
                Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold))
                Text(tr("すべて外す")).font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, 11)
            .frame(height: Layout.clearButtonHeight)
        }
        .buttonStyle(ShelfChipButtonStyle(isHovered: hovered == AnyHashable(Self.clearAllKey)))
        .help(tr("トレイを空にします（ファイルは消しません）"))
        .background(ShelfFrameReader(key: Self.clearAllKey))
        .transition(.opacity)
    }

    private func caption(_ item: ScreenshotItem) -> some View {
        Text(ScreenshotLabel.text(for: item, now: store.now))
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.88))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 9)
            .frame(height: Layout.captionHeight)
            .background(Style.chip, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
            // 絵より広くしない（絵の端が、ほかの1枚とずれる）
            .frame(maxWidth: store.fit.thumbnailSize.width)
            .accessibilityHidden(true)
    }

    // MARK: 読めないとき

    private func problem(_ loss: FolderAccess.Loss) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            // 長いディスク名は真ん中を縮める（題の終わりの「つながっていません」が切れないように）
            Text(loss.title).font(.system(size: 14, weight: .semibold)).lineLimit(2).truncationMode(.middle).fixedSize(horizontal: false, vertical: true)
            Text(loss.detail)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button(tr("フォルダを選ぶ…"), action: actions.chooseFolder).buttonStyle(AccentButtonStyle(height: 28))
                Button(tr("オフにする"), action: actions.turnOff)
                    .help(tr("撮ったスクショをトレイに残すのをやめます"))
                    .accessibilityHint(tr("撮ったスクショをトレイに残すのをやめます"))
            }
        }
        .padding(16)
        .frame(width: Layout.problemSize.width, height: Layout.problemSize.height, alignment: .topLeading)
        .background(ShelfMaterial().clipShape(shape))
        // 影は面の外側だけに描く（面が透けるので、影をそのまま付けると、文字の1つずつにも影が付く）
        .background {
            shape.fill(.black)
                .shadow(color: .black.opacity(0.28), radius: 7, y: 3)
                .overlay(shape.fill(.black).blendMode(.destinationOut))
                .compositingGroup()
        }
        .overlay(shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .overlay(alignment: .topLeading) {
            CloseBadge(help: tr("この知らせを閉じます"), action: actions.dismissProblem).accessibilityLabel(tr("この知らせを閉じます"))
        }
    }

    // MARK: カード

    /// 1枚。クリックでコピー、ドラッグで添付、右クリックでほかの操作。
    /// ポインタを乗せた1枚は、少し大きくして縁に差し色を付け、左上に ✕、下に「クリックでコピー」を出す。
    /// 広げたときは時刻の札も付け、札まで押せるようにする（束の下のほうを押す途中で広がると、ポインタの下は札になる）
    private func card(_ item: ScreenshotItem, isListed: Bool = false, isHovered: Bool = false, size: CGSize = Layout.thumbnailSize) -> some View {
        Button {
            actions.copy(item)
        } label: {
            VStack(spacing: Layout.captionGap) {
                thumbnail(item, size: size)
                    .overlay {
                        if isHovered {
                            RoundedRectangle(cornerRadius: Self.cardRadius, style: .continuous).strokeBorder(Style.accent, lineWidth: 2)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if isHovered {
                            Text(tr("クリックでコピー"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background(.black.opacity(0.78), in: Capsule())
                                .padding(.bottom, 7)
                                .transition(.opacity)
                                .accessibilityHidden(true)
                        }
                    }
                    .scaleEffect(isHovered && !reducesMotion ? 1.04 : 1)
                    .matchedGeometryEffect(id: item.id, in: cards)
                    .shadow(color: .black.opacity(isListed ? 0.32 : 0), radius: 6, y: 3)
                if isListed { caption(item).transition(.opacity) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onDrag { actions.dragItem(item) } preview: { thumbnail(item, size: size) }
        .contextMenu {
            Button(tr("コピー")) { actions.copy(item) }
            Button(tr("開く")) { actions.open(item) }
            Button(tr("Finderに表示")) { actions.reveal(item) }
            Divider()
            Button(tr("トレイから外す")) { actions.remove(item) }
            Button(tr("トレイをしまう"), action: actions.putAway)
            Divider()
            Button(tr("ゴミ箱に入れる"), role: .destructive) { actions.trash(item) }
        }
        .help(item.url.lastPathComponent)
        .accessibilityLabel(ScreenshotLabel.spoken(for: item, now: store.now))
        .accessibilityAction(named: tr("トレイから外す")) { actions.remove(item) }
        .accessibilityActions {
            if store.trashesOnClose { Button(tr("ゴミ箱に入れる")) { actions.trash(item) } }
        }
        .accessibilityAction(named: tr("トレイをしまう"), actions.putAway)
        .overlay(alignment: .topLeading) {
            if isHovered {
                CloseBadge(
                    help: store.trashesOnClose ? tr("ファイルもゴミ箱に入れます") : tr("トレイから外します（ファイルは消しません）"),
                    isDestructive: store.trashesOnClose
                ) { actions.close(item) }
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .background(ShelfFrameReader(key: item.id))
        .animation(motion(.snappy(duration: 0.18)), value: isHovered)
    }

    private func thumbnail(_ item: ScreenshotItem, size: CGSize = Layout.thumbnailSize) -> some View {
        ShotThumbnail(image: thumbnails.images[item.url], isVideo: item.isVideo, size: size, radius: Self.cardRadius)
    }
}

extension EdgeInsets {
    func expand(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX - leading, y: rect.minY - top, width: rect.width + leading + trailing, height: rect.height + top + bottom)
    }
}

/// 左上の角の ✕。ファイルも消すときは赤くして、外すだけのときと見分けられるようにする
struct CloseBadge: View {
    let help: String
    var isDestructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(isDestructive ? Style.destructive : Color(white: 0.24), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .offset(x: -7, y: -7)
        .help(help)
    }
}

/// 画像を枠いっぱいに見せる。縦横の比が違う画像は、余りを同じ画像をぼかしたもので埋める（空いた帯を作らない）
struct ShotThumbnail: View {
    let image: NSImage?
    let isVideo: Bool
    let size: CGSize
    let radius: CGFloat

    var body: some View {
        Color(white: 0.16)
            .frame(width: size.width, height: size.height)
            .overlay {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .blur(radius: 12, opaque: true)
                        .opacity(0.55)
                        .clipped()
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: size.width, height: size.height)
                }
            }
            .overlay {
                if isVideo {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: size.height * 0.2))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.55))
                        .accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 0.5))
            // 白いスクショが、明るい地に溶けないように、外側に細い暗い縁を足す
            .background(RoundedRectangle(cornerRadius: radius + 0.5, style: .continuous).fill(.black.opacity(0.18)).padding(-0.5))
    }
}

/// 広げたときの、画像と「すべて外す」の枠（トレイの左上が原点）
struct ShelfFrames: PreferenceKey {
    static var defaultValue: [AnyHashable: CGRect] { [:] }
    static func reduce(value: inout [AnyHashable: CGRect], nextValue: () -> [AnyHashable: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

/// 自分の枠を ShelfFrames に書く（大きくする前の枠。乗せた・外したで枠が揺れないように）
struct ShelfFrameReader: View {
    let key: AnyHashable

    var body: some View {
        GeometryReader { proxy in
            Color.clear.preference(key: ShelfFrames.self, value: [key: proxy.frame(in: .named(ShelfView.space))])
        }
    }
}

/// 暗い地の札の形のボタン（「すべて外す」）
struct ShelfChipButtonStyle: ButtonStyle {
    var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white.opacity(configuration.isPressed ? 0.65 : 0.92))
            .background(Capsule().fill(isHovered ? Color(white: 0.22) : Style.chip))
            .overlay(Capsule().strokeBorder(.white.opacity(isHovered ? 0.24 : 0.14), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: isHovered)
    }
}

/// 知らせの面。アプリが前面でなくても、くすまずに透ける
struct ShelfMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
