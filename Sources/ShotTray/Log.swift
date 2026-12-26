import Foundation
import os

/// 動きの記録（`log stream --level debug --predicate 'subsystem == "com.iam74k4.ShotTray"'`）。
/// うまくいかなかったことは残り、後から `log show` で追える。ファイルの名前と場所は書かない
enum Log {
    static let shelf = Logger(subsystem: "com.iam74k4.ShotTray", category: "shelf")
    static let app = Logger(subsystem: "com.iam74k4.ShotTray", category: "app")

    /// エラーの種類と番号（説明の文には、ファイルの名前が入ることがある）
    static func code(_ error: any Error) -> String {
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }
}
