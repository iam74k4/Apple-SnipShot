import AppKit

/// option と command を押したまま、クリックせずになぞって範囲を決める操作の、決まりだけを持つ。
/// 画面にも時計にも触らないので、そのまま試せる
struct Trace {
    /// これより短く押した間は始めない（ショートカットを打つときの揺れを拾わない）
    static let hold: TimeInterval = 0.2
    /// これより小さく動いた間は始めない
    static let move: CGFloat = 14
    /// これより細い範囲は撮らない
    static let smallest: CGFloat = 12
    /// macOS 27 は、キーの時刻を 0.5 秒ごとにまとめて知らせる（時刻も 0.5 秒刻みに切り捨てる。27.2.1 で測った）
    static let grain: TimeInterval = 0.5

    struct Screen: Equatable {
        var id: CGDirectDisplayID
        var frame: CGRect
        var scale: CGFloat
    }

    /// 選んだ範囲。始めた画面の中に止め、画素の境目に丸めてある。枠・札・撮影は、どれもこの値を使う
    struct Area: Equatable {
        let screen: Screen
        /// 画面の左下を (0, 0) とする
        let rect: CGRect

        init(_ a: CGPoint, _ b: CGPoint, on screen: Screen) {
            func snap(_ value: CGFloat, _ length: CGFloat) -> CGFloat { (min(max(value, 0), length) * screen.scale).rounded() / screen.scale }
            func corner(_ point: CGPoint) -> CGPoint {
                CGPoint(x: snap(point.x - screen.frame.minX, screen.frame.width), y: snap(point.y - screen.frame.minY, screen.frame.height))
            }
            let (a, b) = (corner(a), corner(b))
            self.screen = screen
            rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        }

        /// 撮影に渡す範囲。こちらは画面の左上を (0, 0) とする
        var source: CGRect { CGRect(x: rect.minX, y: screen.frame.height - rect.maxY, width: rect.width, height: rect.height) }
        var pixelWidth: Int { Int((rect.width * screen.scale).rounded()) }
        var pixelHeight: Int { Int((rect.height * screen.scale).rounded()) }
    }

    /// ある時点の様子
    struct Input {
        var at: CGPoint
        var time: TimeInterval
        /// option と command の両方が押されている
        var isHeld: Bool
        /// ほかの修飾キーも押されている
        var hasOther: Bool
        /// 修飾キーが最後に変わった時刻
        var flagsAt: TimeInterval
        /// ほかのキーが最後に押された時刻
        var keyAt: TimeInterval
        var isButtonDown: Bool
        var screens: [Screen]
    }

    /// やめたわけ: 範囲が小さすぎた・ほかのキーが押された・ほかの修飾キーが押された・クリックした・撮れなくなった（設定を切ったなど）
    enum Reason: String { case small, key, modifier, button, unavailable }
    enum Output: Equatable { case none, begin(Area), update(Area), shoot(Area), cancel(Reason) }

    private enum State {
        case idle
        case armed(CGPoint, Screen, since: TimeInterval)
        case tracing(CGPoint, Area)
        /// 一度やめた。離すまで始めない
        case refused
    }

    private var state = State.idle
    /// 押す前に、最後に見たポインタ
    private var last: (at: CGPoint, time: TimeInterval)

    init(at: CGPoint, time: TimeInterval) { last = (at, time) }

    /// 離したことは届かないので、この間はタイマーで見る
    var isWatching: Bool { if case .idle = state { false } else { true } }

    /// 2つのキーを押していないときに動いた。ふだんはこれだけで済ませる（動くたびに、時刻や画面を調べない）
    mutating func rest(at point: CGPoint, time: TimeInterval) { last = (point, time) }

    mutating func feed(_ input: Input) -> Output {
        guard input.isHeld else { return release(input) }
        let stop: Reason? = input.isButtonDown ? .button : input.hasOther ? .modifier : nil
        // 前に見たときより古ければ、そろった知らせはまだ届いていない。そのとき見えているキーは、どれも押す前のもの
        let isKnown = input.flagsAt + Self.grain + 0.1 > last.time
        // 2つがそろった後に、ほかのキーが押されたか。同じ刻みに入ると順番が分からないので、押されたとみなす
        let isTyped = isKnown && input.keyAt > input.flagsAt - 0.1
        switch state {
        case .idle:
            // 押したことは、次に動いたときに初めて分かる。始点は、少し動いた今の位置ではなく、押す前の位置にする
            guard let screen = input.screens.first(where: { NSMouseInRect(last.at, $0.frame, false) }) else {
                state = .refused
                return .none
            }
            // 押した時刻は、ありうるうちで早いほうにする。遅いほうで数えると、さっとなぞったときに、黙って何も起きない
            state = .armed(last.at, screen, since: max(input.flagsAt, last.time))
            return feed(input)
        case .refused:
            return .none
        case .armed(let start, let screen, let since):
            if stop != nil {
                state = .refused
                return .none
            }
            // キーの時刻は遅れて届くことがあるので、isTyped ではやめずに待つ
            guard !isTyped, input.time - since >= Self.hold, hypot(input.at.x - start.x, input.at.y - start.y) >= Self.move else { return .none }
            let area = Area(start, input.at, on: screen)
            state = .tracing(start, area)
            return .begin(area)
        case .tracing(let start, let shown):
            if let reason = stop ?? (isTyped ? .key : nil) {
                state = .refused
                return .cancel(reason)
            }
            let area = Area(start, input.at, on: shown.screen)
            guard area != shown else { return .none }
            state = .tracing(start, area)
            return .update(area)
        }
    }

    /// 離した。なぞっていたら撮る
    private mutating func release(_ input: Input) -> Output {
        defer {
            state = .idle
            last = (input.at, input.time)
        }
        guard case .tracing(let start, let shown) = state else { return .none }
        let area = Area(start, input.at, on: shown.screen)
        return min(area.rect.width, area.rect.height) >= Self.smallest ? .shoot(area) : .cancel(.small)
    }

    /// 途中で撮れなくなった（設定を切った・フォルダを開けなくなった）
    mutating func abandon() -> Output {
        defer { state = .idle }
        guard case .tracing = state else { return .none }
        return .cancel(.unavailable)
    }
}
