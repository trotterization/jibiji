import Foundation
import Testing
@testable import JIBIJI

/// The one-page test list the student writes once on the iPad (docs/testing/test-page.md). Every item is chosen because it
/// breaks something, and every item keeps the answer for each of its parts, so a pulled copy of the page can be scored as
/// written, and again with any part left out (the meaning, the Pinyin or the Hanzi) to test the app filling it in.
/// Ordinary vocabulary only, nothing from a private page.
enum TestPage {
    enum Kind: String, Sendable {
        /// Hanzi, Pinyin and meaning on one note.
        case word
        case idiom
        /// A pattern, written with an example sentence.
        case grammar
        /// Marked 古汉语: the card's meaning is qualified to Classical Chinese.
        case classical
        /// Linked to another word by an arrow, a line, ≈ or ↔.
        case relation
        /// A character and its parts.
        case component
        /// Not a note: no card should come from it.
        case noise
    }

    struct Item: Sendable {
        var number: Int
        /// The group on the page (A to I).
        var group: String
        /// What to write, as the page says.
        var write: String
        /// The answer for each part. Nil when the item has no such part to check (a grammar pattern, a doodle).
        var hanzi: String?
        /// Tone-marked, as the app's dictionary gives it; compared ignoring case and spaces.
        var pinyin: String?
        /// A word the meaning must contain.
        var meaning: String?
        var kind: Kind

        init(_ number: Int, _ group: String, _ write: String, hanzi: String?, pinyin: String?, meaning: String?, kind: Kind) {
            self.number = number; self.group = group; self.write = write
            self.hanzi = hanzi; self.pinyin = pinyin; self.meaning = meaning; self.kind = kind
        }
    }

    static let items: [Item] = [
        .init(1, "A", "龙 long dragon", hanzi: "龙", pinyin: "lóng", meaning: "dragon", kind: .word),
        .init(2, "A", "汤 tang soup", hanzi: "汤", pinyin: "tāng", meaning: "soup", kind: .word),
        .init(3, "A", "门 men door", hanzi: "门", pinyin: "mén", meaning: "door", kind: .word),
        .init(4, "A", "爹 die dad", hanzi: "爹", pinyin: "diē", meaning: "dad", kind: .word),
        .init(5, "A", "饭 fan meal", hanzi: "饭", pinyin: "fàn", meaning: "meal", kind: .word),
        .init(6, "A", "很 hen very", hanzi: "很", pinyin: "hěn", meaning: "very", kind: .word),
        .init(7, "A", "慢慢 man man slowly", hanzi: "慢慢", pinyin: "mànmàn", meaning: "slowly", kind: .word),
        .init(8, "A", "送 song to give", hanzi: "送", pinyin: "sòng", meaning: "give", kind: .word),
        .init(9, "B", "他 tā he", hanzi: "他", pinyin: "tā", meaning: "he", kind: .word),
        .init(10, "B", "她 tā she", hanzi: "她", pinyin: "tā", meaning: "she", kind: .word),
        .init(11, "B", "能 néng can", hanzi: "能", pinyin: "néng", meaning: "can", kind: .word),
        .init(12, "B", "歌 gē song", hanzi: "歌", pinyin: "gē", meaning: "song", kind: .word),
        .init(13, "B", "长 cháng long", hanzi: "长", pinyin: "cháng", meaning: "long", kind: .word),
        .init(14, "B", "男人 nán rén man", hanzi: "男人", pinyin: "nánrén", meaning: "man", kind: .word),
        .init(15, "B", "茶 chá tea", hanzi: "茶", pinyin: "chá", meaning: "tea", kind: .word),
        .init(16, "B", "喝 hē to drink", hanzi: "喝", pinyin: "hē", meaning: "drink", kind: .word),
        .init(17, "C", "绿 lǜ green", hanzi: "绿", pinyin: "lǜ", meaning: "green", kind: .word),
        .init(18, "C", "女 nv woman", hanzi: "女", pinyin: "nǚ", meaning: "woman", kind: .word),
        .init(19, "C", "旅行 lǚ xíng to travel", hanzi: "旅行", pinyin: "lǚxíng", meaning: "travel", kind: .word),
        .init(20, "C", "去 qù to go", hanzi: "去", pinyin: "qù", meaning: "go", kind: .word),
        .init(21, "C", "水 shuǐ water", hanzi: "水", pinyin: "shuǐ", meaning: "water", kind: .word),
        .init(22, "C", "六 liù six", hanzi: "六", pinyin: "liù", meaning: "six", kind: .word),
        .init(23, "C", "你好 ni3 hao3 hello", hanzi: "你好", pinyin: "nǐhǎo", meaning: "hello", kind: .word),
        .init(24, "C", "东西 dōng xi thing", hanzi: "东西", pinyin: "dōngxi", meaning: "thing", kind: .word),
        .init(25, "C", "妈妈 mà ma mom", hanzi: "妈妈", pinyin: "māma", meaning: "mom", kind: .word),
        .init(26, "C", "一起 yì qǐ together", hanzi: "一起", pinyin: "yīqǐ", meaning: "together", kind: .word),
        .init(27, "C", "不对 bú duì wrong", hanzi: "不对", pinyin: "bùduì", meaning: "wrong", kind: .word),
        .init(28, "C", "哪儿 nǎr where", hanzi: "哪儿", pinyin: "nǎr", meaning: "where", kind: .word),
        .init(29, "C", "平安 píng'ān safe", hanzi: "平安", pinyin: "píngān", meaning: "safe", kind: .word),
        .init(30, "C", "西安 Xī'ān Xi'an", hanzi: "西安", pinyin: "Xīān", meaning: nil, kind: .word),
        .init(31, "C", "北京 Běijīng Beijing", hanzi: "北京", pinyin: "Běijīng", meaning: "beijing", kind: .word),
        .init(32, "D", "银行 yín háng bank", hanzi: "银行", pinyin: "yínháng", meaning: "bank", kind: .word),
        .init(33, "D", "长大 zhǎng dà to grow up", hanzi: "长大", pinyin: "zhǎngdà", meaning: "grow up", kind: .word),
        .init(34, "D", "了解 liǎo jiě to understand", hanzi: "了解", pinyin: "liǎojiě", meaning: "understand", kind: .word),
        .init(35, "D", "觉得 jué de to feel", hanzi: "觉得", pinyin: "juéde", meaning: "feel", kind: .word),
        .init(36, "D", "爱好 ài hào hobby", hanzi: "爱好", pinyin: "àihào", meaning: "hobby", kind: .word),
        .init(37, "D", "音乐 yīn yuè music", hanzi: "音乐", pinyin: "yīnyuè", meaning: "music", kind: .word),
        .init(38, "D", "快乐 kuài lè happy", hanzi: "快乐", pinyin: "kuàilè", meaning: "happy", kind: .word),
        .init(39, "D", "重新 chóng xīn again", hanzi: "重新", pinyin: "chóngxīn", meaning: "again", kind: .word),
        .init(40, "D", "还 hái still", hanzi: "还", pinyin: "hái", meaning: "still", kind: .word),
        .init(41, "E", "已经 yǐ jīng already", hanzi: "已经", pinyin: "yǐjīng", meaning: "already", kind: .word),
        .init(42, "E", "自己 zì jǐ oneself", hanzi: "自己", pinyin: "zìjǐ", meaning: "oneself", kind: .word),
        .init(43, "E", "未来 wèi lái future", hanzi: "未来", pinyin: "wèilái", meaning: "future", kind: .word),
        .init(44, "E", "周末 zhōu mò weekend", hanzi: "周末", pinyin: "zhōumò", meaning: "weekend", kind: .word),
        .init(45, "E", "入口 rù kǒu entrance", hanzi: "入口", pinyin: "rùkǒu", meaning: "entrance", kind: .word),
        .init(46, "E", "丈夫 zhàng fu husband", hanzi: "丈夫", pinyin: "zhàngfu", meaning: "husband", kind: .word),
        .init(47, "E", "太 tài too", hanzi: "太", pinyin: "tài", meaning: "too", kind: .word),
        .init(48, "F", "好 hǎo xiang", hanzi: "好像", pinyin: "hǎoxiàng", meaning: "seem", kind: .word),
        .init(49, "F", "fù zé responsible for?", hanzi: "负责", pinyin: "fùzé", meaning: "responsible", kind: .word),
        .init(50, "F", "中国 zhōng", hanzi: "中国", pinyin: "Zhōngguó", meaning: "china", kind: .word),
        .init(51, "F", "图书馆 library", hanzi: "图书馆", pinyin: "túshūguǎn", meaning: "library", kind: .word),
        .init(52, "F", "tú shū guǎn library", hanzi: "图书馆", pinyin: "túshūguǎn", meaning: "library", kind: .word),
        .init(53, "F", "喜欢", hanzi: "喜欢", pinyin: "xǐhuan", meaning: "like", kind: .word),
        .init(54, "F", "kuàizi", hanzi: "筷子", pinyin: "kuàizi", meaning: "chopsticks", kind: .word),
        .init(55, "F", "学习 xue xi to study", hanzi: "学习", pinyin: "xuéxí", meaning: "study", kind: .word),
        .init(56, "F", "谢谢 xiè xie thank you", hanzi: "谢谢", pinyin: "xièxie", meaning: "thank", kind: .word),
        .init(57, "G", "电脑 with Pinyin above", hanzi: "电脑", pinyin: "diànnǎo", meaning: "computer", kind: .word),
        .init(58, "G", "苹果 / píng guǒ / apple, stacked", hanzi: "苹果", pinyin: "píngguǒ", meaning: "apple", kind: .word),
        .init(59, "G", "草莓 / cǎo méi / strawberry, stacked", hanzi: "草莓", pinyin: "cǎoméi", meaning: "strawberry", kind: .word),
        .init(60, "G", "认识 rèn shi to know; to recognize, wrapped", hanzi: "认识", pinyin: "rènshi", meaning: "know", kind: .word),
        .init(61, "G", "上 shàng up, tight", hanzi: "上", pinyin: "shàng", meaning: "up", kind: .word),
        .init(62, "G", "下 xià down", hanzi: "下", pinyin: "xià", meaning: "down", kind: .word),
        .init(63, "G", "咖啡 kā fēi coffee, at the right edge", hanzi: "咖啡", pinyin: "kāfēi", meaning: "coffee", kind: .word),
        .init(64, "G", "医生 yī shēng doctor, sloping", hanzi: "医生", pinyin: "yīshēng", meaning: "doctor", kind: .word),
        .init(65, "G", "狗 gǒu dog, large", hanzi: "狗", pinyin: "gǒu", meaning: "dog", kind: .word),
        .init(66, "G", "猫 māo cat, small", hanzi: "猫", pinyin: "māo", meaning: "cat", kind: .word),
        .init(67, "G", "注意 zhù yì to pay attention, in the margin", hanzi: "注意", pinyin: "zhùyì", meaning: "attention", kind: .word),
        .init(68, "G", "好像 hao xiang to seem like, ang joined", hanzi: "好像", pinyin: "hǎoxiàng", meaning: "seem", kind: .word),
        .init(69, "G", "天气 tiān qì weather, after a crossed-out 苹果", hanzi: "天气", pinyin: "tiānqì", meaning: "weather", kind: .word),
        .init(70, "H", "一石二鸟 + 这个办法一石二鸟", hanzi: "一石二鸟", pinyin: "yīshíèrniǎo", meaning: "two birds", kind: .idiom),
        .init(71, "H", "虽然…但是… + 虽然很累，但是很开心", hanzi: nil, pinyin: nil, meaning: nil, kind: .grammar),
        .init(72, "H", "越来越 yuè lái yuè more and more + 天气越来越冷", hanzi: "越来越", pinyin: "yuèláiyuè", meaning: "more and more", kind: .grammar),
        .init(73, "H", "与 = 和 古汉语", hanzi: "与", pinyin: "yǔ", meaning: "and", kind: .classical),
        .init(74, "H", "曰 = 说 古汉语", hanzi: "曰", pinyin: "yuē", meaning: "say", kind: .classical),
        .init(75, "H", "预习, underlined, arrow to 预 = 先", hanzi: "预习", pinyin: "yùxí", meaning: "prepare", kind: .relation),
        .init(76, "H", "习惯, 习 circled, line to 学习", hanzi: "习惯", pinyin: "xíguàn", meaning: "habit", kind: .relation),
        .init(77, "H", "休 = 人 + 木", hanzi: "休", pinyin: "xiū", meaning: "rest", kind: .component),
        .init(78, "H", "明 = 日 + 月", hanzi: "明", pinyin: "míng", meaning: "bright", kind: .component),
        .init(79, "H", "漂亮 ≈ 美丽", hanzi: "漂亮", pinyin: "piàoliang", meaning: "pretty", kind: .relation),
        .init(80, "H", "冷 ↔ 热", hanzi: "冷", pinyin: "lěng", meaning: "cold", kind: .relation),
        .init(81, "H", "帮忙 bāng máng to help (帮个忙)", hanzi: "帮忙", pinyin: "bāngmáng", meaning: "help", kind: .word),
        .init(82, "H", "给 gěi to give (sb sth)", hanzi: "给", pinyin: "gěi", meaning: "give", kind: .word),
        .init(83, "I", "12/28", hanzi: nil, pinyin: nil, meaning: nil, kind: .noise),
        .init(84, "I", "✓ and ★", hanzi: nil, pinyin: nil, meaning: nil, kind: .noise),
        .init(85, "I", "a small doodle", hanzi: nil, pinyin: nil, meaning: nil, kind: .noise),
        .init(86, "I", "a scribble", hanzi: nil, pinyin: nil, meaning: nil, kind: .noise),
    ]

    /// The items with a Hanzi and Pinyin answer, in the form the written-sheet scoring reads.
    static var notes: [TestSheet.Note] {
        items.compactMap { item in
            guard let hanzi = item.hanzi, let pinyin = item.pinyin else { return nil }
            return .init(number: item.number, page: 0, write: item.write, hanzi: hanzi, pinyin: pinyin, meaning: item.meaning)
        }
    }
}

@Suite("Test page")
struct TestPageTests {
    /// The list here and the page the student writes from are the same items, in the same order.
    @Test func theListMatchesThePageTheStudentWritesFrom() throws {
        let doc = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "docs/testing/test-page.md")
        let text = try String(contentsOf: doc, encoding: .utf8)
        let numbers = text.split(separator: "\n").compactMap { line -> Int? in
            let cells = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            return cells.count > 2 ? Int(cells[1]) : nil
        }
        #expect(numbers == TestPage.items.map(\.number))
        #expect(TestPage.items.map(\.number) == Array(1...TestPage.items.count))
    }

    /// Every answer is an entry in the app's dictionary, and one of its senses has the item's meaning. A failure is a wrong
    /// answer on the page, or a dictionary change that dropped a common word. (Which sense the app picks when it fills in a
    /// missing meaning is scored on the written page, with the meaning left out.)
    @Test func everyAnswerIsInTheAppsDictionary() throws {
        let lexicon = try #require(Lexicon.shared)
        let key = { (text: String) in text.precomposedStringWithCanonicalMapping.lowercased().filter { !$0.isWhitespace } }
        for item in TestPage.items {
            guard let hanzi = item.hanzi, let pinyin = item.pinyin else {
                #expect(item.kind == .grammar || item.kind == .noise, "\(item.number): only patterns and noise have no answer")
                continue
            }
            let rows = lexicon.rows(forHanzi: hanzi).filter { key($0.pinyin) == key(pinyin) }
            #expect(!rows.isEmpty, "\(item.number) \(hanzi) \(pinyin): not in the dictionary")
            if let word = item.meaning, !rows.isEmpty {
                let senses = rows.flatMap(\.glosses).map { $0.lowercased() }
                #expect(senses.contains { $0.contains(word) }, "\(item.number) \(hanzi): no sense has “\(word)”: \(senses)")
            }
        }
    }
}
