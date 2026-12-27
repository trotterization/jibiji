import CoreGraphics
import Foundation
import PencilKit
import Testing
@testable import JIBIJI

/// What happens to a page's cards as the page goes on being written, and studying and exporting them.
@MainActor
@Suite("Cards over time")
final class CardLifeTests {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "CardLifeTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    lazy var store = NoteStore(directory: directory)

    deinit { try? FileManager.default.removeItem(at: directory) }

    private let hello = SyntheticInk.drawing(writing: "大人", origin: CGPoint(x: 100, y: 100))
    private let below = SyntheticInk.drawing(writing: "十一", origin: CGPoint(x: 100, y: 600))
    private var helloLine: RecognizedLine { RecognizedLine(text: "你好 nǐ hǎo hello", bounds: hello.bounds) }

    private func drawing(_ parts: PKDrawing...) -> PKDrawing { PKDrawing(strokes: parts.flatMap(\.strokes)) }

    private func deckWithApprovedCard() throws -> PageFlashcards {
        let deck = PageFlashcards(pageID: "page-1", store: store)
        deck.inkChanged(hello)
        deck.merge(lines: [helloLine], digest: try #require(deck.currentDigest))
        deck.approve(try #require(deck.cards.first).id)
        #expect(deck.approvedCurrent.count == 1)
        return deck
    }

    // MARK: - Writing elsewhere

    @Test func writingElsewhereKeepsAnApprovedCard() throws {
        let deck = try deckWithApprovedCard()
        let more = drawing(hello, below)
        deck.inkChanged(more)
        #expect(deck.approvedCurrent.count == 1)
        #expect(deck.staleCount == 0)
        // Reading the page again adds the new note's card and leaves the approval alone.
        deck.merge(lines: [helloLine, RecognizedLine(text: "谢谢 xiè xie thanks", bounds: below.bounds)], digest: try #require(deck.currentDigest))
        #expect(deck.approvedCurrent.map(\.front) == ["你好"])
        #expect(deck.currentDrafts.map(\.front) == ["谢谢"])
        // And after a relaunch.
        let reopened = PageFlashcards(pageID: "page-1", store: store)
        reopened.inkChanged(more)
        #expect(reopened.approvedCurrent.map(\.front) == ["你好"])
    }

    @Test func changingTheNotesOwnInkStillNeedsAnotherApproval() throws {
        let extra = SyntheticInk.drawing(writing: "一", origin: CGPoint(x: hello.bounds.midX - 30, y: hello.bounds.midY - 30), glyphSize: 60)
        for changed in [PKDrawing(strokes: Array(hello.strokes.dropLast())), drawing(hello, extra), PKDrawing()] {
            let deck = try deckWithApprovedCard()
            deck.inkChanged(changed)
            #expect(deck.approvedCurrent.isEmpty)
            #expect(deck.staleCount == 1)
            deck.merge(lines: [helloLine], digest: try #require(deck.currentDigest))
            #expect(deck.approvedCurrent.isEmpty && deck.currentDrafts.count == 1)
            // Undoing the change before reading again would have been fine; now it needs approval either way.
            deck.inkChanged(hello)
            #expect(deck.approvedCurrent.isEmpty)
            try FileManager.default.removeItem(at: directory)
        }
    }

    @Test func undoingAChangeToTheNoteBringsTheCardBack() throws {
        let deck = try deckWithApprovedCard()
        deck.inkChanged(PKDrawing(strokes: Array(hello.strokes.dropLast())))
        #expect(deck.approvedCurrent.isEmpty)
        deck.inkChanged(hello)
        #expect(deck.approvedCurrent.count == 1)
    }

    @Test func anArrowThatPassesByIsNotPartOfTheNote() throws {
        let deck = try deckWithApprovedCard()
        let start = CGPoint(x: hello.bounds.maxX - 4, y: hello.bounds.midY)
        let points = (0..<40).map { PKStrokePoint(location: CGPoint(x: start.x + CGFloat($0) * 10, y: start.y + CGFloat($0) * 10), timeOffset: Double($0) / 60,
                                                  size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2) }
        let arrow = PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSince1970: 0)))
        deck.inkChanged(PKDrawing(strokes: hello.strokes + [arrow]))
        #expect(deck.approvedCurrent.count == 1)
    }

    @Test func cardsSavedBeforeThisStillFollowTheWholePage() throws {
        let deck = try deckWithApprovedCard()
        let url = PageFlashcards.fileURL(pageID: "page-1", store: store)
        var file = try JSONDecoder().decode(PageFlashcardFile.self, from: Data(contentsOf: url))
        #expect(file.cards[0].sourceDigest != nil)
        file.cards[0].sourceDigest = nil
        try JSONEncoder().encode(file).write(to: url)
        let old = PageFlashcards(pageID: "page-1", store: store)
        old.inkChanged(hello)
        #expect(old.approvedCurrent.count == 1)
        old.inkChanged(drawing(hello, below))
        #expect(old.approvedCurrent.isEmpty)
        withExtendedLifetime(deck) {}
    }

    // MARK: - Accepted notes

    @Test func removingAnAcceptedNoteFlagsItsDraftCard() throws {
        let page = NotePageModel(pageID: "page-1", store: store, lineReader: NoLines())
        page.drawingDidChange(hello)
        let note = AcceptedAnnotation(id: UUID(), text: "你好 · nǐ hǎo · hello", edited: false, anchor: hello.bounds, recognizedText: "你好",
                                      hanzi: "你好", pinyin: "nǐ hǎo", gloss: "hello")
        page.flashcards.merge(lines: [RecognizedLine(text: "你好", bounds: hello.bounds)], digest: try #require(page.flashcards.currentDigest), corrections: [note])
        #expect(page.flashcards.cards.first?.needsReview == false)
        page.flashcards.notesChanged([], drawing: page.drawing)
        #expect(page.flashcards.cards.first?.needsReview == true)
        #expect(page.flashcards.readyDrafts.isEmpty)
    }

    private struct NoLines: InkLineReader { func lines(in drawing: PKDrawing) async throws -> [RecognizedLine] { [] } }

    // MARK: - Keys, approving and exporting

    @Test func punctuationDoesNotMakeASecondCard() throws {
        // The card's stored key is from when English lost its punctuation.
        let deck = PageFlashcards(pageID: "page-1", store: store)
        deck.inkChanged(hello)
        deck.merge(lines: [RecognizedLine(text: "认识 rèn shi to know to recognize", bounds: hello.bounds)], digest: try #require(deck.currentDigest))
        let reopened = PageFlashcards(pageID: "page-1", store: store)
        reopened.inkChanged(hello)
        let added = reopened.merge(lines: [RecognizedLine(text: "认识 rèn shi to know; to recognize", bounds: hello.bounds)], digest: try #require(reopened.currentDigest))
        #expect(added == 0 && reopened.cards.count == 1)
        #expect(PageFlashcards.dedupeKey(front: "好", back: "hǎo — good", kind: .vocabulary) != PageFlashcards.dedupeKey(front: "好", back: "hào — good", kind: .vocabulary))
    }

    @Test func approvingAllTakesOnlyCardsWithNothingToCheck() throws {
        let deck = PageFlashcards(pageID: "page-1", store: store)
        deck.inkChanged(drawing(hello, below))
        deck.merge(lines: [RecognizedLine(text: "负责 fùzé to be responsible for", bounds: hello.bounds),
                           RecognizedLine(text: "电脑 dianao computer", bounds: below.bounds)], digest: try #require(deck.currentDigest))
        #expect(deck.readyDrafts.map(\.front) == ["负责"])
        deck.approveReady()
        #expect(deck.approvedCurrent.map(\.front) == ["负责"])
        #expect(deck.currentDrafts.map(\.front) == ["电脑"])
    }

    private func card(_ front: String, _ back: String) -> PageFlashcard {
        PageFlashcard(id: UUID(), front: front, back: back, kind: .vocabulary, sourceText: front, needsReview: false,
                      sourceBounds: .zero, inkDigest: "x", status: .approved, edited: false)
    }

    @Test func theSameRowIsExportedOnce() {
        let text = PageFlashcards.quizletText(for: [card("好", "hǎo — good"), card("好", "hǎo — good "), card("好", "hào — to like")])
        #expect(text == "好\thǎo — good\n好\thào — to like")
    }

    @Test func theExportIsNamedAfterThePage() {
        #expect(PageFlashcards.exportName(title: "Lesson 5: 复习/预习") == "Lesson 5 复习 预习 cards")
        #expect(PageFlashcards.exportName(title: " ../.. ") == "Cards")
        #expect(PageFlashcards.exportName(title: "Page 2") == "Page 2 cards")
    }

    // MARK: - Study

    @Test func aStudyPassGoesThroughTheDeckAndRepeatsWhatWasMissed() {
        let deck = [card("一", "yī — one"), card("二", "èr — two"), card("三", "sān — three")]
        var study = StudySession(cards: deck)
        #expect(study.question == "一" && study.answer == "yī — one" && !study.canGoBack)
        study.flip()
        #expect(study.isFlipped)
        study.mark(known: true)
        #expect(study.question == "二" && !study.isFlipped, "the next card starts on its question")
        study.mark(known: false)
        study.previous()
        #expect(study.question == "二")
        study.mark(known: false)
        study.mark(known: true)
        #expect(study.isFinished && study.current == nil)
        #expect(study.missed.map(\.front) == ["二"])
        study.studyMissed()
        #expect(study.cards.map(\.front) == ["二"] && !study.isFinished && study.missed.isEmpty)
        study.mark(known: true)
        study.studyMissed()
        #expect(study.isFinished, "nothing was missed, so there is nothing to repeat")
    }

    @Test func englishFirstAndShuffle() {
        var study = StudySession(cards: (0..<20).map { card("字\($0)", "zì — word \($0)") })
        study.setStartsWithBack(true)
        #expect(study.question == "zì — word 0" && study.answer == "字0")
        let before = study.cards
        study.mark(known: false)
        study.shuffle()
        #expect(study.index == 0 && study.missed.isEmpty && study.startsWithBack)
        #expect(Set(study.cards.map(\.id)) == Set(before.map(\.id)))
        #expect(study.cards != before)
        var empty = StudySession(cards: [])
        empty.mark(known: true); empty.flip(); empty.previous()
        #expect(!empty.isFinished && empty.current == nil)
    }
}
