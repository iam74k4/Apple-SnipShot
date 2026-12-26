import os

/// 動きの記録（`log stream --level debug --predicate 'subsystem == "com.iam74k4.ShotTray"'`）。ファイルの名前と場所は書かない
enum Log {
    static let shelf = Logger(subsystem: "com.iam74k4.ShotTray", category: "shelf")
}
