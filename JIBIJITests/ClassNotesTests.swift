import CoreGraphics
import Foundation
import PencilKit
import Testing
@testable import JIBIJI

/// Correct class notes, read perfectly, through the real layout, grouping, resolver, card and Suggest code. What the student
/// wrote must come out as it was written.
@MainActor
@Suite("Class notes read perfectly")
struct ClassNotesTests {
    private struct Word: Sendable { var text: String; var ids: Set<String> }

    /// ` | ` separates fields on a row, ` / ` separates rows. Each word is ink of its own, spaced as in a vocabulary list.
    private static func page(_ note: String, rowHeight: CGFloat = 95, noteGap: CGFloat = 0, drift: CGFloat = 0) -> (ink: PKDrawing, words: [Word]) {
        var strokes: [PKStroke] = [], words: [Word] = []
        for (column, notes) in note.components(separatedBy: " || ").enumerated() {
        for (row, line) in notes.components(separatedBy: " / ").enumerated() {
            // Rows of Latin writing start `drift` to the left of the Hanzi.
            var x: CGFloat = 60 + CGFloat(column) * 330 - (StarterVocabulary.hanzi(in: line).isEmpty ? drift : 0)
            let y = 200 + CGFloat(row) * rowHeight + CGFloat(row / 3) * noteGap
            for field in line.components(separatedBy: " | ") {
                for token in field.split(separator: " ") {
                    var ids = Set<String>()
                    for character in token {
                        let hanzi = StarterVocabulary.hanzi(in: String(character)).isEmpty == false
                        let size = hanzi ? CGSize(width: 46, height: 50) : CGSize(width: 13, height: 24)
                        let top = hanzi ? y : y + 16
                        let stroke = SyntheticInk.stroke(through: [CGPoint(x: x, y: top), CGPoint(x: x + size.width, y: top + size.height / 2),
                                                                   CGPoint(x: x, y: top + size.height)], width: 2)
                        strokes.append(stroke)
                        ids.insert(InkSelection.identity(stroke))
                        x += size.width + 4
                    }
                    words.append(Word(text: String(token), ids: ids))
                    x += 12
                }
                x += 33
            }
        }
        }
        return (PKDrawing(strokes: strokes), words)
    }

    private struct Fixed: InkLineReader {
        let result: [RecognizedLine]
        func lines(in drawing: PKDrawing) async throws -> [RecognizedLine] { result }
    }

    private struct Outcome { var cards: [String]; var flagged: Bool; var replacements: [String]; var uncertain: Bool }

    nonisolated private static func readings(_ strokes: [PKStroke], _ words: [Word]) -> [NoteEvidence.Reading] {
        let ids = Set(strokes.map(InkSelection.identity))
        let text = words.filter { !$0.ids.isDisjoint(with: ids) }.map(\.text).joined(separator: " ")
        return text.isEmpty ? [] : [.init(text: text, engine: .pencilKit, scope: .cell), .init(text: text, engine: .vision, scope: .cell)]
    }

    nonisolated private static func read(_ ink: PKDrawing, _ words: [Word]) async throws -> [RecognizedLine] {
        try await NoteReading.lines(in: ink, readRegion: { readings($0, words) }, readCell: { strokes, _ in
            let evidence = readings(strokes, words)
            return PencilInkLineReader.primary(of: evidence).map { .init(text: $0, evidence: evidence) }
        })
    }

    private func outcome(_ note: String, rowHeight: CGFloat = 95, noteGap: CGFloat = 0, drift: CGFloat = 0) async throws -> Outcome {
        let lexicon = try #require(Lexicon.shared)
        let (ink, words) = Self.page(note, rowHeight: rowHeight, noteGap: noteGap, drift: drift)
        let lines = try await Self.read(ink, words)
        let cards = lines.compactMap { FlashcardExtractor.extract(from: $0, vocabulary: .standard, lexicon: lexicon) }
        let folder = FileManager.default.temporaryDirectory.appending(path: "ClassNotes-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = PageSuggestionModel(pageID: "page-1", store: SuggestionStore(directory: folder), reader: Fixed(result: lines), vocabulary: .full)
        model.request(for: ink)
        await model.task?.value
        return Outcome(cards: cards.map { "\($0.front): \($0.back)" }, flagged: cards.contains(where: \.needsReview),
                       replacements: model.pending.map(\.replacementText), uncertain: model.pending.contains { $0.uncertaintyNote != nil })
    }

    @Test(arguments: [
        // English that a reader could take for more Pinyin.
        ("你 | nǐ | you", "你: nǐ — you"), ("你 | nǐ you", "你: nǐ — you"), ("他 | tā | he", "他: tā — he"),
        ("可以 | kěyǐ | can", "可以: kěyǐ — can"), ("茶 | chá | tea", "茶: chá — tea"), ("我 | wǒ | me", "我: wǒ — me"),
        ("给 | gěi | give", "给: gěi — give"), ("妻子 | qīzi | wife", "妻子: qīzi — wife"), ("长 | cháng | long", "长: cháng — long"),
        // Any reading the dictionary has is right.
        ("喝 | hē | to drink", "喝: hē — to drink"), ("长 | zhǎng | to grow", "长: zhǎng — to grow"), ("东西 | dōngxi | thing", "东西: dōngxi — thing"),
        // The student's own words, whatever the dictionary says.
        ("碗 | wǎn | rice bowl", "碗: wǎn — rice bowl"), ("车 | chē | bike, car", "车: chē — bike, car"), ("盘 | pán | disk", "盘: pán — disk"),
        ("她们 | tā men | them", "她们: tāmen — them"), ("女人 | nǚ rén | women", "女人: nǚrén — women"), ("朋友 | péng you | friends", "朋友: péngyou — friends"),
        ("召开 | zhào kāi | to convene", "召开: zhàokāi — to convene"),
        // Three rows, and a name that is spelled as its Pinyin is.
        ("茶 / chá / tea", "茶: chá — tea"), ("给 / gěi / to give", "给: gěi — to give"), ("可以 / kěyǐ / can", "可以: kěyǐ — can"),
        ("北京 | Běijīng | Beijing", "北京: běijīng — Beijing"), ("上海 | Shàng hǎi | Shanghai", "上海: shànghǎi — Shanghai"),
        ("说 | shuō | he says", "说: shuō — he says"),
    ])
    func aCorrectNoteIsKept(note: String, card: String) async throws {
        let result = try await outcome(note)
        #expect(result.cards == [card])
        // Whatever Suggest offers to add, Replace writes the same Hanzi, Pinyin and English.
        let english = card.components(separatedBy: " — ")[1], hanzi = card.components(separatedBy: ": ")[0]
        #expect(result.replacements.allSatisfy { $0.hasPrefix(hanzi + " · ") && $0.hasSuffix(" · " + english) }, "\(result.replacements)")
        #expect(!result.uncertain)
    }

    @Test(arguments: [
        ("绿 | lv | green", "绿 · lǜ · green"), ("女 | nv / woman", "女 · nǚ · woman"), ("长 | chang | long", "长 · cháng · long"),
        ("喝 | he | to drink", "喝 · hē · to drink"), ("河 | he | long river", "河 · hé · long river"),
        ("学习 | xue2 xi2 | to study", "学习 · xuéxí · to study"), ("好 | hao3 | good", "好 · hǎo · good"),
        // The meaning of the reading that was written, not of another one.
        ("妻子 | qī zi", "妻子 · qīzi · wife"), ("故事 | gù shi", "故事 · gùshi · narrative; story; tale"), ("饮 | yǐn", "饮 · yǐn · to drink"),
        // Partly written words are still completed.
        ("好 | hǎo xiang", "好像 · hǎoxiàng · to seem like; to look like"), ("好 | hǎo | xiang", "好像 · hǎoxiàng · to seem like; to look like"),
        ("你 | nǐ | hao", "你好 · nǐhǎo · hello; hi"),
    ])
    func whatIsMissingIsFilledIn(note: String, replacement: String) async throws {
        let result = try await outcome(note)
        #expect(result.replacements == [replacement])
    }

    /// Notes one under another, three rows each: every English belongs to its own note, not to the Hanzi below it.
    @Test(arguments: [(62.0, 0.0), (95, 0), (120, 0), (75, 90)])
    func stackedNotesKeepTheirOwnEnglish(rowHeight: Double, noteGap: Double) async throws {
        let cards = ["贡献: gòngxiàn — contribution", "可以: kěyǐ — not bad", "核心: héxīn — nucleus"]
        for page in ["贡献 / gòng xiàn / contribution / 可以 / kě yǐ / not bad / 核心 / hé xīn / nucleus",
                     "gòng xiàn / 贡献 / contribution / kě yǐ / 可以 / not bad / hé xīn / 核心 / nucleus",
                     "contribution / 贡献 / gòng xiàn / not bad / 可以 / kě yǐ / nucleus / 核心 / hé xīn"] {
            #expect(try await outcome(page, rowHeight: rowHeight, noteGap: noteGap).cards == cards, "\(page)")
        }
    }

    /// Two columns of stacked notes. `jí` and `zhào` share a row and spell a word together, but each is under its own Hanzi.
    @Test(arguments: ["集 / jí / collected works || 照 / zhào / in accordance with",
                      "jí / 集 / collected works || zhào / 照 / in accordance with",
                      "collected works / 集 / jí || in accordance with / 照 / zhào"])
    func notesInTwoColumnsStayApart(page: String) async throws {
        #expect(try await outcome(page).cards.sorted() == ["照: zhào — in accordance with", "集: jí — collected works"])
    }

    /// Short Pinyin that has drifted sideways, so that it is not quite under its Hanzi.
    @Test func pinyinALittleToTheSideIsStillUnderItsHanzi() async throws {
        #expect(try await outcome("泥 / ní / pulp / 次 / cì / secondary", drift: 40).cards == ["泥: ní — pulp", "次: cì — secondary"])
    }

    /// The first objective's note, `好 hǎo xiang`, wherever the Pinyin is written: one note, completed once.
    @Test(arguments: ["好 | hǎo xiang", "好 / hǎo xiang", "hǎo xiang / 好", "猫 | māo | cat / 好 | hǎo xiang / 茶 | chá | tea",
                      "猫 / māo / cat / 好 / hǎo xiang / 茶 / chá / tea", "猫 / māo / cat || 好 / hǎo xiang || 茶 / chá / tea"])
    func aHalfWrittenWordIsCompletedInEveryLayout(page: String) async throws {
        #expect(try await outcome(page).replacements == ["好像 · hǎoxiàng · to seem like; to look like"])
    }

    /// Writing under a note that is not a meaning of it stays a line of its own.
    @Test func aLineBelowIsNotTakenAsTheMeaning() async throws {
        #expect(try await outcome("给 / gěi / exam on Friday").cards.allSatisfy { !$0.contains("exam") })
    }

    @Test func pinyinEndsWhereTheHanziDo() {
        func end(_ hanzi: String, _ words: String) -> Int? {
            NoteGrouping.readingEnd(of: hanzi, in: words.split(separator: " ").map(String.init), vocabulary: .standard)
        }
        _ = Lexicon.shared
        #expect(end("你", "nǐ you") == 1)
        #expect(end("可以", "kě yǐ can") == 2)
        #expect(end("长", "cháng long") == 1, "long is what it means")
        #expect(end("好", "hǎo xiang") == nil, "好像")
        #expect(end("妈", "mā má") == nil, "a tone mark is never English")
        #expect(end("你", "nǐ") == nil)
    }
}
