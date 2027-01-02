import Foundation
import Testing

/// 調査用: 説明が空の失敗と、説明の無い失敗を書き出させる
@Suite(.enabled(if: ProcessInfo.processInfo.environment["PROBE"] != nil)) struct ProbeTests {
    @Test func emptyComment() { #expect(Bool(false), "") }
    @Test func noComment() { let none: Comment? = nil; #expect(Bool(false), none) }
}
