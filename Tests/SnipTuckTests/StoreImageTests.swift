import AppKit
@testable import SnipTuck
import SwiftUI
import Testing

/// App Store の画像に置く画面を、地を透かした PNG に書き出す（make store-images が使う。文と配置は scripts/store-images.json）。
/// 画面はアプリの本物。中のスクショとメールの画面は、作った見本
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SNIPTUCK_STORE_PARTS"] != nil)) struct StoreImageTests {
    private let folder = URL(filePath: ProcessInfo.processInfo.environment["SNIPTUCK_STORE_PARTS"] ?? "/tmp")
    private let isJapanese = ProcessInfo.processInfo.environment["SNIPTUCK_LANGUAGE"] != "en"
    private let now = Date(timeIntervalSince1970: 100_000)

    init() {
        translationLocale = Locale(identifier: isJapanese ? "ja" : "en")
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        translationBundle = isJapanese ? .main : Bundle(url: root.appending(path: "bundle/en.lproj")) ?? .main
    }

    /// 1pt を scale 画素で書き出す。大きく置くものほど細かくし、引き伸ばさない
    private func save(_ name: String, _ view: some View, size: CGSize? = nil, scale: CGFloat) async throws {
        let hosting = NSHostingView(rootView: view.environment(\.controlActiveState, .key))
        let size = size ?? hosting.fittingSize
        let window = ActiveWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        (window.isOpaque, window.backgroundColor) = (false, .clear)
        window.contentView = hosting
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(700))
        let rep = try bitmap(size, scale: scale)
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        try write(rep, name)
        window.close()
    }

    /// 使っている最中の色で描く（前面でない窓では、スイッチが灰色になる）
    private final class ActiveWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
        /// AppKit は、スイッチの色をこの答えで決める（公開されていない名前。テストの中だけで使う）
        @objc(hasKeyAppearance) var hasKeyAppearance: Bool { true }
    }

    private func bitmap(_ size: CGSize, scale: CGFloat) throws -> NSBitmapImageRep {
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = size
        return rep
    }

    private func write(_ rep: NSBitmapImageRep, _ name: String) throws {
        try #require(rep.representation(using: .png, properties: [:])).write(to: folder.appending(path: name + ".png"))
    }

    // MARK: 見本のスクショ

    private func image(_ view: some View) throws -> NSImage {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light))
        renderer.scale = 2
        return NSImage(cgImage: try #require(renderer.cgImage), size: .zero)
    }

    private func samples() throws -> ([ScreenshotItem], [URL: NSImage]) {
        let shots: [(String, TimeInterval, NSImage)] = try [
            ("1.png", 20, image(SampleSite(isJapanese: isJapanese))),
            ("2.png", 190, image(SampleChart(isJapanese: isJapanese))),
            ("3.mov", 720, image(SampleScenery())),
            ("4.png", 2400, image(SampleChat(isJapanese: isJapanese))),
            ("5.png", 4000, image(SampleCalendar(isJapanese: isJapanese))),
            ("6.png", 7600, image(SampleColors())),
        ]
        var images: [URL: NSImage] = [:]
        let items = shots.map { name, age, image in
            let url = URL(filePath: "/tmp/Screenshot \(name)")
            images[url] = image
            return ScreenshotItem(url: url, date: now.addingTimeInterval(-age))
        }
        return (items, images)
    }

    private func tray(_ count: Int = 5) throws -> (ShelfStore, ShotThumbnails) {
        let (items, images) = try samples()
        let (store, thumbnails) = (ShelfStore(), ShotThumbnails())
        thumbnails.preview(images)
        (store.items, store.now) = (Array(items.prefix(count)), now)
        return (store, thumbnails)
    }

    // MARK: 画面

    @Test func parts() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // メニューバーの印
        let glyph = try bitmap(CGSize(width: 18, height: 18), scale: 8)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: glyph)
        TrayGlyph.menuBarImage.draw(in: CGRect(x: 0, y: 0, width: 18, height: 18))
        NSGraphicsContext.restoreGraphicsState()
        try write(glyph, "glyph")

        let (store, thumbnails) = try tray()
        try await save("pile", ShelfView(store: store, thumbnails: thumbnails, actions: .none), size: ShelfLayout.pileSize(count: 5), scale: 6)

        // 1440×900 の画面で広げたところ。下から2枚目に乗せ、横に大きく見せる
        store.isExpanded = true
        store.fit = ShelfLayout.fit(5, screenHeight: 866)
        let size = ShelfLayout.listSize(store.fit)
        try await save("list", ShelfView(store: store, thumbnails: thumbnails, actions: .none), size: size, scale: 2)
        store.pointer = CGPoint(x: size.width / 2, y: size.height - 230 * store.fit.scale)
        try await save("list-hover", ShelfView(store: store, thumbnails: thumbnails, actions: .none), size: size, scale: 2)
        let second = try #require(thumbnails.images[store.items[1].url])
        try await save("preview", ShotPreviewView(image: second, isVideo: false),
                       size: CGSize(width: second.size.width / 2 + ShelfLayout.outer * 2, height: second.size.height / 2 + ShelfLayout.outer * 2), scale: 2)

        let first = try #require(thumbnails.images[store.items[0].url])
        try await save("dragged", ShotThumbnail(image: first, isVideo: false, size: ShelfLayout.thumbnailSize, radius: ShelfView.cardRadius).opacity(0.9), scale: 2)
        try await save("mail", SampleMail(isJapanese: isJapanese), scale: 2)

        try await save("menu", try menu(), scale: 4)
        try trace(on: first)
        try await save("settings", try settings(), scale: 3)
    }

    private func access() throws -> FolderAccess {
        let access = FolderAccess(defaults: try defaults(), makeBookmark: { _ in Data([1]) }, resolveBookmark: { _ in throw CocoaError(.fileNoSuchFile) })
        // 画面に出る名前を、画像の言語にそろえる
        let desktop = try temporaryFolder("SnipTuckStore").appending(path: isJapanese ? "デスクトップ" : "Desktop", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
        access.adopt(desktop)
        access.shotArrived()
        return access
    }

    private func defaults() throws -> UserDefaults { try temporaryDefaults(in: temporaryFolder("SnipTuckStore")) }

    private func menu() throws -> some View {
        let (items, images) = try samples()
        let recent = RecentShots()
        recent.preview(items: items, now: now)
        recent.thumbnails.preview(images)
        let tray = ShelfStore()
        tray.items = items
        return RecentMenuView(recent: recent, access: try access(), tray: tray, preferences: Preferences(defaults: try defaults()), actions: .none)
            .background(Color(white: 0.17))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
    }

    private func settings() throws -> some View {
        let form = SettingsView(preferences: Preferences(defaults: try defaults()), access: try access(), recent: RecentShots(), launchAtLogin: LaunchAtLogin(), permission: ScreenPermission(check: { false }), onChooseFolder: {}, maxHeight: 2000)
        return SampleWindow(title: tr("SnipTuck の設定")) { form }
    }

    /// なぞっている間の、本物の幕と枠と札。下に見本のページを敷く
    private func trace(on image: NSImage) throws {
        let screen = Trace.Screen(id: 0, frame: CGRect(x: 0, y: 0, width: 720, height: 450), scale: 2)
        let shade = TraceShade(.init(CGPoint(x: 700, y: 48), CGPoint(x: 402, y: 346), on: screen))
        let layer = try #require(shade.view?.layer)
        let rep = try bitmap(screen.frame.size, scale: 2)
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSBezierPath(roundedRect: screen.frame, xRadius: 12, yRadius: 12).addClip()
        image.draw(in: screen.frame)
        for sublayer in layer.sublayers ?? [] {
            sublayer.displayIfNeeded()
            context.cgContext.saveGState()
            context.cgContext.translateBy(x: sublayer.frame.minX, y: sublayer.frame.minY)
            sublayer.render(in: context.cgContext)
            context.cgContext.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        try write(rep, "trace")
    }
}

// MARK: - 見本

private struct SampleWindow<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title).font(.system(size: 13, weight: .semibold))
                HStack(spacing: 8) {
                    ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.78, blue: 0.25)], id: \.self) {
                        Circle().fill($0).frame(width: 12, height: 12)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
            }
            .frame(height: 30)
            content
        }
        .fixedSize()
        .background(Color(white: 0.145))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
    }
}

private struct SampleMail: View {
    let isJapanese: Bool

    var body: some View {
        SampleWindow(title: isJapanese ? "新規メッセージ" : "New Message") {
            VStack(alignment: .leading, spacing: 0) {
                row(isJapanese ? "宛先:" : "To:", isJapanese ? "デザインチーム" : "Design team")
                row(isJapanese ? "件名:" : "Subject:", isJapanese ? "トップページの案" : "Home page draft")
                Text(isJapanese ? "トップページの案です。\n見出しの大きさを見てください。" : "Here’s the home page draft.\nPlease check the headline size.")
                    .lineSpacing(5)
                    .padding(16)
                Spacer(minLength: 0)
            }
            .font(.system(size: 14))
            .frame(width: 500, height: 380, alignment: .topLeading)
            .background(Color(white: 0.115))
        }
    }

    private func row(_ name: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(name).foregroundStyle(.secondary)
                Text(value)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 38)
            Rectangle().fill(.white.opacity(0.09)).frame(height: 1)
        }
    }
}

/// 店のトップページ
private struct SampleSite: View {
    let isJapanese: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 26) {
                Circle().fill(Color(red: 0.12, green: 0.42, blue: 0.36)).frame(width: 22, height: 22)
                Spacer()
                ForEach(isJapanese ? ["豆", "器具", "店舗"] : ["Beans", "Tools", "Shops"], id: \.self) { Text($0) }
            }
            .font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 36)
            .frame(height: 56)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 16) {
                    Text(isJapanese ? "朝の一杯を、\n焼きたての豆で。" : "Fresh beans\nfor your morning.").font(.system(size: 38, weight: .bold)).lineSpacing(4)
                    Text(isJapanese ? "注文を受けてから焼いて送ります。" : "Roasted after you order.").font(.system(size: 15)).foregroundStyle(.secondary)
                    Text(isJapanese ? "豆を選ぶ" : "Choose beans").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 22).frame(height: 42).background(Color(red: 0.12, green: 0.42, blue: 0.36), in: Capsule())
                }
                .padding(.leading, 36)
                Spacer(minLength: 0)
                ZStack {
                    Circle().fill(Color(red: 0.96, green: 0.78, blue: 0.52)).frame(width: 270)
                    Image(systemName: "cup.and.saucer.fill").font(.system(size: 116)).foregroundStyle(Color(red: 0.36, green: 0.2, blue: 0.13))
                }
                .padding(.trailing, 34)
            }
            .frame(height: 394)
            .background(Color(red: 0.98, green: 0.94, blue: 0.87))
        }
        .frame(width: 720, height: 450)
        .foregroundStyle(Color(red: 0.16, green: 0.13, blue: 0.11))
        .background(.white)
    }
}

/// 月ごとの棒グラフ
private struct SampleChart: View {
    let isJapanese: Bool
    private let values: [CGFloat] = [0.42, 0.5, 0.46, 0.63, 0.71, 0.92]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text(isJapanese ? "月ごとの来店数" : "Visits by month").font(.system(size: 22, weight: .bold))
                Spacer()
                Text(verbatim: "+29%").font(.system(size: 20, weight: .semibold)).foregroundStyle(Color(red: 0.1, green: 0.55, blue: 0.35))
            }
            HStack(alignment: .bottom, spacing: 24) {
                ForEach(values.indices, id: \.self) { index in
                    VStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 6).fill(index == 5 ? Color(red: 0.25, green: 0.36, blue: 0.85) : Color(red: 0.72, green: 0.77, blue: 0.96)).frame(height: 230 * values[index])
                        Text(isJapanese ? "\(index + 5)月" : ["May", "Jun", "Jul", "Aug", "Sep", "Oct"][index]).font(.system(size: 14)).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .padding(28)
        .frame(width: 560, height: 350)
        .foregroundStyle(Color(white: 0.13))
        .background(.white)
    }
}

/// 画面収録の1コマ
private struct SampleScenery: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.17, green: 0.24, blue: 0.5), Color(red: 0.93, green: 0.55, blue: 0.45), Color(red: 1, green: 0.82, blue: 0.55)], startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(red: 1, green: 0.93, blue: 0.75)).frame(width: 74).offset(x: 110, y: 10)
            Ridge(peaks: [0.62, 0.36, 0.58, 0.42, 0.66]).fill(Color(red: 0.38, green: 0.27, blue: 0.47))
            Ridge(peaks: [0.8, 0.66, 0.74, 0.6, 0.78]).fill(Color(red: 0.17, green: 0.14, blue: 0.29))
        }
        .frame(width: 640, height: 360)
        .clipped()
    }

    private struct Ridge: Shape {
        let peaks: [CGFloat]

        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: 0, y: rect.maxY))
                for (index, peak) in peaks.enumerated() {
                    path.addLine(to: CGPoint(x: rect.width * CGFloat(index) / CGFloat(peaks.count - 1), y: rect.height * peak))
                }
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            }
        }
    }
}

private struct SampleChat: View {
    let isJapanese: Bool

    var body: some View {
        VStack(spacing: 14) {
            bubble(isJapanese ? "明日の集合、10時でいい?" : "Is 10 tomorrow OK?", isMine: false)
            bubble(isJapanese ? "大丈夫。駅の北口で" : "Sure. North exit", isMine: true)
            bubble(isJapanese ? "地図を送るね" : "I’ll send a map", isMine: false)
        }
        .padding(26)
        .frame(width: 480, height: 300)
        .background(Color(red: 0.93, green: 0.95, blue: 0.98))
    }

    private func bubble(_ text: String, isMine: Bool) -> some View {
        Text(text)
            .font(.system(size: 21))
            .foregroundStyle(isMine ? .white : Color(white: 0.12))
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(isMine ? Color(red: 0.2, green: 0.52, blue: 0.95) : .white, in: RoundedRectangle(cornerRadius: 20))
            .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
    }
}

private struct SampleCalendar: View {
    let isJapanese: Bool
    private let marked: [Int: Color] = [4: .orange, 11: .teal, 12: .teal, 18: .pink, 25: .orange]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(isJapanese ? "11月" : "November").font(.system(size: 24, weight: .bold))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(1...30, id: \.self) { day in
                    Text(verbatim: "\(day)")
                        .font(.system(size: 17, weight: marked[day] == nil ? .regular : .bold))
                        .foregroundStyle(marked[day] == nil ? Color(white: 0.2) : .white)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(marked[day] ?? Color(white: 0.955), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .padding(24)
        .frame(width: 520, height: 325, alignment: .top)
        .background(.white)
    }
}

private struct SampleColors: View {
    private let rows: [[Color]] = [
        [Color(red: 0.95, green: 0.42, blue: 0.36), Color(red: 0.98, green: 0.66, blue: 0.3), Color(red: 0.99, green: 0.84, blue: 0.45)],
        [Color(red: 0.2, green: 0.6, blue: 0.55), Color(red: 0.2, green: 0.45, blue: 0.72), Color(red: 0.4, green: 0.34, blue: 0.68)],
    ]

    var body: some View {
        VStack(spacing: 14) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: 14) {
                    ForEach(rows[row].indices, id: \.self) { RoundedRectangle(cornerRadius: 14).fill(rows[row][$0]) }
                }
            }
        }
        .padding(24)
        .frame(width: 480, height: 300)
        .background(Color(red: 0.97, green: 0.96, blue: 0.94))
    }
}
