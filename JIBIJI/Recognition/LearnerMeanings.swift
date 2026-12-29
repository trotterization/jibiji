import Foundation

/// The meaning a learner means, for common words whose first dictionary sense is not it. CC-CEDICT orders senses by its own
/// history, not by use: 年 nián comes first as "grain", 给 gěi as "to; for", 太 tài as "highest; greatest". When a card or a
/// suggestion fills in a meaning the student did not write, it takes the one here instead.
///
/// Every meaning is made only of the dictionary's own senses for that word and reading (checked by `LearnerMeaningsTests`):
/// this list reorders and picks, it never writes a new meaning. Found by reviewing the most common words' filled meanings
/// (`LexiconDumpTests`).
enum LearnerMeanings {
    /// Hanzi, the reading with tone digits as the dictionary writes it, and the meaning.
    static let list: [(hanzi: String, numbered: String, meaning: String)] = [
        ("不", "bu4", "not; no"),
        ("上", "shang4", "up; above; to go up"),
        ("年", "nian2", "year"),
        ("中", "zhong1", "middle; center; in"),
        ("后", "hou4", "after; behind; later"),
        ("时", "shi2", "time; o'clock; when"),
        ("日", "ri4", "day; sun"),
        ("由", "you2", "from; because of"),
        ("里", "li3", "inside; interior"),
        ("所", "suo3", "place; that which"),
        ("向", "xiang4", "towards; to face"),
        ("给", "gei3", "to give; for"),
        ("想", "xiang3", "to think; to want; to miss"),
        ("才", "cai2", "then and only then; just now; ability"),
        ("便", "bian4", "convenient; suitable"),
        ("让", "rang4", "to let sb do sth; to yield"),
        ("叫", "jiao4", "to call; to be called; to shout"),
        ("当", "dang1", "to act as; when; during"),
        ("本", "ben3", "this; one's own; root"),
        ("同", "tong2", "same; together"),
        ("话", "hua4", "words; speech; talk"),
        ("老", "lao3", "old; experienced"),
        ("跟", "gen1", "with; to follow closely; and"),
        ("较", "jiao4", "relatively; compared to"),
        ("约", "yue1", "approximately; to make an appointment; to invite"),
        ("带", "dai4", "to bring; to take along; belt"),
        ("太", "tai4", "too; very; extremely"),
        ("点", "dian3", "point; dot; o'clock"),
        ("张", "zhang1", "classifier for flat objects, sheet; to open up"),
        ("回", "hui2", "to return; to go back"),
        ("派", "pai4", "clique; school; to send"),
        ("经", "jing1", "to pass through; to undergo; classics"),
        ("字", "zi4", "character; word"),
        ("干", "gan4", "to do; to work"),
        ("干", "gan1", "dry"),
        ("次", "ci4", "classifier for enumerated events: time; next in sequence"),
        ("台", "tai2", "platform; stage"),
        ("送", "song4", "to give; to deliver; to see off"),
        ("被", "bei4", "used to indicate passive voice; quilt"),
        ("爱好", "ai4 hao4", "hobby; interest; to like"),
        ("一般", "yi1 ban1", "ordinary; common; general"),
        ("作为", "zuo4 wei2", "as; to act as"),
        ("领导", "ling3 dao3", "leader; to lead"),
    ]

    private static let byKey: [String: String] = Dictionary(
        list.map { (key($0.hanzi, Lexicon.toneMarked($0.numbered)), $0.meaning) }, uniquingKeysWith: { first, _ in first })

    static func key(_ hanzi: String, _ pinyin: String) -> String {
        hanzi + "|" + pinyin.precomposedStringWithCanonicalMapping.lowercased().filter { !$0.isWhitespace }
    }

    /// The learner's meaning for this word and tone-marked reading, if the list has one.
    static func meaning(of hanzi: String, pinyin: String) -> String? { byKey[key(hanzi, pinyin)] }
}
