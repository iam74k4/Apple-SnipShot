// swift-tools-version: 5.10
import PackageDescription

// SnipShot — 撮ったスクリーンショットを画面の隅のトレイに残す、メニューバーのアプリ。
// Mac App Store で配るので、いつもサンドボックスの中で動かす（bundle/SnipShot.entitlements）。
let package = Package(
    name: "SnipShot",
    platforms: [.macOS("14.0")],
    targets: [
        .executableTarget(name: "SnipShot", path: "Sources/SnipShot"),
        .testTarget(name: "SnipShotTests", dependencies: ["SnipShot"], path: "Tests/SnipShotTests"),
    ]
)
