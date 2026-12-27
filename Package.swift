// swift-tools-version: 5.10
import PackageDescription

// SnipTuck — 撮ったスクリーンショットを画面の隅のトレイに残す、メニューバーのアプリ。
// Mac App Store で配るので、いつもサンドボックスの中で動かす（bundle/SnipTuck.entitlements）。
let package = Package(
    name: "SnipTuck",
    platforms: [.macOS("14.0")],
    targets: [
        .executableTarget(name: "SnipTuck", path: "Sources/SnipTuck"),
        .testTarget(name: "SnipTuckTests", dependencies: ["SnipTuck"], path: "Tests/SnipTuckTests"),
    ]
)
