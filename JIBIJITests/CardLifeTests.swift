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

    // MARK: - The same note, finished or corrected later

    private let fuze = SyntheticInk.drawing(writing: "大人", origin: CGPoint(x: 100, y: 100))
    private let english = SyntheticInk.drawing(writing: "十一", origin: CGPoint(x: 480, y: 100))

    private func read(_ text: String, _ ink: PKDrawing, into deck: PageFlashcards) throws {
        deck.inkChanged(ink)
        deck.merge(lines: [RecognizedLine(text: text, bounds: ink.bounds)], digest: try #require(deck.currentDigest))
    }

    @Test func finishingANoteUpdatesItsCard() throws {
        let deck = PageFlashcards(pageID: "page-1", store: store)
        try read("负责 fùzé to be responsible for", fuze, into: deck)
        deck.approve(try #require(deck.cards.first).id)
        try read("负责 fùzé in charge", drawing(fuze, english), into: deck)
        #expect(deck.cards.count == 1)
        #expect(deck.approvedCurrent.isEmpty, "it says something else now, so it is approved again")
        #expect(deck.currentDrafts.first?.back.contains("in charge") == true)
    }

    @Test func finishingANoteKeepsTheStudentsOwnWording() throws {
        let deck = PageFlashcards(pageID: "page-1", store: store)
        try read("负责 fùzé to be responsible for", fuze, into: deck)
        let id = try #require(deck.cards.first).id
        deck.edit(id, front: "负责", back: "fùzé — my words")
        deck.approve(id)
        try read("负责 fùzé in charge", drawing(fuze, english), into: deck)
        #expect(deck.cards.map(\.back) == ["fùzé — my words"])
        #expect(deck.currentDrafts.first?.needsReview == true && deck.staleCount == 0)
    }

    @Test func theSameInkReadAnotherWayLeavesACheckedCardAlone() throws {
        let deck = PageFlashcards(pageID: "page-1", store: store)
        try read("负责 fùzé to be responsible for", fuze, into: deck)
        deck.approve(try #require(deck.cards.first).id)
        try read("负责 fùzé in charge", fuze, into: deck)
        #expect(deck.cards.count == 1 && deck.approvedCurrent.first?.back.contains("responsible") == true)
    }

    @Test func aMarkFromTheNextLineDoesNotTouchTheNoteAbove() throws {
        for gap in [2.0, 6.0, 12.0] {
            let deck = try deckWithApprovedCard()
            let mark = SyntheticInk.drawing(writing: "一", origin: CGPoint(x: hello.bounds.midX, y: 0), glyphSize: 8)
            let placed = mark.transformed(using: CGAffineTransform(translationX: 0, y: hello.bounds.maxY + gap - mark.bounds.minY))
            deck.inkChanged(drawing(hello, placed))
            #expect(deck.approvedCurrent.count == 1, "\(gap) pt below")
            try FileManager.default.removeItem(at: directory)
        }
    }

    @Test func anUncheckedCardTakesTheCorrectedReading() throws {
        let deck = PageFlashcards(pageID: "page-1", store: store)
        try read("负责 fùzé to be responsible for?", fuze, into: deck)
        try read("负责 fùzé to be responsible for", PKDrawing(strokes: Array(fuze.strokes.dropLast())), into: deck)
        #expect(deck.cards.count == 1)
        #expect(deck.cards.first?.back.hasSuffix("?") == false)
        #expect(deck.cards.first?.needsReview == false)
    }

    @Test func anOutOfDateCardCanBeKept() throws {
        for left in [PKDrawing(strokes: Array(hello.strokes.dropLast())), below] {
            let deck = try deckWithApprovedCard()
            let id = deck.cards[0].id
            deck.inkChanged(left)
            #expect(deck.staleCount == 1)
            deck.keep(id)
            #expect(deck.staleCount == 0 && deck.currentDrafts.map(\.id) == [id], "kept, and approved again by the student")
            deck.approve(id)
            // Also after more writing elsewhere and a relaunch.
            let more = drawing(left, SyntheticInk.drawing(writing: "一", origin: CGPoint(x: 100, y: 1500)))
            let reopened = PageFlashcards(pageID: "page-1", store: store)
            reopened.inkChanged(more)
            #expect(reopened.approvedCurrent.map(\.id) == [id])
            try FileManager.default.removeItem(at: directory)
        }
    }

    // MARK: - Writing on while the page is read

    private struct SlowLines: InkLineReader {
        let result: [RecognizedLine]
        func lines(in drawing: PKDrawing) async throws -> [RecognizedLine] {
            try await Task.sleep(for: .milliseconds(150))
            return result
        }
    }

    private func page(reading lines: [RecognizedLine]) -> NotePageModel {
        NotePageModel(pageID: "page-1", store: store, autosaveDelay: .seconds(60), lineReader: SlowLines(result: lines))
    }

    private var twoNotes: [RecognizedLine] {
        [RecognizedLine(text: "负责", bounds: hello.bounds), RecognizedLine(text: "预习", bounds: below.bounds)]
    }

    @Test func writingOnKeepsSuggestionsForOtherNotes() async throws {
        let page = page(reading: twoNotes)
        let ink = drawing(hello, below)
        page.drawingDidChange(ink)
        page.suggestions.request(for: page.drawing)
        // A new note while the page is read, far from both.
        let third = SyntheticInk.drawing(writing: "一", origin: CGPoint(x: 100, y: 1500))
        page.drawingDidChange(drawing(ink, third))
        #expect(page.suggestions.status == .checking)
        await page.suggestions.task?.value
        #expect(Set(page.suggestions.pending.map(\.recognizedText)) == ["负责", "预习"])
        let first = try #require(page.suggestions.pending.first { $0.recognizedText == "负责" }).id

        // Then the next word of the second note: only that note's suggestion goes.
        let next = SyntheticInk.drawing(writing: "一", origin: CGPoint(x: below.bounds.maxX + 20, y: 600))
        page.drawingDidChange(drawing(ink, third, next))
        #expect(page.suggestions.pending.map(\.id) == [first])
        page.suggestions.accept(first)
        #expect(page.suggestions.annotations.count == 1, "it can still be accepted")

        // An erase drops everything, as before.
        page.suggestions.request(for: page.drawing)
        page.drawingDidChange(ink)
        #expect(page.suggestions.status == .idle)
    }

    @Test func writingOnANoteWhileItIsReadDropsWhatWasRead() async throws {
        let page = page(reading: [twoNotes[0]])
        page.drawingDidChange(hello)
        page.suggestions.request(for: page.drawing)
        page.drawingDidChange(drawing(hello, SyntheticInk.drawing(writing: "一", origin: CGPoint(x: hello.bounds.maxX + 20, y: 100))))
        await page.suggestions.task?.value
        #expect(page.suggestions.pending.isEmpty)
        #expect(page.suggestions.status == .message("That writing changed while it was being read. Ask again."))
    }

    @Test func writingOnDoesNotStopCards() async throws {
        let page = page(reading: [helloLine])
        page.drawingDidChange(hello)
        page.flashcards.refresh(from: page.drawing)
        page.drawingDidChange(drawing(hello, below))
        await page.flashcards.task?.value
        #expect(page.flashcards.currentDrafts.map(\.front) == ["你好"])
        #expect(page.flashcards.staleCount == 0)
        // An undo of the note itself does.
        page.flashcards.refresh(from: page.drawing)
        page.drawingDidChange(below)
        #expect(page.flashcards.status == .idle)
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
        study.restart()
        #expect(study.cards.map(\.front) == ["一", "二", "三"], "Start Over is the whole deck")
    }

    @Test func englishFirstAndShuffle() {
        var study = StudySession(cards: (0..<20).map { card("字\($0)", "zì — word \($0)") })
        study.setStartsWithBack(true)
        #expect(study.question == "word 0" && study.answer == "字0\nzì", "the Pinyin is part of the answer")
        let before = study.cards
        study.mark(known: false)
        study.shuffle()
        #expect(study.index == 0 && study.missed.isEmpty && study.startsWithBack)
        #expect(Set(study.cards.map(\.id)) == Set(before.map(\.id)))
        #expect(study.cards != before)
        for (back, question, answer) in [("hǔ tóu shé wěi strong start, weak finish", "strong start, weak finish", "字\nhǔ tóu shé wěi"),
                                         ("a long time — years", "a long time — years", "字"), ("she is kind", "she is kind", "字")] {
            var one = StudySession(cards: [card("字", back)])
            one.setStartsWithBack(true)
            #expect(one.question == question && one.answer == answer)
        }
        // Pinyin with no tone marks is still Pinyin when it spells the Hanzi.
        for (front, back, question) in [("吗", "ma — question particle", "question particle"), ("他", "ta — he", "he")] {
            var one = StudySession(cards: [card(front, back)])
            one.setStartsWithBack(true)
            #expect(one.question == question && one.answer.hasPrefix(front + "\n"))
        }
        var empty = StudySession(cards: [])
        empty.mark(known: true); empty.flip(); empty.previous()
        #expect(!empty.isFinished && empty.current == nil)
    }
}
