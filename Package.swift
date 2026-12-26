// swift-tools-version: 5.10
import PackageDescription

// ShotTray — 撮ったスクリーンショットを画面の隅のトレイに残す、メニューバーのアプリ。
// Mac App Store で配るので、いつもサンドボックスの中で動かす（bundle/ShotTray.entitlements）。
let package = Package(
    name: "ShotTray",
    platforms: [.macOS("14.0")],
    targets: [
        .executableTarget(name: "ShotTray", path: "Sources/ShotTray"),
        .testTarget(name: "ShotTrayTests", dependencies: ["ShotTray"], path: "Tests/ShotTrayTests"),
    ]
)
