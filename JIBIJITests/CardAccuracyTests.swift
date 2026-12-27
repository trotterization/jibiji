import CoreGraphics
import Foundation
import PencilKit
import Testing
@testable import JIBIJI

/// What two readers that agree produce for ordinary, correctly written notes: the student's own words kept as written, a
/// card that is not flagged for nothing, and no suggestion that calls right writing unreadable. The readings are typed in,
/// so these prove the logic after recognition, not handwriting accuracy.
@Suite("Correct notes stay correct", .serialized)
struct CardAccuracyTests {
    private struct Outcome {
        var note: ResolvedNote
        var line: RecognizedLine
        var card: FlashcardDraft?
    }

    private func read(_ hanzi: String, _ pinyin: String?, _ english: String?) throws -> Outcome {
        func field(_ text: String?, _ index: Int) -> NoteGrouping.Field? {
            text.map { .init(text: $0, cellText: $0, strokeIndices: [index], bounds: .zero) }
        }
        let entry = NoteGrouping.Entry(hanzi: field(hanzi, 0), pinyin: field(pinyin, 1), english: field(english, 2),
                                       arrangement: .sideBySide, uncertainty: [])
        var readings: [NoteEvidence.Reading] = []
        for engine in [NoteEvidence.Engine.pencilKit, .vision] {
            readings.append(.init(text: hanzi, engine: engine, scope: .cell, field: .hanzi))
            if let pinyin { readings.append(.init(text: pinyin, engine: engine, scope: .cell, field: .pinyin)) }
            if let english { readings.append(.init(text: english, engine: engine, scope: .cell, field: .english)) }
            readings.append(.init(text: [hanzi, pinyin, english].compactMap { $0 }.joined(separator: " "), engine: engine, scope: .entry))
        }
        let note = FieldResolver.resolve(entry: entry, readings: readings)
        let line = RecognizedLine(text: note.cleanText, bounds: CGRect(x: 0, y: 0, width: 300, height: 60), resolved: note)
        let lexicon = try #require(Lexicon.shared)
        return Outcome(note: note, line: line, card: FlashcardExtractor.extract(from: line, vocabulary: .standard, lexicon: lexicon))
    }

    private struct FixedLines: InkLineReader {
        var result: [RecognizedLine]
        func lines(in drawing: PKDrawing) async throws -> [RecognizedLine] { result }
    }

    @MainActor private func suggest(for line: RecognizedLine) async throws -> PageSuggestionModel {
        let lexicon = try #require(Lexicon.shared)
        let folder = FileManager.default.temporaryDirectory.appending(path: "accuracy-\(UUID().uuidString)")
        let model = PageSuggestionModel(pageID: "page-1", store: SuggestionStore(directory: folder), reader: FixedLines(result: [line]),
                                        vocabulary: StarterVocabulary(entries: StarterVocabulary.standard.entries, lexicon: lexicon))
        model.request(for: SyntheticInk.drawing(writing: "大人"))
        await model.task?.value
        return model
    }

    /// Three readers, three answers: nothing but the spelling tells them apart. The same ink has to give the same card each time.
    @Test(arguments: [(["morc", "more", "mare"], "more"), (["morc", "mare", "more"], "mare"), (["to fail", "ta fail", "fo fail"], "to fail"),
                      (["hause cat", "house cxt", "house cat"], "house cat")])
    func readersThatAllDifferAlwaysGiveTheSameEnglish(seen: [String], expected: String) {
        let entry = NoteGrouping.Entry(hanzi: .init(text: "矗", cellText: "矗", strokeIndices: [0], bounds: .zero),
                                       english: .init(text: seen[0], cellText: seen[0], strokeIndices: [1], bounds: .zero),
                                       arrangement: .sideBySide, uncertainty: [])
        let engines: [NoteEvidence.Engine] = [.pencilKit, .vision, .paddleServer]
        let readings = engines.flatMap { [NoteEvidence.Reading(text: "矗", engine: $0, scope: .cell, field: .hanzi)] }
            + zip(engines, seen).map { NoteEvidence.Reading(text: $1, engine: $0, scope: .cell, field: .english) }
        #expect(FieldResolver.resolve(entry: entry, readings: readings).english.value == expected)
    }

    // MARK: - Suggest

    @MainActor @Test(arguments: [("苹果", "píngguǒ", "apple"), ("猫", "māo", "cat"), ("老师", "lǎo shī", "teacher"),
                                 ("好像", "hǎoxiàng", "to seem like"), ("老师", "lǎoshī", "my piano teacher"), ("平安", "píng'ān", "safe and sound")])
    func aCompleteCorrectNoteIsNotCalledUnreadable(hanzi: String, pinyin: String, english: String) async throws {
        let model = try await suggest(for: read(hanzi, pinyin, english).line)
        #expect(model.pending.isEmpty, "offered \(model.pending.first?.annotationText ?? "")")
        guard case .message(let text) = model.status else { Issue.record("no message"); return }
        #expect(text.contains("nothing to add"), "says: \(text)")
    }

    @MainActor @Test func aNoteWithNoMeaningIsStillCompleted() async throws {
        let model = try await suggest(for: read("苹果", "píngguǒ", nil).line)
        let item = try #require(model.pending.first)
        #expect(item.candidate.gloss == "apple")
        #expect(!item.proposal.pinyinFromDictionary, "the Pinyin is the student's and right")
    }

    // MARK: - Pinyin that is really written

    @Test func everydaySyllablesAndErhuaAreValidPinyin() {
        for good in ["děi", "dei", "zhèi", "nǎr", "wánr", "diǎnr", "yìdiǎnr", "huār", "yíhuìr", "èr", "érzi", "dian3r"] {
            #expect(PinyinValidator.analyze(good).isValid, "\(good) should be valid")
        }
        // Without a tone mark a final r is English until the Hanzi says otherwise.
        for word in ["her", "for", "bar", "far", "car", "hair"] {
            #expect(!PinyinValidator.analyze(word).isValid, "\(word) is English")
            #expect(FieldValidation.kind(of: word) == .english)
        }
        #expect(PinyinValidator.analyze("dianr", erhua: true).isValid)
        #expect(!PinyinValidator.analyze("nǎrx").isValid)
        #expect(!PinyinValidator.analyze("rǎrr").isValid)
    }

    @Test(arguments: [("得", "děi", "must"), ("哪儿", "nǎr", "where"), ("一点儿", "yīdiǎnr", "a little"), ("玩儿", "wánr", "to play"), ("一点儿", "yi dianr", "a little")])
    func erhuaAndDeiReachTheCard(hanzi: String, pinyin: String, english: String) throws {
        let outcome = try read(hanzi, pinyin, english)
        #expect(outcome.note.pinyin.value == pinyin)
        #expect(outcome.note.pinyin.status == .confirmed)
        let card = try #require(outcome.card)
        #expect(card.back.hasSuffix(" — \(english)"))
        #expect(card.back.lowercased().contains("r — ") || hanzi == "得")
    }

    // MARK: - English as written

    @Test(arguments: [("认识", "rènshi", "to know; to recognize"), ("麻辣", "málà", "hot, spicy (food)"), ("预习", "yùxí", "to prepare?"),
                      ("负责", "fùzé", "responsible for?"), ("平安", "píng'ān", "safe and well")])
    func englishKeepsItsPunctuation(hanzi: String, pinyin: String, english: String) throws {
        let outcome = try read(hanzi, pinyin, english)
        #expect(outcome.note.english.value == english)
        #expect(outcome.note.english.status == .confirmed, "the same words read twice agree")
        #expect(try #require(outcome.card).back.hasSuffix(" — \(english)"))
    }

    @Test func strayMarksAroundEnglishAreStillDropped() {
        #expect(FieldValidation.writtenEnglish("- market~") == "market")
        #expect(FieldValidation.writtenEnglish("· to know;") == "to know")
        #expect(FieldValidation.writtenEnglish("spicy (food") == "spicy food")
        #expect(FieldValidation.writtenEnglish(") hot, spicy (food)") == "hot, spicy (food)")
        #expect(FieldValidation.writtenEnglish("farmers' market.") == "farmers' market")
        #expect(FieldValidation.writtenEnglish("where？") == "where？")
        #expect(FieldValidation.writtenEnglish("~ - ;") == "")
    }

    @Test func aSlipInPunctuatedEnglishIsStillRespelled() {
        #expect(FieldResolver.respelled("to seen like; to look like", toMatch: ["to seem like; to look like"]) == "to seem like; to look like")
    }

    // MARK: - What a card asks the student to check

    @Test(arguments: [("苹果", "píngguǒ", "apple"), ("猫", "māo", "cat"), ("老师", "lǎo shī", "teacher"), ("你好", "nǐ hǎo", "hello"),
                      ("认识", "rènshi", "to know; to recognize"), ("认识", "rènshi", "to recognize"), ("银行", "yínháng", "Bank"),
                      ("电脑", "diànnǎo", "computer"), ("喜欢", "xǐhuan", "to like"), ("喜欢", "xǐhuan", "like"), ("平安", "píng'ān", "safe and sound"),
                      ("负责", "fùzé", "to be responsible for")])
    func aCorrectNoteNeedsNoReview(hanzi: String, pinyin: String, english: String) throws {
        let outcome = try read(hanzi, pinyin, english)
        let card = try #require(outcome.card)
        #expect(!card.needsReview, "\(card.back): \(outcome.note)")
        #expect(!card.filled, "\(card.back)")
    }

    private static let doubtful: [(String, String?, String?)] = [
        ("苹果", "píngguǒ", "pear"), ("苹果", "pingguo", "apple"), ("苹果", "pīngguǒ", "apple"), ("苹果", "píngguǒ", "apple?"),
        ("苹果", nil, "apple"), ("苹果", "píngguǒ", nil), ("老师", "lǎoshī", "the"),
    ]

    @Test(arguments: doubtful)
    func anythingFilledWrongOrUnknownStillNeedsReview(hanzi: String, pinyin: String?, english: String?) throws {
        #expect(try #require(try read(hanzi, pinyin, english).card).needsReview)
    }

    @Test func apostrophesInPinyinAreTheStudentsSpelling() throws {
        let card = try #require(try read("平安", "píng'ān", "safe").card)
        #expect(card.back == "píng'ān — safe")
        #expect(!card.filled)
    }
}
