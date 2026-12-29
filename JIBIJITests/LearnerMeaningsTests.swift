import Foundation
import Testing
@testable import JIBIJI

@Suite("Learner meanings")
struct LearnerMeaningsTests {
    /// Each meaning in the list is made only of the dictionary's senses for that word and reading: the list picks and
    /// reorders, it never writes a meaning of its own. Notes in brackets are ignored on both sides.
    @Test func everyMeaningIsMadeOfTheDictionarysOwnSenses() throws {
        let lexicon = try #require(Lexicon.shared)
        func plain(_ text: String) -> String {
            text.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
                .trimmingCharacters(in: CharacterSet(charactersIn: " ,;:")).lowercased()
        }
        #expect(Set(LearnerMeanings.list.map { $0.hanzi + $0.numbered }).count == LearnerMeanings.list.count, "listed twice")
        for item in LearnerMeanings.list {
            let rows = lexicon.rows(forHanzi: item.hanzi).filter { $0.numbered.lowercased() == item.numbered.lowercased() }
            #expect(!rows.isEmpty, "\(item.hanzi) \(item.numbered): no such dictionary entry")
            let senses = Set(rows.flatMap(\.glosses).flatMap { [plain($0)] + $0.components(separatedBy: ";").map(plain) })
            for clause in item.meaning.components(separatedBy: "; ") {
                #expect(senses.contains(plain(clause)), "\(item.hanzi) \(item.numbered): “\(clause)” is not one of its senses")
            }
        }
    }

    /// A filled-in meaning is the learner's: 年 nián is "year", not "grain"; 给 gěi is "to give", not "to; for".
    @Test(arguments: [("年", "nián", "year"), ("给", "gěi", "to give; for"), ("太", "tài", "too; very; extremely"),
                      ("爱好", "àihào", "hobby; interest; to like")])
    func aFilledInMeaningIsTheLearners(hanzi: String, pinyin: String, meaning: String) throws {
        let lexicon = try #require(Lexicon.shared)
        #expect(lexicon.gloss(of: hanzi, pinyin: pinyin) == meaning)
    }

    /// A word not on the list keeps the dictionary's own first sense, and a reading the list doesn't name is untouched.
    @Test func otherWordsAndReadingsAreUnchanged() throws {
        let lexicon = try #require(Lexicon.shared)
        #expect(lexicon.gloss(of: "水", pinyin: "shuǐ")?.hasPrefix("water") == true)
        #expect(lexicon.gloss(of: "给", pinyin: "jǐ")?.contains("to give") == false)
        #expect(lexicon.gloss(of: "年", pinyin: "nián") != nil)
    }

    /// A place whose only entry points to another (西安 → 西安市) gets that entry's meaning, not none.
    @Test func aPlaceThatOnlyPointsElsewhereGetsThatMeaning() throws {
        let lexicon = try #require(Lexicon.shared)
        let xian = try #require(lexicon.gloss(of: "西安", pinyin: "Xīān"))
        #expect(xian.contains("Xi'an"))
        #expect(!xian.contains("[") && !xian.lowercased().hasPrefix("see "))
        // An ordinary word's pointer is not followed: 大 dài alone is not 大夫 dàifu, a doctor.
        #expect(lexicon.gloss(of: "大", pinyin: "dài") == nil)
    }
}
