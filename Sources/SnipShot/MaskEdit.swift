import CoreGraphics
import Foundation

/// 隠す所を選んでいる間の様子。場所は画像の画素で、左上から数える。
/// 文字は押すかなぞって塗り、写真は四角で囲む。塗った所を押すと外れる
struct MaskEdit: Equatable, Sendable {
    /// 画像の大きさ
    let size: CGSize
    private(set) var words: [SecretReader.Word] = []
    /// 塗る所
    private(set) var marks: [CGRect] = []
    /// なぞっている途中の、これから塗る所
    private(set) var draft: [CGRect] = []
    private var stroke: Stroke?
    private var past: [[CGRect]] = []
    private var future: [[CGRect]] = []

    private struct Stroke: Equatable, Sendable {
        let start: CGPoint
        var last: CGPoint
        /// 塗った所から始めた（動かさずに離したら、外す）
        let mark: Int?
        /// 文字から始めた（通った単語を塗る）
        let isOnWord: Bool
        var passed: Set<Int> = []
        var hasMoved = false
    }

    init(size: CGSize, words: [SecretReader.Word] = [], marks: [CGRect] = []) {
        (self.size, self.words, self.marks) = (size, words, marks)
    }

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    /// 押すと塗れる単語（塗ってあれば nil）
    func word(at point: CGPoint) -> CGRect? {
        guard mark(at: point) == nil else { return nil }
        return index(at: point).map { words[$0].rect }
    }

    func mark(at point: CGPoint) -> Int? { marks.lastIndex { $0.contains(point) } }

    private func index(at point: CGPoint) -> Int? { words.firstIndex { $0.rect.contains(point) } }

    // MARK: - なぞる

    mutating func press(at point: CGPoint) {
        let (mark, word) = (mark(at: point), index(at: point))
        stroke = Stroke(start: point, last: point, mark: mark, isOnWord: mark == nil && word != nil, passed: mark == nil ? Set([word].compactMap { $0 }) : [])
        draft = bars(stroke?.passed ?? [])
    }

    /// slack は、動かしたとみなすまでの長さ（画面の 4pt を、画素に直したもの）
    mutating func drag(to point: CGPoint, slack: CGFloat) {
        guard var stroke else { return }
        if hypot(point.x - stroke.start.x, point.y - stroke.start.y) > slack { stroke.hasMoved = true }
        if stroke.isOnWord {
            // 速く動かすと、知らせの間が空く。間にある単語も拾う
            stroke.passed.formUnion(passed(from: stroke.last, to: point))
            draft = bars(stroke.passed)
        } else if stroke.hasMoved {
            // 余白から横になぞったら文字を、斜めに引いたら四角を塗る
            let across = stroke.mark == nil && abs(point.y - stroke.start.y) < slack * 3 ? passed(from: stroke.start, to: point) : []
            stroke.passed = across
            let box = CGRect(x: min(stroke.start.x, point.x), y: min(stroke.start.y, point.y), width: abs(point.x - stroke.start.x), height: abs(point.y - stroke.start.y))
            draft = across.isEmpty ? [box.intersection(CGRect(origin: .zero, size: size))] : bars(across)
        }
        stroke.last = point
        self.stroke = stroke
    }

    mutating func release(slack: CGFloat) {
        guard let stroke else { return }
        let drawn = draft
        (self.stroke, draft) = (nil, [])
        if let mark = stroke.mark, !stroke.hasMoved {
            change { $0.remove(at: mark) }
        } else if !stroke.passed.isEmpty {
            change { $0 += drawn }
        } else if let box = drawn.first, !box.isNull, min(box.width, box.height) >= slack * 1.5 {
            change { $0.append(box) }
        }
    }

    private func passed(from: CGPoint, to: CGPoint) -> Set<Int> {
        let steps = max(Int((hypot(to.x - from.x, to.y - from.y) / 2).rounded(.up)), 1)
        return (0...steps).reduce(into: []) { passed, step in
            let share = CGFloat(step) / CGFloat(steps)
            if let index = index(at: CGPoint(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share)) { passed.insert(index) }
        }
    }

    /// 同じ行の単語は、間も含めて1本にする
    private func bars(_ passed: Set<Int>) -> [CGRect] {
        Dictionary(grouping: passed.map { words[$0] }, by: \.line).sorted { $0.key < $1.key }.map { line in line.value.dropFirst().reduce(line.value[0].rect) { $0.union($1.rect) } }
    }

    // MARK: - 戻す

    private mutating func change(_ body: (inout [CGRect]) -> Void) {
        past.append(marks)
        future = []
        body(&marks)
    }

    mutating func undo() {
        guard let last = past.popLast() else { return }
        future.append(marks)
        marks = last
    }

    mutating func redo() {
        guard let next = future.popLast() else { return }
        past.append(marks)
        marks = next
    }
}
