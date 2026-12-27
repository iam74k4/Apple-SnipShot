import Foundation

/// アプリの版と、公開しているページの場所
enum AppInfo {
    /// 使い方と問い合わせのページ
    static let supportURL = "https://opusmeum.dev/apps/item/sniptuck/support"
    /// プライバシーポリシーのページ
    static let privacyURL = "https://opusmeum.dev/apps/item/sniptuck/privacy"

    /// 「1.0.0 (10000)」
    static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }

    /// 画面と同じ言語のページ（そのままだと日本語）
    static func link(_ address: String, locale: Locale = translationLocale) -> URL? {
        URL(string: locale.language.languageCode == .japanese ? address : address + "?lang=en")
    }
}
