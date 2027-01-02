import Foundation

/// 隠したいものを見分けるための言葉
enum SecretWords {
    static let prefectures = "(?:北海道|東京都|(?:京都|大阪)府|(?:青森|岩手|宮城|秋田|山形|福島|茨城|栃木|群馬|埼玉|千葉|神奈川|新潟|富山|石川|福井|山梨|長野|岐阜|静岡|愛知|三重|滋賀|兵庫|奈良|和歌山|鳥取|島根|岡山|広島|山口|徳島|香川|愛媛|高知|福岡|佐賀|長崎|熊本|大分|宮崎|鹿児島|沖縄)県)"
    static let street = "(?:Row|Mews|Walk|Hill|Gardens?|Grove|Highway|Hwy|Circle|Cir|Loop|Trail|Path|Park|Quay|St|Street|Ave|Avenue|Rd|Road|Blvd|Boulevard|Dr|Drive|Ln|Lane|Ct|Court|Way|Pl|Place|Pkwy|Parkway|Ter|Terrace|Close|Crescent|Square|Sq)"
    /// 名字。見出しも敬称も無い名前（チャットや一覧）を見分ける。1字のものは、ほかの言葉と重なるので入れない
    static let surnames = any("""
        大河原 曽我部 小田切 柏木 佐久間 長曽我部 御手洗 久保田 五十嵐 佐々木 佐久間 大久保 大河内 小野寺
        小野田 長谷川 三上 三好 三宅 三島 三木 三村 三浦 三谷 三輪 上原 上村 上田 上野 中井 中原 中尾
        中山 中島 中嶋 中川 中本 中村 中沢 中澤 中田 中西 中谷 中里 中野 丸尾 丸山 久保 久野 亀井 亀田
        二宮 井上 井出 井口 井手 今井 今村 今野 伊東 伊藤 佐々 佐伯 佐藤 佐野 作田 倉田 児玉 八木 内山
        内海 内田 内藤 内野 前川 前田 加納 加藤 勝又 北島 北川 北村 北野 千田 千葉 原口 原田 古川 古田
        古谷 古賀 吉井 吉岡 吉川 吉本 吉村 吉永 吉沢 吉田 吉野 名取 向井 和久 和田 喜多 園田 土井 土屋
        土田 坂井 坂口 坂本 坂東 坂田 堀内 堀口 堀川 堀江 堀田 堂本 塚本 塚田 塩田 塩谷 増井 増田 大内
        大城 大場 大塚 大山 大島 大川 大平 大木 大村 大森 大橋 大沢 大田 大石 大竹 大西 大谷 大野 太田
        奥山 奥村 奥田 奥野 安井 安倍 安田 安藤 安西 安達 安部 宗像 室井 宮下 宮内 宮城 宮崎 宮川 宮本
        宮田 富岡 富永 富田 寺島 寺本 寺田 小倉 小出 小原 小山 小島 小川 小松 小林 小森 小池 小沢 小泉
        小澤 小田 小西 小野 尾崎 尾形 山下 山中 山内 山口 山岡 山岸 山崎 山川 山本 山村 山根 山田 山科
        山野 岡山 岡崎 岡本 岡村 岡田 岡部 岡野 岩井 岩崎 岩本 岩瀬 岩田 岸本 岸田 島崎 島田 島袋 川上
        川原 川口 川合 川島 川崎 川本 川村 川田 川端 工藤 市原 市川 平井 平山 平川 平松 平沢 平田 平野
        後藤 徳永 成瀬 成田 戸田 手塚 斉藤 斎藤 新井 新垣 新田 新谷 日高 早坂 早川 星野 有馬 服部 望月
        木下 木内 木村 本多 本庄 本橋 本田 本間 杉山 杉本 杉浦 村上 村井 村山 村松 村瀬 村田 松下 松井
        松原 松尾 松山 松岡 松島 松崎 松本 松村 松永 松浦 松田 松野 板倉 板垣 林田 染谷 柳沢 柳田 柴崎
        柴田 栗原 栗田 根岸 根本 桃井 桑原 桑田 桜井 梅原 梅村 梅田 梶原 梶田 森下 森山 森岡 森川 森本
        森田 植木 植村 植田 榊原 榎本 樋口 横井 横尾 横山 横田 橋本 橋爪 櫻井 武田 武藤 比嘉 水上 水口
        水谷 水野 永井 永山 永田 永野 江口 江藤 池上 池内 池田 沢村 沢田 河原 河合 河村 河野 沼田 津田
        浅井 浅田 浅野 浜口 浜崎 浜田 深沢 清水 清野 渡瀬 渡辺 渡邉 渡邊 渡部 湯浅 溝口 滝川 滝沢 澤田
        濱田 瀬戸 熊田 熊谷 片山 片岡 牧野 玉城 田中 田代 田原 田口 田尻 田島 田川 田村 田淵 田畑 田辺
        甲斐 町田 畑中 白井 白川 白石 皆川 相原 相沢 相澤 相田 相馬 矢口 矢島 矢野 石井 石原 石塚 石山
        石崎 石川 石橋 石渡 石田 石黒 神田 神谷 福井 福原 福士 福岡 福島 福本 福永 福田 秋元 秋山 秋田
        稲垣 稲田 稲葉 立石 竹内 笠井 笠原 笹川 米山 米田 細川 細田 結城 緑川 織田 臼井 花田 若山 若松
        若林 茂木 荒井 荒川 荒木 菅原 菅野 菊地 菊池 萩原 落合 藤井 藤代 藤原 藤岡 藤崎 藤川 藤本 藤村
        藤森 藤沢 藤田 藤野 西原 西尾 西山 西岡 西川 西本 西村 西沢 西田 西脇 西野 見本 角田 谷口 谷川
        赤木 赤松 足立 辻本 近藤 遠山 遠藤 郡司 酒井 野中 野口 野崎 野村 野田 金井 金城 金子 金沢 金田
        鈴木 鎌田 長井 長尾 長岡 長島 長田 長谷 長野 門田 関口 関根 関谷 阪本 阿部 難波 青山 青木 青柳
        青野 須田 須藤 須賀 飯塚 飯島 飯田 飯野 馬場 駒井 高井 高山 高島 高木 高松 高梨 高橋 高瀬 高田
        高見 高野 髙橋 鬼頭 鶴田 鷲尾 黒岩 黒川 黒木 黒沢 黒田 齊藤 齋藤
        """)
    /// 名字だけの行を隠すときに外す、地名と同じ名字
    static let places = any("""
        三島 上野 中野 千葉 大久保 大田 奥田 宮城 宮崎 小倉 山口 岡山 岡崎 川崎 市川 成田 本庄 松山
        松本 浜田 熊谷 町田 石川 神田 福井 福岡 福島 秋元 秋田 若松 荒川 赤木 足立 金沢 長野 青山 高松
        """)
    /// 英語の名。ふつうの単語と重なるもの（Will・Grace・April など）は入れない
    static let givenNames = any("""
        Aaron Abigail Adam Adrian Ahmed Aiko Akira Alan Albert Alejandro Alex Alexander Alexandra Alice Alicia Alison Amanda Amelia Amir
        Amy Ana Anastasia Andrea Andrew Andy Angela Anita Anjali Ann Anna Anne Anthony Antonio Arjun Arthur Ashley Asuka Ava Ayaka Ayumi
        Barbara Beatriz Ben Benjamin Beth Brandon Brenda Brian Bruno Callum Camila Carla Carlos Carmen Carol Caroline Catherine Charles
        Charlotte Chen Chloe Chris Christian Christina Christine Christopher Claire Clara Colin Connor Craig Cynthia Daiki Daisuke Dan
        Daniel Daniela Danielle David Deborah Dennis Diana Diego Dmitri Donald Donna Dorothy Douglas Duncan Dylan Edward Eiji Eleanor
        Elena Elizabeth Ella Ellen Emi Emily Emma Eric Erik Erika Erin Ethan Eva Evan Evelyn Fatima Felix Fernando Fiona Francesca
        Francisco Gabriel Gareth Gary George Gerald Giulia Gloria Gordon Greg Gregory Hana Hannah Hans Harold Harry Haruka Haruki Haruto
        Hassan Heather Helen Henry Hideo Hiro Hiroshi Hiroto Hugo Ian Ibrahim Imani Ines Ingrid Irene Isaac Isabel Isabella Ivan Jacob
        Jacqueline James Jamie Jane Janet Jason Javier Jean Jeffrey Jennifer Jeremy Jessica Jin Joan Joe Joel Johan John Jonathan Jordan
        Jose Joseph Joshua Juan Julia Julian Julie Justin Kaito Kana Kaori Karen Karl Kate Katherine Kathleen Kazuki Keiko Keith Kelly Ken
        Kenji Kenneth Kenta Kevin Kim Koji Kyle Larry Lars Laura Lauren Leah Leo Leon Liam Lily Linda Lisa Logan Lorenzo Louis Louise
        Lucas Lucia Lucy Luis Luke Maja Makoto Manuel Marcus Margaret Maria Marie Mario Marta Martin Mary Masaru Matthew Megan Mei Mia
        Michael Michelle Miguel Mika Mike Minh Mio Miyu Mohamed Mohammed Monica Muhammad Nadia Nancy Naoki Naomi Natalia Natalie Nathan
        Neil Nicholas Nicole Nikhil Nina Noah Noor Olga Oliver Olivia Omar Oscar Pablo Pamela Patricia Patrick Paul Paula Pedro Peter
        Philip Priya Rachel Rahul Raj Ralph Raymond Rebecca Ren Ricardo Richard Riku Rina Robert Roberto Rohan Ronald Rosa Russell Ryan
        Ryo Ryota Samantha Samuel Sandra Sanjay Sara Sarah Satoshi Scott Sean Sebastian Sergei Shannon Sharon Shinji Shota Simon Sofia
        Sophia Sophie Sota Stefan Stephanie Stephen Steve Steven Stuart Sunita Susan Takashi Takeshi Takumi Tara Taro Tatiana Teresa
        Theresa Thomas Tim Timothy Tom Tomas Tomasz Tomoko Tony Tyler Valentina Vanessa Victoria Vikram Vincent Walter Wei Wendy William
        Yasmin Yoko Yosuke Yui Yuki Yuma Yusuke Yuto Zachary Zoe
        """)

    private static func any(_ words: String) -> String { "(?:" + words.split(whereSeparator: \.isWhitespace).joined(separator: "|") + ")" }
}
