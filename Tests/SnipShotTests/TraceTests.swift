import AppKit
import ImageIO
@testable import SnipShot
import Testing

/// なぞって範囲を決める決まり。本物と同じ届き方をまねる:
/// 動きとクリックは起きたときだけ届き、キーの上げ下げは届かない。タイマーは、見張っている間だけ回る
@Suite struct TraceTests {
    enum Act {
        case move(CGFloat, CGFloat), type, button(Bool), tap
        /// 押さえているキー（o: option、c: command、s: shift）
        case keys(String)
    }

    /// キーの時刻の見え方。そのまま・0.5秒ごとにまとめて届く（macOS 27。27.2.1 で測った）
    enum Clock: CaseIterable { case exact, late }
    typealias Step = (Double, Act)

    private static let center = Trace.Screen(id: 1, frame: .init(x: 0, y: 0, width: 1440, height: 900), scale: 2)
    private static let right = Trace.Screen(id: 2, frame: .init(x: 1440, y: -100, width: 1920, height: 1080), scale: 1)
    private static let above = Trace.Screen(id: 3, frame: .init(x: -200, y: 900, width: 1920, height: 1080), scale: 1)

    private static func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, on screen: Trace.Screen = center) -> Trace.Area {
        .init(.init(x: x, y: y), .init(x: x + width, y: y + height), on: screen)
    }

    private let area = TraceTests.box(10, 10, 90, 40)

    /// base は始める時刻（刻みのどこで押しても同じになることを見る）。typedLast は、直前の操作が文字か、修飾キーか。
    /// extra は、離した後に回ったタイマーの数
    private func run(_ steps: [Step], from: CGPoint, _ clock: Clock, base: Double, typedLast: Bool) -> (out: [Trace.Output], extra: Int, isWatching: Bool) {
        var trace = Trace(at: from, time: base - 9)
        var at = from, keys = "", isDown = false, out: [Trace.Output] = [], ticks = 0, extra = 0
        var flags = [base - 50], types = [base - (typedLast ? 40 : 60)]
        func seen(_ times: [Double], _ now: Double) -> Double {
            let floor = { (time: Double) in (time * 2).rounded(.down) / 2 }
            // 2つの時刻は別々に読むので、わずかにずれる
            switch clock {
            case .exact: return times.last!
            case .late: return floor(times.last { $0 <= floor(now) }!) - .random(in: 0...0.001)
            }
        }
        func feed(_ now: Double, isButton: Bool = false) {
            let isHeld = keys.contains("o") && keys.contains("c")
            // 本物と同じく、2つのキーを押していなければ、位置だけを伝える
            guard isHeld || trace.isWatching else {
                trace.rest(at: at, time: now)
                return
            }
            let output = trace.feed(.init(at: at, time: now, isHeld: isHeld, hasOther: keys.contains("s"), flagsAt: seen(flags, now), keyAt: seen(types, now),
                                          isButtonDown: isButton || isDown, screens: [Self.center, Self.right, Self.above]))
            if output != .none { out.append(output) }
        }
        var rest = steps[...]
        let first = Int(((steps.first?.0 ?? 0) * 120).rounded(.down)), end = Int((steps.last!.0 + 0.5) * 120)
        for tick in first...end {
            let now = Double(tick) / 120
            while let (time, act) = rest.first, time <= now {
                rest.removeFirst()
                switch act {
                case .move(let x, let y):
                    at = .init(x: x, y: y)
                    feed(base + time)
                case .button(let down):
                    isDown = down
                    if down { feed(base + time, isButton: true) }
                // 短いクリック。届いたときには、もう指が離れている
                case .tap: feed(base + time, isButton: true)
                case .keys(let held):
                    keys = held
                    flags.append(base + time)
                case .type: types.append(base + time)
                }
            }
            if trace.isWatching {
                ticks = keys.isEmpty ? ticks + 1 : 0
                extra = max(extra, ticks)
                feed(base + now)
            }
        }
        return (out, extra, trace.isWatching)
    }

    /// 動き始めの1つ目から少し離れた所に届く、本物に近い動き
    private func sweep(_ time: ClosedRange<Double>, _ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat)) -> [Step] {
        let length = time.upperBound - time.lowerBound, count = max(2, Int(length * 100))
        return (1...count).map { index in
            let part = CGFloat(index) / CGFloat(count)
            return (time.lowerBound + length * Double(part), .move(a.0 + (b.0 - a.0) * part, a.1 + (b.1 - a.1) * part))
        }
    }

    /// 途中の広がり（update）は、見たいときだけ比べる。shotsOnly は、撮った範囲だけを比べる
    private func check(_ name: String, from: CGPoint = .init(x: 10, y: 10), clocks: [Clock] = Clock.allCases, updates: Bool = false, shotsOnly: Bool = false,
                       _ steps: [Step], _ want: [Trace.Output], sourceLocation: SourceLocation = #_sourceLocation) {
        var wrong: [String] = []
        for clock in clocks {
            for base in stride(from: 100, to: 100.5, by: 0.07) {
                for typedLast in [true, false] {
                    let result = run(steps, from: from, clock, base: base, typedLast: typedLast)
                    let out = result.out.filter {
                        switch $0 {
                        case .shoot: true
                        case .update: updates
                        default: !shotsOnly
                        }
                    }
                    // どの場面でも、離したら見張りが止まる（ふだんは CPU を使わない）
                    if out != want || result.isWatching || result.extra > 1 { wrong.append("\(clock) \(base) \(typedLast) 見張り \(result.isWatching) \(result.extra) \(out)") }
                }
            }
        }
        #expect(wrong.isEmpty, "\(name): \(wrong.first ?? "")", sourceLocation: sourceLocation)
    }

    @Test func shootsWhatWasTraced() {
        check("押してなぞって離すと撮れる", [(0, .keys("oc")), (0.3, .move(100, 50)), (0.8, .keys(""))], [.begin(area), .shoot(area)])
        check("左上へなぞっても同じ範囲", from: .init(x: 100, y: 50), [(0, .keys("oc")), (0.3, .move(10, 10)), (0.8, .keys(""))], [.begin(area), .shoot(area)])
        check("option だけ離しても撮れる", [(0, .keys("oc")), (0.01, .move(100, 50)), (0.8, .keys("c")), (1, .keys(""))], [.begin(area), .shoot(area)])
        check("文字を打った後でも始まる", [(-1.2, .type), (0, .keys("oc")), (0.01, .move(100, 50)), (0.8, .keys(""))], [.begin(area), .shoot(area)])
        check("撮った直後に ⌘V を押しても、そのまま残る", [(0, .keys("oc")), (0.01, .move(100, 50)), (0.8, .keys("c")), (0.85, .type), (0.9, .keys(""))], [.begin(area), .shoot(area)])
        check("長く押してあれば、動いてすぐ始まる", [(0, .keys("oc")), (1, .move(100, 50)), (1.05, .keys(""))], [.begin(area), .shoot(area)])
    }

    @Test func quickSweepsAreNotLost() {
        for (wait, drag, rest) in [(0.02, 0.13, 0.65), (0, 0.15, 0.06), (0.1, 0.08, 0.04), (0.3, 0.12, 0.06), (0.3, 0.15, 0.06), (1, 0.1, 0.03)] {
            check("\(wait) 秒止まり、\(drag) 秒でなぞり、\(rest) 秒後に離しても撮れる", shotsOnly: true,
                  [(0, .keys("oc"))] + sweep(wait...(wait + drag), (10, 10), (100, 50)) + [(wait + drag + rest, .keys(""))], [.shoot(area)])
        }
    }

    @Test func startsWhereThePointerWasBeforePressing() {
        check("止まって押してから動かしても、始点は押した所", [(0, .keys("oc")), (1, .move(19, 14)), (1.01, .move(60, 30)), (1.3, .move(100, 50)), (1.5, .keys(""))],
              [.begin(Self.box(10, 10, 50, 20)), .shoot(area)])
        check("動かしながら押しても、始点は押す前の位置", from: .init(x: 0, y: 0),
              sweep(-0.2 ... -0.01, (0, 0), (10, 10)) + [(0, .keys("oc")), (0.01, .move(14, 13)), (0.8, .move(100, 50)), (1, .keys(""))], [.begin(area), .shoot(area)])
        let next = Self.box(100, 50, 100, 100)
        check("やめて離し、動かさずに押し直しても始まる",
              [(0, .keys("oc")), (0.01, .move(100, 50)), (0.8, .button(true)), (0.85, .button(false)), (0.9, .keys("")), (1, .keys("oc")), (1.01, .move(200, 150)), (1.8, .keys(""))],
              [.begin(area), .cancel(.button), .begin(next), .shoot(next)])
        let late = Self.box(12, 10, 88, 40)
        check("始まる前に離し、動かさずに押し直しても始まる", [(0, .keys("oc")), (0.05, .move(12, 10)), (0.1, .keys("")), (0.2, .keys("oc")), (0.25, .move(100, 50)), (1, .keys(""))],
              [.begin(late), .shoot(late)])
    }

    @Test func ignoresShortcutsAndSlips() {
        check("ショートカットを打つと始まらない", clocks: [.exact], [(0, .keys("oc")), (0.05, .move(11, 10)), (0.06, .type), (0.4, .move(200, 90)), (0.5, .keys(""))], [])
        check("短い間の揺れでは始まらない", clocks: [.exact], [(0, .keys("oc")), (0.05, .move(80, 50)), (0.08, .keys(""))], [])
        check("動かしながら短く押しても始まらない", from: .init(x: 0, y: 0), sweep(-0.2 ... -0.01, (0, 0), (10, 10)) + [(0, .keys("oc")), (0.05, .move(80, 50)), (0.08, .keys(""))], [])
        check("小さい揺れでは始まらない", [(0, .keys("oc")), (0.9, .move(18, 14)), (1, .keys(""))], [])
        check("押しただけでは何も起きない", [(0, .keys("oc")), (2, .keys(""))], [])
        let paste: [Step] = [(0, .keys("oc")), (0.1, .type), (0.2, .move(100, 50)), (0.6, .move(300, 200)), (0.65, .keys(""))]
        check("⌥⌘V の後に、押したまま動かしても始まらない", clocks: [.exact], paste, [])
        // V を押したことが届くまで（長くて0.5秒）は、始まることがある。届いたらやめるので、撮れはしない
        check("⌥⌘V の知らせが遅れても、撮れはしない", shotsOnly: true, paste, [])
        check("⌥⌘V を離した直後に動かしても始まらない", [(0, .keys("oc")), (0.1, .type), (0.15, .keys("")), (0.17, .move(100, 50)), (0.6, .move(300, 200))], [])
    }

    @Test func stopsWhenAnythingElseIsPressed() {
        check("なぞる途中でキーを押すとやめる", [(0, .keys("oc")), (0.01, .move(100, 50)), (0.4, .type), (0.5, .move(200, 90)), (1, .keys(""))], [.begin(area), .cancel(.key)])
        check("なぞる途中でクリックするとやめる", [(0, .keys("oc")), (0.01, .move(100, 50)), (0.8, .button(true)), (0.85, .button(false)), (0.9, .move(200, 90)), (1, .keys(""))],
              [.begin(area), .cancel(.button)])
        check("ごく短いクリックでもやめる", [(0, .keys("oc")), (0.01, .move(100, 50)), (0.8, .tap), (0.9, .move(200, 90)), (1, .keys(""))], [.begin(area), .cancel(.button)])
        check("ドラッグ中に押しても始まらない", [(-0.1, .button(true)), (0, .keys("oc")), (0.3, .move(100, 50)), (0.5, .keys("")), (0.6, .button(false))], [])
        check("押したままクリックしたらやめる", [(0, .keys("oc")), (0.3, .button(true)), (0.35, .button(false)), (0.5, .move(150, 80)), (0.6, .keys(""))], [])
        check("途中で shift を足すとやめる", [(0, .keys("oc")), (0.01, .move(100, 50)), (0.8, .keys("ocs")), (0.9, .keys("oc")), (1, .move(200, 90)), (1.4, .keys(""))],
              [.begin(area), .cancel(.modifier)])
        check("shift も一緒に押していたら始まらない", [(0, .keys("ocs")), (0.3, .move(100, 50)), (0.6, .keys("oc")), (1, .move(200, 90)), (1.4, .keys(""))], [])
        check("細すぎる範囲は撮らない", [(0, .keys("oc")), (0.3, .move(100, 12)), (0.8, .keys(""))], [.begin(Self.box(10, 10, 90, 2)), .cancel(.small)])
    }

    @Test func staysOnTheScreenWhereItStarted() {
        check("隣の画面へ出ても、始めた画面の端で止まる", from: .init(x: 1400, y: 800), updates: true, [(0, .keys("oc")), (0.01, .move(1420, 700)), (0.8, .move(1700, 950)), (0.9, .keys(""))],
              [.begin(Self.box(1400, 700, 20, 100)), .update(Self.box(1400, 800, 40, 100)), .shoot(Self.box(1400, 800, 40, 100))])
        check("隣の画面で始めたら、その画面の範囲と倍率", from: .init(x: 1500, y: 0), [(0, .keys("oc")), (0.01, .move(1600.4, 50.6)), (0.8, .keys(""))],
              [.begin(Self.box(1500, 0, 100, 51, on: Self.right)), .shoot(Self.box(1500, 0, 100, 51, on: Self.right))])
        check("上の端ぴったりから始めても、その画面", from: .init(x: 10, y: 900), [(0, .keys("oc")), (0.01, .move(100, 860)), (0.8, .keys(""))],
              [.begin(Self.box(10, 860, 90, 40)), .shoot(Self.box(10, 860, 90, 40))])
        check("画面の無い所からは始めない", from: .init(x: -500, y: 10), [(0, .keys("oc")), (0.01, .move(100, 50)), (0.8, .keys(""))], [])
    }

    @Test func alignsToPixels() {
        let rounded = Self.box(10.5, 10, 90, 41)
        check("小数の位置は、画素の境目に丸める", from: .init(x: 10.3, y: 10.2), [(0, .keys("oc")), (0.01, .move(100.6, 50.8)), (0.8, .keys(""))], [.begin(rounded), .shoot(rounded)])
        check("同じ画素の中の動きでは、描き直さない", updates: true, [(0, .keys("oc")), (0.01, .move(100, 50)), (0.8, .move(100.1, 50.1)), (0.9, .keys(""))], [.begin(area), .shoot(area)])
        // 撮影に渡す値は左上から数え、枠と同じ大きさになる
        let odd = Trace.Area(.init(x: 1500.4, y: -60), .init(x: 1600, y: 40.7), on: Self.right)
        #expect(odd.rect == .init(x: 60, y: 40, width: 100, height: 101))
        #expect(odd.source == .init(x: 60, y: 939, width: 100, height: 101))
        #expect((odd.pixelWidth, odd.pixelHeight) == (100, 101))
        #expect((area.pixelWidth, area.pixelHeight) == (180, 80) && area.source.maxY == 890)
    }

    /// 設定を切ったら、なぞっている途中でもやめる
    @Test func abandonsWhenTurnedOff() {
        var trace = Trace(at: .init(x: 10, y: 10), time: 0)
        #expect(trace.abandon() == .none)
        var input = Trace.Input(at: .init(x: 100, y: 50), time: 10, isHeld: true, hasOther: false, flagsAt: 9, keyAt: 1, isButtonDown: false, screens: [Self.center])
        #expect(trace.feed(input) == .begin(area))
        #expect(trace.abandon() == .cancel(.unavailable))
        #expect(!trace.isWatching)
        input.isHeld = false
        #expect(trace.feed(input) == .none)
    }

    /// 札は、選んだ中身を隠さず、ポインタにも隠れず、画面からはみ出さない
    @Test @MainActor func keepsTheLabelOnTheScreen() {
        let size = CGSize(width: 180, height: 15), screen = CGSize(width: 1440, height: 900)
        for rect in [CGRect(x: 100, y: 100, width: 300, height: 200), CGRect(x: 1300, y: 0, width: 140, height: 200), CGRect(x: 0, y: 0, width: 60, height: 60), CGRect(x: 1000, y: 850, width: 440, height: 50)] {
            let label = TraceShade.labelFrame(size, beside: rect, in: screen)
            #expect(CGRect(origin: .zero, size: screen).contains(label))
            #expect(!label.intersects(rect))
            // 右下へなぞっている間のポインタ
            #expect(!label.intersects(CGRect(x: rect.maxX, y: rect.minY - 18, width: 13, height: 18)))
        }
    }
}

/// なぞった後: 撮る・保存する・トレイに積む。本物の画面は撮らない
@MainActor
@Suite struct TracerTests {
    private let screen = Trace.Screen(id: 1, frame: CGRect(x: -30_000, y: 0, width: 1440, height: 900), scale: 2)

    private func image(width: Int = 60, height: Int = 40) throws -> CGImage {
        try #require(NSBitmapImageRep(data: pngData(width: width, height: height))?.cgImage)
    }

    private func area(_ width: CGFloat) -> Trace.Area { .init(CGPoint(x: -29_990, y: 10), CGPoint(x: -29_990 + width, y: 50), on: screen) }

    /// 続けて撮っても、撮った順に届く。1枚が撮れなくても、次は撮れる
    @Test func deliversShotsInOrder() async throws {
        let tracer = Tracer(), image = try image()
        var shot: [CGFloat] = [], failed = 0
        tracer.capture = { area in
            try await Task.sleep(for: .milliseconds(area.rect.width == 30 ? 80 : 5))
            guard area.rect.width != 40 else { throw CocoaError(.featureUnsupported) }
            shot.append(area.rect.width)
            return image
        }
        var scales: [CGFloat] = []
        tracer.onShot = { scales.append($1) }
        tracer.onFailed = { failed += 1 }
        for width in [30, 40, 50] as [CGFloat] { tracer.handle(.shoot(area(width))) }
        await tracer.waitUntilShot()
        #expect(shot == [30, 50])
        #expect(scales == [2, 2])
        #expect(failed == 1)
    }

    /// 幕は、撮影に写らず、やめるクリックを受け取り、終わったら消える
    @Test func coversTheScreenOnlyWhileTracing() async throws {
        _ = NSApplication.shared
        func shades() -> [NSWindow] { NSApp.windows.filter { $0.level == .screenSaver && $0.isVisible && $0.frame.minX < -20_000 } }
        let tracer = Tracer(), image = try image()
        tracer.capture = { _ in image }
        tracer.handle(.begin(area(30)))
        let shade = try #require(shades().first)
        #expect(shade.sharingType == .none && !shade.ignoresMouseEvents && !shade.canBecomeKey)
        tracer.handle(.update(area(60)))
        #expect(shades().count == 1)
        tracer.handle(.cancel(.button))
        #expect(shades().isEmpty)
        tracer.handle(.begin(area(30)))
        tracer.handle(.shoot(area(60)))
        await tracer.waitUntilShot()
        #expect(shades().isEmpty)
    }

    /// 保存したものは、名前からも印からもスクショと分かる。同じ秒に撮っても、上書きしない
    @Test func savesLikeAScreenshot() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let name = ShotFiles.name(at: Date(timeIntervalSince1970: 1_798_000_000), timeZone: try #require(TimeZone(identifier: "Asia/Tokyo")))
        #expect(name == "スクリーンショット 2026-12-23 13.26.40")
        #expect(ScreenshotFolder.namePrefixes.contains { name.hasPrefix($0) })
        let image = try image()
        let urls = try (1...3).map { _ in try ShotFiles.save(image, scale: 2, as: name, in: folder) }
        #expect(urls.map(\.lastPathComponent) == ["\(name).png", "\(name) 2.png", "\(name) 3.png"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).count == 3)
        #expect(urls.allSatisfy(ScreenshotFolder.hasScreenCaptureMark))
        let source = try #require(CGImageSourceCreateWithURL(urls[0] as CFURL, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 60 && properties[kCGImagePropertyDPIWidth] as? Double == 144)
        // 書けないフォルダでは、何も残さずに知らせる
        #expect(throws: (any Error).self) { try ShotFiles.save(image, scale: 2, as: name, in: folder.appending(path: "無い")) }
    }

    /// 保存すると、macOS で撮ったものと同じ道でトレイに出る。名前を変えても残る
    @Test func reachesTheTray() async throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let shelf = ShelfController()
        shelf.screens = { [hiddenScreen] }
        shelf.isVoiceOverOn = { false }
        shelf.apply(.init(), folder: folder, loss: nil)
        await shelf.waitUntilStarted()
        let url = try ShotFiles.save(image(), scale: 2, as: ShotFiles.name(at: .now), in: folder)
        shelf.refresh()
        try await eventually { shelf.items.map(\.url.lastPathComponent) == [url.lastPathComponent] }
        try FileManager.default.moveItem(at: url, to: folder.appending(path: "見積.png"))
        try await eventually { shelf.items.map(\.url.lastPathComponent) == ["見積.png"] }
        shelf.apply(.init(isEnabled: false), folder: nil, loss: nil)
    }

    /// 許可は、使う人がオンにしたときだけ求める。後から許可されたら気づく
    @Test func asksForPermissionOnlyWhenTurnedOn() async throws {
        var isAllowed = false, asked = 0, changes = 0
        let permission = ScreenPermission(check: { isAllowed })
        permission.request = { asked += 1 }
        permission.onChange = { changes += 1 }
        permission.interval = 0.02
        permission.refresh()
        #expect(asked == 0 && !permission.isAllowed)
        permission.ask()
        #expect(asked == 1)
        try await Task.sleep(for: .milliseconds(60))
        #expect(changes == 0)
        isAllowed = true
        try await eventually { permission.isAllowed && changes == 1 }
        permission.ask()
        #expect(asked == 1)
        isAllowed = false
        permission.refresh()
        #expect(!permission.isAllowed && changes == 2)
    }
}
