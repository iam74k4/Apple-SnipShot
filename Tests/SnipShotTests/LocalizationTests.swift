import Foundation
@testable import SnipShot
import Testing

/// 画面の文言（tr("…")）と英語の訳がそろっているか
@Suite struct LocalizationTests {
    private static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func keysInSource() throws -> Set<String> {
        let folder = Self.root.appending(path: "Sources/SnipShot")
        var keys: Set<String> = []
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            for match in source.matches(of: #/\btr\("((?:[^"\\]|\\.)*)"/#) { keys.insert(String(match.1)) }
        }
        return keys
    }

    private func english() throws -> [String: String] {
        let data = try Data(contentsOf: Self.root.appending(path: "bundle/en.lproj/Localizable.strings"))
        return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String])
    }

    @Test func everyStringHasAnEnglishTranslationAndNoneIsLeftOver() throws {
        let keys = try keysInSource()
        let english = try english()
        #expect(keys.count > 40)
        #expect(keys.subtracting(english.keys).sorted() == [])
        #expect(Set(english.keys).subtracting(keys).sorted() == [])
    }

    @Test func placeholdersMatch() throws {
        for (key, value) in try english() {
            #expect(key.matches(of: #/%(?:lld|@)/#).map { String($0.0) } == value.matches(of: #/%(?:lld|@)/#).map { String($0.0) }, "\(key)")
        }
    }

    /// アプリから開くページも、画面と同じ言語にする
    @Test(arguments: [AppInfo.supportURL, AppInfo.privacyURL]) func pagesOpenInTheSameLanguage(_ address: String) throws {
        #expect(AppInfo.link(address, locale: Locale(identifier: "ja"))?.absoluteString == address)
        #expect(AppInfo.link(address, locale: Locale(identifier: "ja_JP"))?.absoluteString == address)
        #expect(AppInfo.link(address, locale: Locale(identifier: "en"))?.absoluteString == address + "?lang=en")
        #expect(address.hasPrefix("https://"))
    }

    /// 画面に出す日本語が、tr を通らずに書かれていないか
    /// （隠したいものを見分けるための言葉は、画面に出ない）
    @Test func noJapaneseIsShownWithoutTranslation() throws {
        let folder = Self.root.appending(path: "Sources/SnipShot")
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where file.pathExtension == "swift" && !["SecretRules.swift", "SecretWords.swift"].contains(file.lastPathComponent) {
            for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
                let code = line.replacing(#/\/\/.*$/#, with: "").replacing(#/\btr\("(?:[^"\\]|\\.)*"/#, with: "")
                // ファイル名の目印と、開発用の記録は、画面に出ない
                let isHidden = code.contains("namePrefixes") || code.contains("Log.")
                #expect(isHidden || code.firstMatch(of: #/"[^"]*[\p{Hiragana}\p{Katakana}\p{Han}][^"]*"/#) == nil, "\(file.lastPathComponent): \(line)")
            }
        }
    }
}
