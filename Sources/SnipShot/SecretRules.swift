import CoreGraphics
import Foundation

/// 送る前に隠したいものの種類
enum SecretKind: String, CaseIterable, Codable, Sendable {
    case name, address, email, phone, card, account, key, password, ip, id, birthday
}

/// 画像から読んだ文字から、隠したいものを探す決まり。文字と場所だけを見る（画像は見ない）
enum SecretRules {
    /// 読んだ1行（横に離れた文字は、別の行になる）。rect は左上が原点
    struct Line: Equatable, Sendable {
        var text: String
        var rect: CGRect
    }

    /// 見つけたもの。range は UTF-16 で数えた場所
    struct Hit: Equatable, Sendable {
        var line: Int
        var range: NSRange
        var kind: SecretKind
    }

    static func hits(in lines: [Line]) -> [Hit] {
        let texts = lines.map { normalized($0.text) }
        let labels = texts.map(label)
        var hits: [Hit] = []
        for (index, text) in texts.enumerated() {
            let shaped = patterns(in: text).map { Hit(line: index, range: $0.range, kind: $0.kind) }
            hits += shaped
            if shaped.contains(where: { $0.kind == .address && NSMaxRange($0.range) >= text.utf16.count - 1 }) {
                hits += more(below: index, in: lines, texts: texts, labels: labels).filter { matches(building, texts[$0.line]) }
            }
            guard let label = labels[index], let kind = label.kind else { continue }
            if label.length < text.utf16.count {
                let rest = trimmed(NSRange(location: label.length, length: text.utf16.count - label.length), in: text)
                if accepts((text as NSString).substring(with: rest), as: kind) { hits.append(Hit(line: index, range: rest, kind: kind)) }
                if kind == .address { hits += more(below: index, in: lines, texts: texts, labels: labels) }
            } else {
                // 3つの欄に分かれた電話番号は、1つずつでは短い
                if kind == .phone { hits += splitPhone(of: index, in: lines, texts: texts) }
                for value in values(of: index, kind: kind, in: lines, texts: texts, labels: labels) where accepts(texts[value], as: kind) {
                    let whole = trimmed(NSRange(location: 0, length: texts[value].utf16.count), in: texts[value])
                    hits.append(Hit(line: value, range: whole, kind: kind))
                    if kind == .address { hits += more(below: value, in: lines, texts: texts, labels: labels) }
                }
            }
        }
        hits += repeats(of: merged(hits), in: texts)
        // 注文番号やバージョンは、電話・カード番号・IP と形が同じことがある
        var plain = Set(labels.indices.filter { labels[$0]?.isReference == true })
        for index in plain where labels[index]!.length >= texts[index].utf16.count { plain.formUnion(values(of: index, kind: nil, in: lines, texts: texts, labels: labels)) }
        hits.removeAll { plain.contains($0.line) && [.phone, .card, .ip, .key].contains($0.kind) }
        return merged(hits)
    }

    /// 1か所で分かった名前や番号を、ほかの所でも隠す。名前は、名字や名だけで出てくることも多い。
    /// メールアドレスに入っている名前も、英語の名前として探す
    private static func repeats(of hits: [Hit], in texts: [String]) -> [Hit] {
        var wanted: [(pattern: String, kind: SecretKind)] = []
        for hit in hits {
            let text = (texts[hit.line] as NSString).substring(with: hit.range)
            let quoted = NSRegularExpression.escapedPattern(for: text)
            switch hit.kind {
            case .name where text.contains(where: \.isASCII) && !text.contains(where: { $0.isLetter && !$0.isASCII }):
                for word in text.split(whereSeparator: { !$0.isLetter && !"'’-".contains($0) }) where word.count >= 3 { wanted.append(("(?<![\\w@.-])\(NSRegularExpression.escapedPattern(for: String(word)))(?![\\w@])", .name)) }
            case .name:
                // 読んだときに、名字と名の間の空きは、あったり無かったりする
                let parts = text.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
                if text.count >= 2 { wanted.append(("(?<![\(kanji)])" + parts.joined(separator: " ?"), .name)) }
                let family = parts.count > 1 ? parts[0] : leading.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)).map { (text as NSString).substring(with: $0.range) }
                if let family, family.count >= 2 { wanted.append(("(?<![\(kanji)])\(family)(?![県市区町村駅])", .name)) }
            case .email:
                let local = text.prefix { $0 != "@" }.lowercased()
                wanted += pairs(in: texts).filter { pair in pair.split(separator: " ").contains { $0.count >= 3 && local.contains($0.lowercased()) } }.map { (NSRegularExpression.escapedPattern(for: $0), .name) }
            case .id, .account, .password, .key, .phone: if text.count >= 5 { wanted.append(("(?<![\\w-])\(quoted)(?![\\w-])", hit.kind)) }
            default: break
            }
        }
        var seen: Set<String> = []
        return wanted.filter { seen.insert($0.pattern).inserted }.flatMap { item -> [Hit] in
            guard let regex = try? NSRegularExpression(pattern: item.pattern) else { return [] }
            return texts.enumerated().flatMap { line, text in
                regex.matches(in: text, range: NSRange(location: 0, length: text.utf16.count)).map { Hit(line: line, range: $0.range, kind: item.kind) }
            }
        }
    }

    private static let leading = regex("^\(SecretWords.surnames)")
    private static let pair = regex("(?<![\\w@.-])[A-Z][a-z'’-]+ (?:[A-Z]['’])?[A-Z][a-zA-Z-]+(?![\\w@])")

    /// 頭が大文字の、2つ続きの単語
    private static func pairs(in texts: [String]) -> Set<String> {
        Set(texts.flatMap { text in pair.matches(in: text, range: NSRange(location: 0, length: text.utf16.count)).map { (text as NSString).substring(with: $0.range) } })
    }

    /// 重なったものを1つにする（広いほうの種類を残す）
    private static func merged(_ hits: [Hit]) -> [Hit] {
        var result: [Hit] = []
        for hit in hits.sorted(by: { ($0.line, $0.range.location, -$0.range.length) < ($1.line, $1.range.location, -$1.range.length) }) {
            if let last = result.last, last.line == hit.line, hit.range.location <= NSMaxRange(last.range) {
                let union = NSUnionRange(last.range, hit.range)
                result[result.count - 1] = Hit(line: hit.line, range: union, kind: hit.range.length > last.range.length ? hit.kind : last.kind)
            } else {
                result.append(hit)
            }
        }
        return result
    }

    // MARK: - 文字をそろえる

    /// 全角の数字と記号を半角にする。文字の数は変えない（場所がずれないように）
    static func normalized(_ text: String) -> String {
        var units = Array(text.utf16)
        for (index, unit) in units.enumerated() {
            switch unit {
            case 0xFF01...0xFF5E: units[index] = unit - 0xFEE0
            case 0x3000, 0x00A0: units[index] = 0x20
            case 0x2010...0x2015, 0x2212: units[index] = 0x2D
            // 長音は、数字に挟まれたときだけ、区切りの線とみなす
            case 0x30FC where isDigit(units, index - 1) && index + 1 < units.count && (isDigit(units, index + 1) || (0xFF10...0xFF19).contains(units[index + 1])): units[index] = 0x2D
            default: break
            }
        }
        return String(decoding: units, as: UTF16.self)
    }

    private static func isDigit(_ units: [UInt16], _ index: Int) -> Bool { units.indices.contains(index) && (0x30...0x39).contains(units[index]) }

    private static func trimmed(_ range: NSRange, in text: String) -> NSRange {
        let units = Array(text.utf16)
        var (from, to) = (range.location, NSMaxRange(range))
        while from < to, units[from] == 0x20 { from += 1 }
        while to > from, units[to - 1] == 0x20 { to -= 1 }
        return NSRange(location: from, length: to - from)
    }

    /// 押して塗る単位。漢字・カタカナ・ひらがなの続きで切り、番地は地名とつなげる
    static func words(in text: String) -> [NSRange] {
        let text = normalized(text)
        return word.matches(in: text, range: NSRange(location: 0, length: text.utf16.count)).map(\.range)
    }

    private static let word = regex("[\(kanji)ァ-ヶー]+\\d+(?:-\\d+)+|[A-Za-z0-9][A-Za-z0-9@._%+\\-:/]*|[\(kanji)]+|[ァ-ヶー]+|[ぁ-んー]+|[^\\s]")

    // MARK: - 形で分かるもの

    private struct Pattern {
        let kind: SecretKind
        let regex: NSRegularExpression
        /// 隠すところ（かっこの番号。0 は全部）
        var group = 0
        var check: (String) -> Bool = { _ in true }
    }

    private static func regex(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    private static let kanji = "一-龠々ヶ"
    private static let kana = "ぁ-んァ-ヶー"
    /// 番地。「1-2-3」「1丁目2番3号」
    private static let block = "\\d{1,4}(?: ?(?:丁目|番地?|号|-|の) ?\\d{0,4}){0,4}(?:号室|号|階|F)?"
    private static let places = regex("^\(SecretWords.places)$")
    /// 人ではない「○○様」
    private static let notNames = regex("疲れ|つかれ|世話|苦労|^(?:お?客|お客|皆|みな|各|貴|仕|模|同|多|異|神|王|奥|有|外|一|お得意|ご担当者?|担当者?|代表者?|関係者|利用者|会員|ご家族|お子|お母|お父|お姉|お兄|お嬢|娘|たく|ご本人|契約者|ユーザー)$")

    private static let all: [Pattern] = [
        Pattern(kind: .email, regex: regex("[A-Za-z0-9._%+\\-]+ ?@ ?[A-Za-z0-9\\-]+(?: ?\\. ?[A-Za-z0-9\\-]+)*\\. ?[A-Za-z]{2,}")),
        // カード番号。区切りがあれば形で、無ければ検算で見分ける
        Pattern(kind: .card, regex: regex("(?<![\\d-])\\d{4}([ -])\\d{4}\\1\\d{4}\\1\\d{4}(?![\\d-])")),
        Pattern(kind: .card, regex: regex("(?<![\\d-])3\\d{3}[ -]\\d{6}[ -]\\d{5}(?![\\d-])")),
        Pattern(kind: .card, regex: regex("(?<![\\d-])\\d{14,16}(?![\\d-])"), check: passesLuhn),
        Pattern(kind: .account, regex: regex("(?:普通|当座|貯蓄)(?:預金|口座)? ?(\\d{6,8})(?!\\d)"), group: 1),
        Pattern(kind: .account, regex: regex("(?:checking|savings|account|acct)\\.?(?: no\\.?| number| #)? ?:? ?(\\d{8,17})(?!\\d)", .caseInsensitive), group: 1),
        Pattern(kind: .phone, regex: regex("(?<![\\d-])\\+81[ -]?(?:\\(0\\))?[ -]?\\d{1,4}[ -]?\\d{1,4}[ -]?\\d{3,4}(?![\\d-])")),
        Pattern(kind: .phone, regex: regex("(?<![\\d-])(?:\\(0\\d{1,4}\\) ?|0\\d{1,4}[ -]|0\\d{1,4} ?\\()\\d{1,4}(?:[ -]|\\) ?)\\d{3,4}(?![\\d-])"), check: { (10...11).contains(digits($0).count) }),
        Pattern(kind: .phone, regex: regex("(?<![A-Za-z0-9-])0(?:[5789]0\\d{8}|[1-9]\\d{8})(?![A-Za-z0-9-])")),
        Pattern(kind: .phone, regex: regex("(?<![\\d-])\\+\\d{1,3}(?:[ .-]?\\(?\\d{1,4}\\)?){2,5}(?![\\d-])"), check: { (9...15).contains(digits($0).count) }),
        Pattern(kind: .phone, regex: regex("(?<![\\d-])(?:\\(\\d{3}\\) ?|\\d{3}[ .-])\\d{3}[ .-]\\d{4}(?![\\d-])")),
        // 版の番号は外す
        Pattern(kind: .ip, regex: regex("(?<![\\d.]|[a-z]/|version\" ?: ?\"|(?:version|ver\\.?|build|macOS|iOS|バージョン|リリース|release|版) ?|\\bv)(?:\\d{1,3}\\.){3}\\d{1,3}(?![\\d.])", .caseInsensitive), check: { $0.split(separator: ".").allSatisfy { (Int($0) ?? 999) < 256 } }),
        Pattern(kind: .ip, regex: regex("(?<![\\w:])(?:[0-9a-f]{1,4}:){2,7}(?::?[0-9a-f]{1,4}){1,6}(?![\\w:])", .caseInsensitive), check: isIPv6),
        Pattern(kind: .ip, regex: regex("(?<![\\w:])(?:[0-9a-f]{2}:){5}[0-9a-f]{2}(?![\\w:])", .caseInsensitive)),
        // 鍵。決まった頭で始まるもの、名前の後ろに書いてあるもの、長くて不規則なもの
        Pattern(kind: .key, regex: regex("(?<![A-Za-z0-9])(?:[sprk]k|whsec|gh[pos]|github[_ ]pat|glpat|xox[abp]|npm)[_ -](?:(?:test|live|proj|ant)[_ -])?[\\w-]{8,}(?:[_-][\\w-]{8,})*", .caseInsensitive), check: { $0.contains(where: \.isNumber) }),
        Pattern(kind: .key, regex: regex("(?<![A-Za-z0-9])(?:AKIA|ASIA)[0-9A-Z]{12,}|(?<![A-Za-z0-9])AIza[\\w-]{20,}|eyJ[\\w-]{8,}(?:\\.[\\w-]*)*")),
        Pattern(kind: .key, regex: regex("(?:api[_ -]?key|access[_ -]?key(?:[_ -]?id)?|secret(?:[_ -]?(?:access[_ -]?)?key)?|token|bearer)[\"']?(?: ?[:=] ?| (?=\\S*\\d))[\"']?([^\\s\"',;]{6,})", .caseInsensitive), group: 1),
        Pattern(kind: .key, regex: regex("(?<![\\w/.-])[A-Za-z0-9_-]{24,}(?![\\w/.-])"), check: isRandom),
        Pattern(kind: .password, regex: regex("(?:パスワード|暗証番号|passw(?:or)?d|pwd|passcode|PIN)[\"']?(?:は|が)? ?[:=] ?[\"']?([^\\s\"',;、。]{3,})", .caseInsensitive), group: 1, check: { !isHidden($0) }),
        Pattern(kind: .password, regex: regex("(?:パスワード|暗証番号|合言葉)は ?([!-~]{3,})"), group: 1),
        Pattern(kind: .password, regex: regex("://([^\\s:/@]+:[^\\s/@]+)@"), group: 1),
        Pattern(kind: .address, regex: regex("〒 ?\\d{3} ?-? ?\\d{4}")),
        Pattern(kind: .address, regex: regex("(?<![\\d-])\\d{3}-\\d{4}(?= *\(SecretWords.prefectures))")),
        Pattern(kind: .address, regex: regex("^[ •・]*(\(SecretWords.prefectures)[\(kanji)\(kana)]{1,8}[市区町村])$"), group: 1),
        Pattern(kind: .address, regex: regex("\(SecretWords.prefectures) ?[\(kanji)\(kana)]{1,8}?[市区町村郡][\(kanji)\(kana) ]{0,16}\(block)(?: ?[^、。,()\\s]{1,20}(?: ?\\d{1,4}(?:号室|号|階|F)?)?$)?")),
        Pattern(kind: .address, regex: regex("(?:[\(kanji)]{1,5}[市郡])?[\(kanji)]{1,4}[市区町村][\(kanji)\(kana)]{1,12} ?\(block)(?: ?[^、。,()\\s]{1,20}(?: ?\\d{1,4}(?:号室|号|階|F)?)?$)?"), check: { $0.range(of: "\\d(?:丁目|番|-)", options: .regularExpression) != nil }),
        Pattern(kind: .address, regex: regex("(?<![\\w-])\\d{1,5} (?:[NSEW]\\.? )?(?:[A-Z][\\w'.]+ ){1,4}\(SecretWords.street)\\b\\.?(?:,? (?:Apt|Apartment|Suite|Ste|Unit|Floor|#)\\.? ?[\\w-]+)?(?:,? [A-Z][A-Za-z .]+,? [A-Z]{2} \\d{5}(?:-\\d{4})?)?")),
        Pattern(kind: .address, regex: regex("(?<![\\w-])\\d{1,5}[A-Za-z]? [A-Z][\\w' ]{2,30},(?: ?[\\w' ]{2,24},){0,3} ?(?:[A-Z][A-Za-z]+ ){1,2}[A-Z]{1,2}\\d{1,2}[A-Z]? [0-9O][A-Z]{2}\\b")),
        Pattern(kind: .address, regex: regex("(?<![\\w])[A-Z][a-z]+(?: [A-Z][a-z]+){0,2},? [A-Z]{2} \\d{5}(?:-\\d{4})?(?!\\d)")),
        // 名前。敬称や役職が付いたもの、名字で始まるもの、英語の名で始まるもの
        Pattern(kind: .name, regex: regex("([\(kanji)]{1,4}(?: ?[\(kanji)\(kana)]{1,5})?|[ァ-ヶー]{2,8} ?[ァ-ヶー]{2,8}) ?(?:様|殿)(?![\(kanji)])"), group: 1, check: isPerson),
        Pattern(kind: .name, regex: regex("((?<![\(kanji)])[\(kanji)]{1,4}(?: [\(kanji)]{1,3})?|\(SecretWords.surnames)[\(kanji)]{0,3}|(?<![ァ-ヶー])[ァ-ヶー]{2,6}) ?(?:さん|さま|氏|くん|ちゃん)(?![\(kanji)])"), group: 1, check: isPerson),
        Pattern(kind: .name, regex: regex("\(SecretWords.surnames)(?= ?(?:先生|先輩|教授|課長|部長|係長|次長|主任|社長|店長|室長|です|と申します))")),
        Pattern(kind: .name, regex: regex("^[ •・@●○]*(\(SecretWords.surnames)(?: [\(kanji)\(kana)]{1,5}|[\(kanji)]{1,3}(?<![県市区町村駅店屋橋川港線社部課様館園校寺])|[\(kana)]{2,4}))(?=$|[ (<\\d/,、])"), group: 1),
        Pattern(kind: .name, regex: regex("^[ •・@●○]*(\(SecretWords.surnames)[\(kanji)]{1,3} ?[ァ-ヶー]{2,7} ?[ァ-ヶー]{2,7})$"), group: 1),
        Pattern(kind: .name, regex: regex("(?:担当|更新|承認|申請|作成|登録|依頼)者 ?(\(SecretWords.surnames)[\(kanji)]{0,3})"), group: 1),
        Pattern(kind: .name, regex: regex("^\(SecretWords.surnames)$"), check: { !matches(places, $0) }),
        Pattern(kind: .name, regex: regex("(?:担当者?|氏名|名前|名義人?|宛名|差出人|受取人)(?:\\([^)]*\\))? ?: ?([\(kanji)]{1,5}(?: [\(kanji)\(kana)]{1,5})?|[ァ-ヶー]{2,8}(?: [ァ-ヶー]{2,8})?)"), group: 1),
        Pattern(kind: .name, regex: regex("\\b(?:Dear|Hi|Hello|Hey|Thanks|Mr\\.?|Mrs\\.?|Ms\\.?|Dr\\.?),? ([A-Z][a-z'’-]+(?: [A-Z][a-z'’-]+)?)\\b"), group: 1, check: { !["All", "Team", "There", "Everyone", "Sir", "Customer", "Madam", "Again"].contains($0) }),
        Pattern(kind: .name, regex: regex("(?<![\\w@.-])\(SecretWords.givenNames)(?: [A-Z]\\.?)? (?:[A-Z]['’])?[A-Z][a-zA-Z-]+(?![\\w@])")),
        Pattern(kind: .name, regex: regex("(?<![\\w@.-])[A-Z][a-zA-Z'’-]+, \(SecretWords.givenNames)(?![\\w@])")),
    ]

    private static func patterns(in text: String) -> [(range: NSRange, kind: SecretKind)] {
        let whole = NSRange(location: 0, length: text.utf16.count)
        return all.flatMap { pattern in
            pattern.regex.matches(in: text, range: whole).compactMap { match in
                let range = match.range(at: pattern.group)
                guard range.location != NSNotFound, range.length > 0, pattern.check((text as NSString).substring(with: range)) else { return nil }
                return (range, pattern.kind)
            }
        }
    }

    private static func digits(_ text: String) -> [Int] { text.compactMap { $0.isASCII ? $0.wholeNumberValue : nil } }

    private static func passesLuhn(_ text: String) -> Bool {
        let sum = digits(text).reversed().enumerated().reduce(0) { sum, digit in
            let value = digit.offset % 2 == 1 ? digit.element * 2 : digit.element
            return sum + (value > 9 ? value - 9 : value)
        }
        return sum > 0 && sum % 10 == 0
    }

    /// 時刻（12:34:56）ではなく、IPv6 の番号か
    private static func isIPv6(_ text: String) -> Bool { text.contains("::") || text.filter { $0 == ":" }.count >= 5 }

    /// 大文字・小文字・数字が混ざった、長い文字（単語をつないだ名前や、コミットの番号ではない）
    private static func isRandom(_ text: String) -> Bool {
        let digits = text.filter(\.isNumber).count
        return text.contains(where: \.isUppercase) && text.contains(where: \.isLowercase) && digits >= 4
    }

    private static func isPerson(_ text: String) -> Bool { !matches(notNames, text) }

    /// 「••••」のように、もう隠してある
    private static func isHidden(_ text: String) -> Bool { text.allSatisfy { "•●*＊・.… ".contains($0) } }

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) != nil
    }

    // MARK: - 見出しから分かるもの

    private struct Label {
        /// 隠したいものの見出しでなければ nil
        var kind: SecretKind?
        /// 番号や版の見出し。値が電話や IP に見えても、隠さない
        var isReference = false
        /// 見出しの長さ（後ろの「:」と空きも含む）
        var length: Int
    }

    private static let labels: [(SecretKind?, NSRegularExpression)] = [
        (.ip, "(?:(?:許可する|接続元|送信元)? ?IP ?(?:アドレス)?|(?:client |source |remote )?IP(?: address)?)"),
        (.email, "(?:(?:ご)?(?:登録|連絡先)?(?:の)?メール(?:アドレス)?|(?:contact |work |your )?e-?mail(?: address)?)"),
        (.birthday, "(?:生年月日|誕生日|date of birth|birth ?date|birthday|DOB)"),
        (.id, "(?:(?:会員|社員|お客様|顧客|患者|学籍|利用者|個人|被保険者|基礎年金|年金|雇用保険(?:被保険者)?|健康保険|保険証|免許証|旅券|パスポート|職員)(?:番号|ID|コード)|雇用保険|マイナンバー|(?:member|employee|customer|patient|passport|student|driver'?s licen[cs]e)(?:ship)? ?(?:id|no\\.?|number|#)|SSN|social security(?: number)?)"),
        (.key, "(?:(?:API|アクセス|シークレット|ライセンス|秘密) ?(?:キー|トークン|鍵)|(?:公開|本番|テスト)?(?:トークン|シークレット)|(?:API|access|secret|private|license|publishable|signing)[ _-]?(?:access[ _-]?)?(?:key|token|secret)(?:[ _-]id)?|(?:client|webhook|signing)[ _-]?secret|secret|token)"),
        (.password, "(?:(?:仮|初期|現在の|新しい|ログイン|Wi-?Fi ?(?:の)?)?パスワード|暗証番号|(?:認証|確認|ワンタイム)(?:コード|番号|パスワード)|(?:temporary |current |new |wi-?fi )?(?:password|passcode)|PIN(?: code)?|(?:verification|security|access|door) code)"),
        (.account, "(?:(?:振込先|お?振込|引落)?口座(?:番号)?|(?:bank )?account (?:number|no\\.?|#)|IBAN|routing(?: number| no\\.?)?|sort code)"),
        (.card, "(?:(?:クレジット)?カード(?:番号)?|(?:credit )?card(?: number| no\\.?)?)"),
        (.address, "(?:郵便番号|都道府県|市区町村(?:・番地)?|(?:町名)?・?番地|建物名?(?:[・•]?部屋番号)?|マンション名?[^ ]{0,8}|post(?:al)? ?code|zip(?: code)?|city|apartment)"),
        (.phone, "(?:(?:ご)?(?:自宅|携帯|緊急|日中の?)?(?:の)?(?:電話|連絡先|携帯)(?:番号|電話)*|TEL|(?:home |work |mobile |cell |contact )?(?:phone|mobile|telephone|tel|cell)(?: number| no\\.?)?)"),
        (.address, "(?:(?:ご|お)?(?:自宅|現|請求先|配送先|お?届け先|送付先|勤務先)?(?:の)?(?:ご)?住所|(?:お)?届け先|配送先|送付先|請求先|(?:shipping|billing|home|street|mailing|delivery|current)? ?address(?: line)? ?\\d?|(?:ship|bill|deliver|sold)(?:ping|ed)? to)"),
        (.name, "(?:(?:お|ご)?(?:客様|届け先|予約者|契約者|注文者|宿泊者|応募者|申込者|担当者?|顧客|会員|患者|受取人|依頼人|請求先|口座|代表者|利用者|参加者)?(?:の)?(?:お|ご)?(?:名前|氏名|芳名|名義(?:人)?)(?: ?\\(?(?:カナ|フリガナ|ローマ字)\\)?)?|振込依頼人名?|name on card|(?:お客様|予約者|契約者|担当者|顧客|会員|応募者|受取人|依頼人)名|(?:お?客様|ご?予約者|ご?契約者|ご?注文者|応募者|申込者|受取人|依頼人|担当者?|宛名|宛先|参加者|差出人|送信者)|姓|名|セイ|メイ|フリガナ|ふりがな|カナ|(?:full |first |last |your |customer |account |card ?holder'?s? |guest |recipient |contact |display |legal |patient |employee )?(?:name|surname)|recipient|customer|assignee|assigned to|passenger|guest|attendees?|card ?holder|account holder|attn|(?:from|to|cc)(?= *:))"),
        // 隠さなくてよい見出し。隣の見出しを値と取り違えないために持つ
        (nil, "(?:(?:ご)?(?:注文|受付|予約|追跡|伝票|請求書?|管理|問い?合わせ|型|商品|製造|整理|支店|店舗|部屋)(?:番号|No\\.?|ID|コード)|[\(kanji)\(kana)]{0,6}(?:日時?|日付|時刻|時間|期限|期間|予定|金額|合計|小計|税|料金|数量|個数|単価|状態|状況|クーポン(?:コード)?|ステータス|種別|種類|部署|所属|役職|職種|権限|件名|備考|メモ|内容|詳細|品名|商品名?|会社名?|店舗名?|ファイル名|プラン|方法|区分|銀行名?|支店名?|バージョン|サイズ|人数|操作|ログイン)|(?:order|invoice|tracking|booking|reference|ticket|case|confirmation|room)(?: (?:id|no\\.?|number|#|date|total))?|date|time|status|amount|total|subtotal|tax|qty|quantity|price|item|description|product|company|department|team|role|title|position|subject|notes?|plan|version|type|action|last (?:login|active|seen)|created|updated|due(?: date)?|method|size|key|scope|value|summary|promo(?: code)?|shipping|cvc|cvv)"),
    ].map { ($0.0, regex("^[ ■●◆▼*※・]*(?:\($0.1))(?: ?\\([^)]*\\))?(?: ?(?:必須|任意|required|optional|\\*))?(?: *[:|] *| +|$)", .caseInsensitive)) }

    private static let references = regex("番号|No\\.?|ID|コード|バージョン|日時?|日付|時刻|金額|合計|version|number|date|total|amount|order|invoice|tracking|booking|reference|ticket", .caseInsensitive)

    /// 行の頭にある見出し
    private static func label(_ text: String) -> Label? {
        let whole = NSRange(location: 0, length: text.utf16.count)
        for (kind, regex) in labels {
            guard let match = regex.firstMatch(in: text, range: whole) else { continue }
            return Label(kind: kind, isReference: kind == nil && matches(references, text), length: match.range.length)
        }
        return nil
    }

    private static let notValues = regex("^(?:編集|変更|変更する|確認|表示|表示する|再表示|コピー|削除|未設定|未登録|未入力|なし|追加|再発行|再生成|必須|任意|設定済み?|edit|change|copy|show|hide|reveal|regenerate|rotate|revoke|none|n/?a|not set|add|optional|required|-+|—)$", .caseInsensitive)

    /// 見出しの値として、ありそうな形か（見出しの隣のボタンや、ほかの見出しを隠さない）
    private static func accepts(_ text: String, as kind: SecretKind) -> Bool {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !isHidden(text), !matches(notValues, text) else { return false }
        let count = digits(text).count
        switch kind {
        case .email: return text.contains("@")
        case .phone: return count >= 6
        case .card: return count >= 12
        case .account, .birthday: return count >= 4
        case .ip: return count >= 4 && text.contains(where: { ".:".contains($0) })
        case .id: return count >= 3 && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "- ".contains($0)) }
        case .key: return text.count >= 6 && text.allSatisfy(\.isASCII)
        case .password: return text.count >= 3 && text.allSatisfy { $0.isASCII && $0 != " " } && (count > 0 || text.count >= 6)
        case .address: return count >= 1 || text.range(of: "[都道府県市区町村]", options: .regularExpression) != nil
        case .name: return text.count <= 32 && count <= 2 && !"。、!?".contains(where: text.contains)
        }
    }

    /// 1行が名前だけに見える
    private static let nameLike = regex("^(?:\(SecretWords.surnames)[\(kanji)\(kana) ]{0,6}|[\(kanji)]{1,4} [\(kanji)\(kana)]{1,5}|[ァ-ヶー]{2,8} [ァ-ヶー]{2,8}|[ァ-ヶー]{4,14}|[A-Z][a-z'’-]+(?: [A-Z]\\.?)?(?: [A-Z][a-z'’-]+){1,2})(?: ?(?:様|さん))?$")

    private static let placeLike = regex("\(SecretWords.prefectures)|[市区町村][^ ]*\\d|\\b\(SecretWords.street)\\b|^\\d{3}-?\\d{4}$")

    /// 見出しだけの行の、値がある行。右隣にあれば右、表の列か、見出しが上にある欄なら下
    private static func values(of index: Int, kind: SecretKind?, in lines: [Line], texts: [String], labels: [Label?]) -> [Int] {
        let own = lines[index].rect
        let isLabel = { (other: Int) in labels[other].map { $0.length >= texts[other].utf16.count } ?? false }
        let right = lines.indices
            .filter { $0 != index && lines[$0].rect.minX >= own.maxX - own.height * 0.5 && sharesRow(lines[$0].rect, own) }
            .min { lines[$0].rect.minX < lines[$1].rect.minX }
        var column: [Int] = []
        var last = own
        for other in lines.indices.filter({ $0 != index && lines[$0].rect.minY >= own.midY && isBelow(lines[$0].rect, own) }).sorted(by: { lines[$0].rect.minY < lines[$1].rect.minY }) {
            guard lines[other].rect.minY - last.maxY <= max(own.height, lines[other].rect.height) * 4.5, !isLabel(other) else { break }
            if sharesRow(lines[other].rect, last) { continue }
            column.append(other)
            last = lines[other].rect
        }
        let isHeader = lines.indices.contains { $0 != index && sharesRow(lines[$0].rect, own) }
        // 下に値らしいものが並ぶなら、表の列
        let looks = { (other: Int) in
            guard let kind else { return digits(texts[other]).count >= 3 }
            switch kind {
            case .name: return matches(nameLike, texts[other])
            case .address: return matches(placeLike, texts[other])
            default: return accepts(texts[other], as: kind)
            }
        }
        if isHeader, column.filter(looks).count >= 2, column.filter(looks).count * 2 >= column.count, right.map({ isLabel($0) || !looks($0) }) ?? true { return column }
        // すぐ下に値があり、右が遠ければ、見出しが上にある欄（右は、隣の区画）
        if let first = column.first, lines[first].rect.minY - own.maxY <= own.height * 1.6, right.map({ lines[$0].rect.minX - own.maxX > own.height * 6 }) ?? true, kind.map({ accepts(texts[first], as: $0) }) ?? true { return [first] }
        if let right, !isLabel(right), lines[right].rect.minX - own.maxX <= own.height * 22 { return [right] }
        if let first = column.first, lines[first].rect.minY - own.maxY <= own.height * 2.2 { return [first] }
        return []
    }

    private static let building = regex("^(?!.*[ぁ-ん]{3}).{1,24}$(?<=号室|号|階|荘|館|棟|F|\\d)|(?:ビル|マンション|ハイツ|コーポ|レジデンス|タワー)")

    private static func splitPhone(of index: Int, in lines: [Line], texts: [String]) -> [Hit] {
        let own = lines[index].rect
        let parts = lines.indices.filter { $0 != index && texts[$0].range(of: "^[-() ]*\\d{2,4}[-() ]*$", options: .regularExpression) != nil }
        let rows = [parts.filter { sharesRow(lines[$0].rect, own) && lines[$0].rect.minX >= own.maxX }, parts.filter { (0...own.height * 2.5).contains(lines[$0].rect.minY - own.maxY) && lines[$0].rect.minX >= own.minX - own.height }]
        guard let row = rows.first(where: { (10...11).contains($0.flatMap { digits(texts[$0]) }.count) }) else { return [] }
        return row.map { Hit(line: $0, range: NSRange(location: 0, length: texts[$0].utf16.count), kind: .phone) }
    }

    /// 折り返した住所の続き
    private static func more(below index: Int, in lines: [Line], texts: [String], labels: [Label?]) -> [Hit] {
        var hits: [Hit] = []
        var last = lines[index].rect
        for other in lines.indices.filter({ $0 != index && lines[$0].rect.minY >= last.midY }).sorted(by: { lines[$0].rect.minY < lines[$1].rect.minY }) {
            let rect = lines[other].rect
            if rect.minY - last.maxY > last.height * 0.6 { break }
            guard abs(rect.minX - lines[index].rect.minX) <= rect.height * 0.8, abs(rect.height - last.height) <= last.height * 0.5 else { continue }
            guard labels[other] == nil, hits.count < 3, texts[other].range(of: "円|¥|\\d{4}[/年-]\\d{1,2}[/月-]", options: .regularExpression) == nil else { break }
            hits.append(Hit(line: other, range: trimmed(NSRange(location: 0, length: texts[other].utf16.count), in: texts[other]), kind: .address))
            last = rect
        }
        return hits
    }

    private static func sharesRow(_ a: CGRect, _ b: CGRect) -> Bool {
        min(a.maxY, b.maxY) - max(a.minY, b.minY) >= min(a.height, b.height) * 0.5
    }

    /// 左端か真ん中がそろっている
    private static func isBelow(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= max(a.height, b.height) * 1.1 || abs(a.midX - b.midX) <= b.height * 0.5
    }
}
