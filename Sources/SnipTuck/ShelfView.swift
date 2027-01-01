import SwiftUI

/// トレイの中の操作
struct ShelfActions {
    let copy: (ScreenshotItem) -> Void
    let copyAll: () -> Void
    let open: (ScreenshotItem) -> Void
    /// ✕ を押した
    let close: (ScreenshotItem) -> Void
    let remove: (ScreenshotItem) -> Void
    let reveal: (ScreenshotItem) -> Void
    let trash: (ScreenshotItem) -> Void
    let dragItem: (ScreenshotItem) -> NSItemProvider
    /// 全部をまとめて引っ張り始める
    let dragAll: (NSView, NSEvent) -> Void
    /// 乗せている1枚と、その枠（トレイの左上が原点）。どれにも乗っていなければ nil
    let hover: (ScreenshotItem?, CGRect) -> Void
    /// 隠す所を選んでからコピーする
    let mask: (ScreenshotItem) -> Void
    /// 小さい束を押した
    let expand: () -> Void
    let clearAll: () -> Void
    let putAway: () -> Void
    let dismissProblem: () -> Void
    let chooseFolder: () -> Void
}

struct ShelfView: View {
    let store: ShelfStore
    let thumbnails: ShotThumbnails
    let actions: ShelfActions

    @Namespace private var cards
    /// 「視差効果を減らす」がオンなら、動かさずに切り替える
    private var reducesMotion: Bool { store.reducesMotion }
    /// 広げたときの、1枚ずつの画像と「すべて外す」の枠（ポインタがどれに乗っているかを見る）
    @State private var frames: [AnyHashable: CGRect] = [:]

    typealias Layout = ShelfLayout
    static let cardRadius: CGFloat = 10
    static let space = "shelf"
    static let clearAllKey = "clearAll"
    static let copyAllKey = "copyAll"
    /// 広げるときに、1枚ずつずらして出す間
    static let stagger: TimeInterval = 0.045

    private var edge: HorizontalAlignment { store.corner == .right ? .trailing : .leading }

    var body: some View {
        Group {
            if let loss = store.loss {
                problem(loss)
            } else if store.showsList {
                list.transition(ShelfSwap())
            } else if store.isShrunk {
                shrunkPile.transition(ShelfSwap())
            } else {
                pile.transition(ShelfSwap())
            }
        }
        .padding(Layout.outer)
        // パネルは下の端を動かさずに上へ伸び縮みするので、下に寄せる
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Alignment(horizontal: edge, vertical: .bottom))
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(ShelfFrames.self) { value in MainActor.assumeIsolated { frames = value } }
        .animation(motion(.snappy(duration: ShelfController.collapseAnimation)), value: store.showsList)
        .animation(motion(.snappy(duration: ShelfController.collapseAnimation)), value: store.items)
        .animation(motion(.snappy(duration: ShelfController.collapseAnimation)), value: store.isShrunk)
        .onChange(of: hoveredItem) { _, item in actions.hover(item, item.flatMap { frames[$0.id] } ?? .zero) }
    }

    private func motion(_ animation: Animation) -> Animation? { reducesMotion ? nil : animation }

    /// ポインタが乗っているもの。1枚ずつの範囲は、✕ に届くように周りの間も含め、隣とは重ねない。
    /// 押してコピーになるのは絵と札だけ（✕ を押し損ねたときに、クリップボードを書き換えない）
    private var hovered: AnyHashable? {
        guard store.showsList, let pointer = store.pointer else { return nil }
        let reach = Layout.reach(spacing: store.fit.spacing)
        if let item = store.items.first(where: { frames[$0.id].map { reach.expand($0).contains(pointer) } == true }) { return item.id }
        return [Self.clearAllKey, Self.copyAllKey].first { frames[$0]?.contains(pointer) == true }.map(AnyHashable.init)
    }

    private var hoveredItem: ScreenshotItem? {
        guard let hovered else { return nil }
        return store.items.first { AnyHashable($0.id) == hovered }
    }

    // MARK: 束

    private var pile: some View {
        stack(peek: Layout.peek) { depth, item in
            if depth == 0 {
                card(item, dragsAll: store.items.count > 1)
            } else {
                face(item).carried(item.id, in: cards, size: Layout.thumbnailSize).accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) { countBadge(size: 20).offset(x: 7, y: -7).swapped(.fading) }
        .padding(Layout.padding)
    }

    /// しばらく触らないときの、小さい束。乗せるか押すと、広がる
    private var shrunkPile: some View {
        stack(peek: Layout.shrunkPeek) { _, item in
            face(item, radius: 6).carried(item.id, in: cards, size: Layout.shrunkSize)
        }
        .overlay(alignment: .topTrailing) { countBadge(size: 16).offset(x: 6, y: -6).swapped(.fading) }
        .clickOrDragAll(label: tr("スクリーンショットのトレイ"), help: "", action: actions.expand, begin: actions.dragAll)
        .contextMenu { Button(tr("トレイをしまう"), action: actions.putAway) }
    }

    /// 新しい1枚の後ろに、古いものを少しのぞかせて重ねる
    private func stack(peek: CGFloat, @ViewBuilder content: @escaping (Int, ScreenshotItem) -> some View) -> some View {
        let shown = Array(store.items.prefix(Layout.peekingCount + 1).enumerated())
        return ZStack(alignment: .bottom) {
            ForEach(shown.reversed(), id: \.element.id) { depth, item in
                content(depth, item)
                    .scaleEffect(1 - 0.05 * CGFloat(depth), anchor: .top)
                    .offset(y: -peek * CGFloat(depth))
                    .shadow(color: .black.opacity(depth == 0 ? 0.32 : 0.18), radius: depth == 0 ? 6 : 3, y: depth == 0 ? 3 : 1)
                    .swapped(.carried)
            }
        }
        .padding(.top, peek * CGFloat(max(shown.count - 1, 0)))
    }

    @ViewBuilder private func countBadge(size: CGFloat) -> some View {
        if store.items.count > 1 {
            Text(verbatim: "\(store.items.count)")
                .font(.system(size: size * 0.55, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Style.onAccent)
                .frame(width: size, height: size)
                .background(Style.accent, in: Circle())
                .overlay(Circle().strokeBorder(.white, lineWidth: size * 0.075))
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    // MARK: 広げたところ

    /// 面を敷かず、1枚ずつ浮かせて並べる。新しいものを下（束の1枚目の近く）に、いちばん上に、全部に効くもの
    private var list: some View {
        let shown = Array(store.items.prefix(store.fit.count))
        return VStack(alignment: edge, spacing: store.fit.spacing) {
            HStack(spacing: 5) {
                if store.items.count > 1 { copyAllButton }
                clearAllButton
            }
            .fixedSize()
            .swapped(.fading)
            ForEach(Array(shown.enumerated()).reversed(), id: \.element.id) { index, item in
                card(item, isListed: true, isHovered: hovered == AnyHashable(item.id), size: store.fit.thumbnailSize)
                    // 束に見えていた分は、その場所から動いてくる。奥にあった分は、浮かび上がらせる
                    .swapped(index > Layout.peekingCount ? .fading : .carried)
                // 新しい1枚から順に、少しずつずらして出す
                .animation(motion(.snappy(duration: 0.3, extraBounce: 0.12).delay(store.isExpanded ? Double(index) * Self.stagger : 0)), value: store.showsList)
            }
        }
        .padding(Layout.padding)
    }

    private var clearAllButton: some View {
        Button(action: actions.clearAll) {
            HStack(spacing: 4) {
                Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold))
                Text(tr("すべて外す")).font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, Layout.chipPadding)
            .frame(height: Layout.clearButtonHeight)
        }
        .buttonStyle(ShelfChipButtonStyle(isHovered: hovered == AnyHashable(Self.clearAllKey)))
        .help(tr("ファイルは消えません"))
        .background(ShelfFrameReader(key: Self.clearAllKey))
        .transition(.opacity)
    }

    /// 全部をまとめて。1枚と同じく、押すとコピー、引っ張るとほかのアプリに渡す
    private var copyAllButton: some View {
        let isHovered = hovered == AnyHashable(Self.copyAllKey)
        return HStack(spacing: 4) {
            Image(systemName: "square.on.square").font(.system(size: 9, weight: .bold))
            Text(tr("%lld枚まとめて", store.items.count)).font(.system(size: 11, weight: .medium))
        }
        .padding(.horizontal, Layout.chipPadding)
        .frame(height: Layout.clearButtonHeight)
        .modifier(ShelfChip(isHovered: isHovered))
        .clickOrDragAll(
            label: tr("%lld枚をまとめてコピー", store.items.count), help: tr("クリックでコピー、ドラッグで添付"),
            action: actions.copyAll, begin: actions.dragAll
        )
        .background(ShelfFrameReader(key: Self.copyAllKey))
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
            Text(loss.detail).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(tr("フォルダを選ぶ…"), action: actions.chooseFolder).buttonStyle(AccentButtonStyle(height: 28))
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
            CloseBadge(help: tr("閉じる"), action: actions.dismissProblem).accessibilityLabel(tr("閉じる"))
        }
    }

    // MARK: カード

    /// 1枚。クリックでコピー、ドラッグで添付、右クリックでほかの操作。
    /// ポインタを乗せた1枚は、少し大きくして縁に差し色を付け、左上に ✕、下に「クリックでコピー」を出す。
    /// 広げたときは、絵の上に時刻の札も付け、札まで押せるようにする（下に付けると、束の1枚目がポインタの下から上へずれる）
    /// 束の1枚目（dragsAll）は、引っ張ると束の全部を渡す
    private func card(_ item: ScreenshotItem, isListed: Bool = false, isHovered: Bool = false, dragsAll: Bool = false, size: CGSize = Layout.thumbnailSize) -> some View {
        clickOrDrag(item, dragsAll: dragsAll, size: size, VStack(spacing: Layout.captionGap) {
            if isListed { caption(item).swapped(.fading) }
            face(item)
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
                .carried(item.id, in: cards, size: size)
                .shadow(color: .black.opacity(isListed ? 0.32 : 0), radius: 6, y: 3)
        })
        .contextMenu {
            Button(tr("コピー")) { actions.copy(item) }
            if !item.isVideo { Button(tr("マスクしてコピー…")) { actions.mask(item) } }
            Button(tr("開く")) { actions.open(item) }
            Button(tr("Finderに表示")) { actions.reveal(item) }
            Divider()
            Button(tr("トレイから外す")) { actions.remove(item) }
            Button(tr("トレイをしまう"), action: actions.putAway)
            Divider()
            Button(tr("ゴミ箱に入れる"), role: .destructive) { actions.trash(item) }
        }
        .help(item.url.lastPathComponent)
        .accessibilityAction(named: tr("トレイから外す")) { actions.remove(item) }
        .accessibilityActions {
            if store.trashesOnClose { Button(tr("ゴミ箱に入れる")) { actions.trash(item) } }
            if !item.isVideo { Button(tr("マスクしてコピー…")) { actions.mask(item) } }
        }
        .accessibilityAction(named: tr("トレイをしまう"), actions.putAway)
        .overlay(alignment: .topLeading) {
            if isHovered {
                CloseBadge(
                    help: store.trashesOnClose ? tr("ゴミ箱に入れる") : tr("トレイから外す"),
                    isDestructive: store.trashesOnClose
                ) { actions.close(item) }
                    .padding(.top, isListed ? Layout.captionHeight + Layout.captionGap : 0)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isHovered, !item.isVideo {
                CornerBadge(symbol: "eye.slash.fill", help: tr("マスクしてコピー…")) { actions.mask(item) }
                    .offset(x: 7, y: -7)
                    .padding(.top, isListed ? Layout.captionHeight + Layout.captionGap : 0)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .background(ShelfFrameReader(key: item.id))
        .animation(motion(.snappy(duration: 0.18)), value: isHovered)
    }

    @ViewBuilder private func clickOrDrag(_ item: ScreenshotItem, dragsAll: Bool, size: CGSize, _ content: some View) -> some View {
        let label = ScreenshotLabel.spoken(for: item, now: store.now)
        if dragsAll {
            content.clickOrDragAll(label: label, help: "", action: { actions.copy(item) }, begin: actions.dragAll)
        } else {
            content.clickOrDrag(label: label, shape: ListedCardShape()) {
                actions.copy(item)
            } provider: {
                actions.dragItem(item)
            } preview: {
                face(item).frame(width: size.width, height: size.height)
            }
        }
    }

    private func face(_ item: ScreenshotItem, radius: CGFloat = ShelfView.cardRadius) -> some View {
        ShotFace(image: thumbnails.images[item.url], isVideo: item.isVideo, radius: radius)
    }
}

/// 広げた1枚の、押せる範囲。絵と、その上の時刻の札。
/// 札の横は外す（角の印を上に押し損ねたときに、コピーしない）
struct ListedCardShape: Shape {
    func path(in rect: CGRect) -> Path {
        let above = ShelfLayout.captionHeight + ShelfLayout.captionGap
        var path = Path(CGRect(x: rect.minX, y: rect.minY + above, width: rect.width, height: rect.height - above))
        path.addRect(CGRect(x: rect.midX - rect.width / 4, y: rect.minY, width: rect.width / 2, height: above))
        return path
    }
}

/// 束と、広げたところの入れ替え。入る側の絵は、出る側の絵の場所から濃いまま動かし、出る側の絵はすぐ消す
/// （両方を薄くしながら重ねると、途中で後ろが透ける）。札や印だけを、ふわっと出し入れする
struct ShelfSwap: Transition {
    /// 「視差効果を減らす」がオンのとき、macOS に、両方を薄くする入れ替えへ替えさせない（動かすかどうかは、アプリが決める）
    static let properties = TransitionProperties(hasMotion: false)

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.environment(\.shelfSwapPhase, phase)
    }
}

extension EnvironmentValues {
    @Entry var shelfSwapPhase = TransitionPhase.identity
}

/// 入れ替えのときの見せ方
struct ShelfSwapPart: ViewModifier {
    enum Kind {
        /// 出る側の場所から動いてくる（絵）
        case carried
        /// ふわっと出し入れする
        case fading
    }

    let kind: Kind
    @Environment(\.shelfSwapPhase) private var phase

    func body(content: Content) -> some View {
        switch kind {
        // 濃さだけを、動かさずに切り替える（場所と大きさは動かす）
        case .carried: content.animation(nil) { $0.opacity(phase == .didDisappear ? 0 : 1) }
        case .fading: content.opacity(phase.isIdentity ? 1 : 0)
        }
    }
}

extension View {
    func swapped(_ kind: ShelfSwapPart.Kind) -> some View { modifier(ShelfSwapPart(kind: kind)) }

    /// 束と広げたところで、同じ1枚を場所も大きさも続けて動かす。
    /// 大きさは最後に決める（先に決めると、小さい束から広げるときに一瞬で大きくなる）
    func carried(_ id: some Hashable, in cards: Namespace.ID, size: CGSize) -> some View {
        matchedGeometryEffect(id: id, in: cards).frame(width: size.width, height: size.height)
    }
}

extension EdgeInsets {
    func expand(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX - leading, y: rect.minY - top, width: rect.width + leading + trailing, height: rect.height + top + bottom)
    }
}

/// 左上の角の ✕。ファイルも消すときは、赤いゴミ箱の印にして、外すだけのときと見分けられるようにする（色だけに頼らない）
struct CloseBadge: View {
    let help: String
    var isDestructive = false
    let action: () -> Void

    var body: some View {
        CornerBadge(symbol: isDestructive ? "trash.fill" : "xmark", size: isDestructive ? 9.5 : 8.5, color: isDestructive ? Style.destructive : CornerBadge.plain, help: help, action: action)
            .offset(x: -7, y: -7)
    }
}

/// 乗せた1枚の角に出す、丸い印
struct CornerBadge: View {
    static let plain = Color(white: 0.24)

    let symbol: String
    var size: CGFloat = 9
    var color = Self.plain
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(color, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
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
        ShotFace(image: image, isVideo: isVideo, radius: radius).frame(width: size.width, height: size.height)
    }
}

/// 1枚の絵。置いた所の大きさいっぱいに描く
struct ShotFace: View {
    let image: NSImage?
    let isVideo: Bool
    let radius: CGFloat

    var body: some View {
        Color(white: 0.16)
            .overlay {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                        .blur(radius: 12, opaque: true)
                        .opacity(0.55)
                        .clipped()
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                }
            }
            .overlay {
                if isVideo { GeometryReader { proxy in PlayMark(size: max(proxy.size.height * 0.2, 11)).frame(width: proxy.size.width, height: proxy.size.height) } }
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

/// 暗い地の札の形（「○枚まとめて」「すべて外す」）
struct ShelfChip: ViewModifier {
    var isHovered = false
    var isPressed = false

    func body(content: Content) -> some View {
        content
            .foregroundStyle(.white.opacity(isPressed ? 0.65 : 0.92))
            .background(Capsule().fill(isHovered ? Color(white: 0.22) : Style.chip))
            .overlay(Capsule().strokeBorder(.white.opacity(isHovered ? 0.24 : 0.14), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
            .contentShape(Capsule())
            .scaleEffect(isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: isHovered)
    }
}

struct ShelfChipButtonStyle: ButtonStyle {
    var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(ShelfChip(isHovered: isHovered, isPressed: configuration.isPressed))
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
