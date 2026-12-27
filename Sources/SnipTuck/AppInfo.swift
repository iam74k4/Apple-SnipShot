import Foundation

/// アプリの版と、公開しているページの場所
enum AppInfo {
    /// 使い方と問い合わせのページ。決まるまでは空（空の間は画面に出ない。make mas は止まる）
    static let supportURL = ""
    /// プライバシーポリシーのページ
    static let privacyURL = ""

    /// 「1.0.0 (10000)」
    static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }

    static func link(_ address: String) -> URL? { address.isEmpty ? nil : URL(string: address) }
}
