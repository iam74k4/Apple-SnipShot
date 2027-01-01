import Foundation

/// 画面の文言。キーは日本語の原文そのもので、訳は bundle/<言語>.lproj/Localizable.strings に置く。
/// 画面に出す文は、必ずここを通す（訳の抜けは LocalizationTests が見つける）
func tr(_ key: String, _ arguments: any CVarArg...) -> String {
    let format = translationBundle.localizedString(forKey: key, value: nil, table: nil)
    return arguments.isEmpty ? format : String(format: format, locale: .current, arguments: arguments)
}

/// 訳を引く場所（見た目の確認で、英語に差し替える）
nonisolated(unsafe) var translationBundle = Bundle.main

/// 文言の言語（時刻の書き方をそろえる）
nonisolated(unsafe) var translationLocale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
