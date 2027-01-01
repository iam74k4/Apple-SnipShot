import CoreGraphics
import Foundation
@testable import SnipTuck
import Testing

/// 隠したいものを、読んだ文字から見分ける（中身はどれも架空）
@Suite struct SecretRulesTests {
    private func line(_ text: String, x: CGFloat = 20, y: CGFloat = 20, width: CGFloat? = nil) -> SecretRules.Line {
        .init(text: text, rect: CGRect(x: x, y: y, width: width ?? CGFloat(text.count) * 14, height: 20))
    }

    /// 見つけたところの文字と種類
    private func found(_ lines: [SecretRules.Line]) -> [String] {
        SecretRules.hits(in: lines).map { "\($0.kind.rawValue):" + (lines[$0.line].text as NSString).substring(with: $0.range) }
    }

    @Test(arguments: [
        ("連絡は taro.mihon@example.com まで", "email:taro.mihon@example.com"),
        ("03-0000-1234", "phone:03-0000-1234"), ("（03）0000-1234", "phone:（03）0000-1234"), ("09000005678", "phone:09000005678"),
        ("０９０－００００－５６７８", "phone:０９０－００００－５６７８"), ("+81 90-0000-5678", "phone:+81 90-0000-5678"), ("(555) 010-0199", "phone:(555) 010-0199"),
        ("4242 4242 4242 4242", "card:4242 4242 4242 4242"), ("4111111111111111", "card:4111111111111111"),
        ("192.0.2.15 から接続", "ip:192.0.2.15"), ("2001:db8::8c", "ip:2001:db8::8c"),
        ("sk_test_EXAMPLE0000000000abcd", "key:sk_test_EXAMPLE0000000000abcd"), ("API_KEY=example-0000-key", "key:example-0000-key"),
        ("パスワード: example-pass-1", "password:example-pass-1"), ("パスワードは example-0000。", "password:example-0000"),
        ("普通 0012345", "account:0012345"),
        ("東京都千代田区千代田1-1", "address:東京都千代田区千代田1-1"), ("10 Example Street, Springfield, IL 62701", "address:10 Example Street, Springfield, IL 62701"),
        ("見本 太郎 様", "name:見本 太郎"), ("田中さんに確認", "name:田中"), ("佐藤 花子", "name:佐藤 花子"), ("Dear Sarah,", "name:Sarah"),
    ]) func findsByShape(text: String, expected: String) {
        #expect(found([line(text)]) == [expected])
    }

    @Test(arguments: [
        "注文番号 503-1182934", "バージョン 10.15.7.1", "macOS 27.2.1", "Chrome/143.0.0.0", "2027/01/01 17:42", "12:34:56", "¥12,800（税込）", "お客様へのお知らせ",
        "お疲れ様でした", "皆さんへ", "1234567890123456", "仕様を確認する", "パスワード: ••••••••", "石川", "Order History", "0123456789abcdef0123456789abcdef01234567",
    ]) func leavesOrdinaryTextAlone(text: String) {
        #expect(found([line(text)]) == [])
    }

    @Test func usesTheLabelOnTheLeft() {
        let lines = [
            line("お名前", y: 20), line("青空 ひかり", x: 200, y: 20), line("口座番号", y: 60), line("0045678", x: 200, y: 60),
            line("会員番号", y: 100), line("HK-00317725", x: 200, y: 100), line("追跡番号", y: 140), line("4242 4242 4242 4242", x: 200, y: 140),
        ]
        #expect(found(lines) == ["name:青空 ひかり", "account:0045678", "id:HK-00317725"])
    }

    @Test func usesTheLabelAbove() {
        #expect(found([line("お名前", y: 20), line("青空 ひかり", y: 46), line("編集", x: 600, y: 20)]) == ["name:青空 ひかり"])
        #expect(found([line("パスワード", y: 20), line("変更", y: 46)]) == [])
    }

    @Test func usesTheHeaderOfATable() {
        let lines = [
            line("氏名", y: 20), line("部署", x: 200, y: 20), line("青空 ひかり", y: 60), line("営業部", x: 200, y: 60), line("夕凪 まこと", y: 100), line("開発部", x: 200, y: 100),
        ]
        #expect(found(lines) == ["name:青空 ひかり", "name:夕凪 まこと"])
    }

    /// 電話番号が3つの欄に分かれている
    @Test func joinsASplitPhoneNumber() {
        #expect(found([line("電話番号", y: 20), line("080", y: 50, width: 40), line("0000", x: 100, y: 50, width: 50), line("5193", x: 190, y: 50, width: 50)]) == ["phone:080", "phone:0000", "phone:5193"])
    }

    @Test func followsAnAddressOntoTheNextLine() {
        let lines = [line("住所", y: 20), line("東京都立川市楡の木町8-40-2", x: 200, y: 20), line("ミールの木 206号室", x: 200, y: 44), line("購入履歴", x: 200, y: 110)]
        #expect(found(lines) == ["address:東京都立川市楡の木町8-40-2", "address:ミールの木 206号室"])
    }

    /// 1か所で分かった名前は、ほかの所でも隠す
    @Test func hidesTheSameNameElsewhere() {
        #expect(found([line("お名前 青空 ひかり"), line("青空ひかりが承認", y: 60), line("青空の画面", y: 100)]) == ["name:青空 ひかり", "name:青空ひかり", "name:青空"])
        #expect(found([line("Mio Example", y: 20), line("mio.example@example.com", y: 60)]) == ["name:Mio Example", "email:mio.example@example.com"])
    }

    /// 全角を半角にしても、文字の場所がずれない
    @Test func normalizingKeepsTheLength() {
        for text in ["０９０ー１２３４", "（〒１００‐０００１）", "ラーメン ＠example．com"] { #expect(SecretRules.normalized(text).utf16.count == text.utf16.count) }
        #expect(SecretRules.normalized("０９０ー１２３４") == "090-1234")
        #expect(SecretRules.normalized("ラーメン") == "ラーメン")
    }

    @Test func splitsALineIntoWordsToPick() {
        func words(_ text: String) -> [String] { SecretRules.words(in: text).map { (text as NSString).substring(with: $0) } }
        #expect(words("担当は田中さん") == ["担当", "は", "田中", "さん"])
        #expect(words("場所は千代田1-1です") == ["場所", "は", "千代田1-1", "です"])
        #expect(words("見本 taro@example.com") == ["見本", "taro@example.com"])
    }
}

/// 塗る所を選ぶ
@Suite struct MaskEditTests {
    private let words = [
        SecretReader.Word(rect: CGRect(x: 10, y: 10, width: 40, height: 20), line: 0), .init(rect: CGRect(x: 60, y: 10, width: 40, height: 20), line: 0),
        .init(rect: CGRect(x: 10, y: 50, width: 40, height: 20), line: 1),
    ]

    private func edit(marks: [CGRect] = []) -> MaskEdit { MaskEdit(size: CGSize(width: 400, height: 300), words: words, marks: marks) }

    private func stroke(_ edit: inout MaskEdit, _ points: CGPoint...) {
        edit.press(at: points[0])
        for point in points.dropFirst() { edit.drag(to: point, slack: 4) }
        edit.release(slack: 4)
    }

    @Test func clickingAWordPaintsItAndClickingAgainRemovesIt() {
        var edit = edit()
        stroke(&edit, CGPoint(x: 20, y: 20))
        #expect(edit.marks == [words[0].rect])
        stroke(&edit, CGPoint(x: 20, y: 20))
        #expect(edit.marks == [])
        stroke(&edit, CGPoint(x: 300, y: 200))
        #expect(edit.marks == [])
    }

    /// 速くなぞっても、間の単語が抜けない
    @Test func sweepingJoinsTheWordsOnALine() {
        var edit = edit()
        stroke(&edit, CGPoint(x: 12, y: 20), CGPoint(x: 98, y: 20))
        #expect(edit.marks == [CGRect(x: 10, y: 10, width: 90, height: 20)])
    }

    @Test func sweepingAcrossFromTheMarginPaintsText() {
        var edit = edit()
        stroke(&edit, CGPoint(x: 2, y: 22), CGPoint(x: 120, y: 20))
        #expect(edit.marks == [CGRect(x: 10, y: 10, width: 90, height: 20)])
    }

    @Test func draggingOverAPictureDrawsABoxInsideTheImage() {
        var edit = edit()
        stroke(&edit, CGPoint(x: 300, y: 200), CGPoint(x: 500, y: 290))
        #expect(edit.marks == [CGRect(x: 300, y: 200, width: 100, height: 90)])
        // 手がぶれただけの小さい四角は塗らない
        stroke(&edit, CGPoint(x: 200, y: 150), CGPoint(x: 205, y: 153))
        #expect(edit.marks.count == 1)
    }

    @Test func undoAndRedo() {
        var edit = edit(marks: [words[2].rect])
        #expect(!edit.canUndo)
        stroke(&edit, CGPoint(x: 20, y: 20))
        stroke(&edit, CGPoint(x: 20, y: 60))
        #expect(edit.marks == [words[0].rect])
        edit.undo()
        #expect(edit.marks == [words[2].rect, words[0].rect])
        edit.undo()
        #expect(edit.marks == [words[2].rect] && !edit.canUndo)
        edit.redo()
        #expect(edit.marks.count == 2 && edit.canRedo)
        // 塗り直したら、やり直しは消える
        stroke(&edit, CGPoint(x: 80, y: 20))
        #expect(!edit.canRedo)
    }

    @Test func outlinesOnlyWordsThatAreNotPainted() {
        let edit = edit(marks: [words[0].rect])
        #expect(edit.word(at: CGPoint(x: 20, y: 20)) == nil)
        #expect(edit.word(at: CGPoint(x: 70, y: 20)) == words[1].rect)
    }
}
