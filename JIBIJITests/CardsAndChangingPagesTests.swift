import CoreGraphics
import Foundation
import PencilKit
import Testing
@testable import JIBIJI

/// Reads only when told to, so things can happen during a read.
private actor Gate {
    private var open = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func wait() async { if open { return }; await withCheckedContinuation { waiters.append($0) } }
    func release() { open = true; waiters.forEach { $0.resume() }; waiters = [] }
}
private struct GatedLines: InkLineReader {
    let gate: Gate
    let result: [RecognizedLine]
    func lines(in drawing: PKDrawing) async throws -> [RecognizedLine] { await gate.wait(); return result }
}

@MainActor
@Suite("Cards and changing pages")
final class CardsAndChangingPagesTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "CardsAndChangingPagesTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    lazy var store = NoteStore(directory: directory)
    deinit { try? FileManager.default.removeItem(at: directory) }
    let hello = SyntheticInk.drawing(writing: "大人", origin: CGPoint(x: 100, y: 100))
    let other = SyntheticInk.drawing(writing: "十一", origin: CGPoint(x: 100, y: 100))
    let below = SyntheticInk.drawing(writing: "十一", origin: CGPoint(x: 100, y: 600))
    func both(_ p: PKDrawing...) -> PKDrawing { PKDrawing(strokes: p.flatMap(\.strokes)) }
    func deck(_ line: String) throws -> PageFlashcards {
        let d = PageFlashcards(pageID: "page-1", store: store)
        d.inkChanged(hello)
        d.merge(lines: [RecognizedLine(text: line, bounds: hello.bounds)], digest: d.currentDigest!)
        d.approve(d.cards[0].id)
        return d
    }

    @Test func aNewWordWrittenTwiceIsOneCard() throws {
        let d = PageFlashcards(pageID: "page-1", store: store)
        d.inkChanged(both(hello, below))
        let w = "你好 nǐ hǎo hello"
        d.merge(lines: [RecognizedLine(text: w, bounds: hello.bounds), RecognizedLine(text: w, bounds: below.bounds)], digest: d.currentDigest!)
        d.merge(lines: [RecognizedLine(text: w, bounds: hello.bounds), RecognizedLine(text: w, bounds: below.bounds)], digest: d.currentDigest!)
        #expect(d.cards.count == 1)
    }

    @Test func anotherWordInTheSamePlaceLeavesTheApprovedCard() throws {
        let d = try deck("你好 nǐ hǎo hello")
        d.inkChanged(PKDrawing()); d.inkChanged(other)
        d.merge(lines: [RecognizedLine(text: "谢谢 xiè xie thanks", bounds: other.bounds)], digest: d.currentDigest!)
        #expect(d.cards.contains { $0.front == "你好" })
    }

    @Test func anotherWordInTheSamePlaceLeavesAKeptCard() throws {
        let d = try deck("你好 nǐ hǎo hello")
        d.inkChanged(PKDrawing())
        d.keep(d.cards[0].id); d.approve(d.cards[0].id)
        d.inkChanged(other)
        d.merge(lines: [RecognizedLine(text: "谢谢 xiè xie thanks", bounds: other.bounds)], digest: d.currentDigest!)
        #expect(d.cards.contains { $0.front == "你好" })
    }

    @Test func anotherWordInAnEditedCardsPlaceGetsItsOwnCard() throws {
        let d = try deck("你好 nǐ hǎo hello")
        d.edit(d.cards[0].id, front: "你好", back: "nǐ hǎo — hi there, my words")
        d.inkChanged(other)
        for _ in 0..<2 { d.merge(lines: [RecognizedLine(text: "谢谢 xiè xie thanks", bounds: other.bounds)], digest: d.currentDigest!) }
        #expect(d.cards.contains { $0.front == "谢谢" })
    }

    func note(_ g: String = "hello", ids: [String]? = nil) -> AcceptedAnnotation {
        AcceptedAnnotation(id: UUID(), text: "你好 · nǐ hǎo · \(g)", edited: false, anchor: hello.bounds, recognizedText: "你好",
                           hanzi: "你好", pinyin: "nǐ hǎo", gloss: g, sourceStrokeIDs: ids)
    }

    @Test func aKeptCardStaysAfterItsAcceptedNoteIsErased() throws {
        let d = PageFlashcards(pageID: "page-1", store: store)
        d.inkChanged(both(hello, below))
        let n = note(ids: hello.strokes.map(InkSelection.identity))
        d.merge(lines: [RecognizedLine(text: "你好", bounds: hello.bounds)], digest: d.currentDigest!, corrections: [n], drawing: both(hello, below))
        d.approve(d.cards[0].id)
        d.inkChanged(below)
        d.keep(d.cards[0].id); d.approve(d.cards[0].id)
        #expect(d.approvedCurrent.count == 1)
        d.merge(lines: [RecognizedLine(text: "谢谢 xiè xie thanks", bounds: below.bounds)], digest: d.currentDigest!)
        #expect(d.approvedCurrent.count == 1)
    }

    @Test func undoingAnAcceptDuringAReadFlagsTheCard() async throws {
        let gate = Gate()
        let page = NotePageModel(pageID: "page-1", store: store, lineReader: GatedLines(gate: gate, result: [RecognizedLine(text: "负责", bounds: hello.bounds)]))
        page.drawingDidChange(hello)
        page.suggestions.request(for: page.drawing)
        await gate.release(); await page.suggestions.task?.value
        let gate2 = Gate()
        let deck = PageFlashcards(pageID: "page-1", store: store, reader: GatedLines(gate: gate2, result: [RecognizedLine(text: "负责", bounds: hello.bounds)]))
        deck.inkChanged(page.drawing)
        try #require(!page.suggestions.pending.isEmpty)
        page.suggestions.accept(page.suggestions.pending[0].id)
        page.suggestions.onNotesChanged = { deck.notesChanged(page.suggestions.annotations, drawing: page.drawing) }
        let t = deck.refresh(from: page.drawing, annotations: page.suggestions.annotations)
        page.suggestions.undoLastAccept()
        await gate2.release(); await t.value
        #expect(!deck.cards.contains { $0.correction != nil && !$0.needsReview })
    }

    @Test func acceptingDuringAReadKeepsTheStudentsWords() async throws {
        let gate = Gate()
        let page = NotePageModel(pageID: "page-1", store: store, lineReader: GatedLines(gate: gate, result: [RecognizedLine(text: "负责 fùzé", bounds: hello.bounds)]))
        page.drawingDidChange(both(hello, below))
        page.suggestions.request(for: page.drawing)
        await gate.release(); await page.suggestions.task?.value
        let gate2 = Gate()
        let lines = [RecognizedLine(text: "负责 fùzé", bounds: hello.bounds), RecognizedLine(text: "谢谢 xiè xie thanks", bounds: below.bounds)]
        let deck = PageFlashcards(pageID: "page-1", store: store, reader: GatedLines(gate: gate2, result: lines))
        deck.inkChanged(page.drawing)
        deck.merge(lines: lines, digest: deck.currentDigest!)
        page.suggestions.onNotesChanged = { deck.notesChanged(page.suggestions.annotations, drawing: page.drawing) }
        let t = deck.refresh(from: page.drawing, annotations: page.suggestions.annotations)
        try #require(!page.suggestions.pending.isEmpty)
        page.suggestions.accept(page.suggestions.pending[0].id, editedText: "负责 · fùzé · my own words")
        await gate2.release(); await t.value
        #expect(deck.cards.contains { $0.back.contains("my own words") && $0.correction != nil })
        #expect(deck.cards.filter { $0.front == "负责" }.count == 1)
    }

    @Test func aSmallNoteInsideABigOneLeavesTheBigOnesCard() throws {
        // A big note's box, with a small note in its margin. The big note's ink never changes.
        let big = SyntheticInk.drawing(writing: "大人", origin: CGPoint(x: 100, y: 100), glyphSize: 200)
        let small = SyntheticInk.drawing(writing: "一", origin: CGPoint(x: big.bounds.midX - 15, y: big.bounds.minY + 5), glyphSize: 30)
        let d = PageFlashcards(pageID: "page-1", store: store)
        d.inkChanged(both(big, small))
        d.merge(lines: [RecognizedLine(text: "你好 nǐ hǎo hello", bounds: big.bounds)], digest: d.currentDigest!)
        d.approve(d.cards[0].id)
        d.merge(lines: [RecognizedLine(text: "谢谢 xiè xie thanks", bounds: small.bounds), RecognizedLine(text: "你好 nǐ hǎo greetings", bounds: big.bounds)], digest: d.currentDigest!)
        #expect(d.approvedCurrent.map(\.front) == ["你好"])
    }

    @Test func aNoteWrittenOnDuringAReadKeepsItsCard() async throws {
        let big = SyntheticInk.drawing(writing: "大人", origin: CGPoint(x: 100, y: 100), glyphSize: 200)
        let small = SyntheticInk.drawing(writing: "一", origin: CGPoint(x: big.bounds.minX + 5, y: big.bounds.minY + 5), glyphSize: 20)
        let page = both(big, small)
        let gate = Gate()
        let lines = [RecognizedLine(text: "你好 nǐ hǎo hello", bounds: big.bounds), RecognizedLine(text: "谢谢 xiè xie thanks", bounds: small.bounds)]
        let d = PageFlashcards(pageID: "page-1", store: store, reader: GatedLines(gate: gate, result: lines))
        d.inkChanged(page)
        d.merge(lines: [lines[0]], digest: d.currentDigest!)
        d.approve(d.cards[0].id)
        let t = d.refresh(from: page)
        let far = SyntheticInk.drawing(writing: "一", origin: CGPoint(x: big.bounds.maxX - 40, y: big.bounds.maxY - 40), glyphSize: 30)
        let after = both(page, far)
        let added = InkSelection.additions(from: page, to: after)
        d.inkChanged(after, added: added)
        await gate.release(); await t.value
        #expect(d.cards.contains { $0.front == "你好" })
    }

    @Test func reusingAWipedPageKeepsItsApprovedCards() throws {
        // Two approved words; the page is wiped and used for two other words.
        let d = PageFlashcards(pageID: "page-1", store: store)
        d.inkChanged(both(hello, below))
        d.merge(lines: [RecognizedLine(text: "你好 nǐ hǎo hello", bounds: hello.bounds), RecognizedLine(text: "谢谢 xiè xie thanks", bounds: below.bounds)], digest: d.currentDigest!)
        d.cards.forEach { d.approve($0.id) }
        let a = SyntheticInk.drawing(writing: "一大", origin: CGPoint(x: 110, y: 105)), b = SyntheticInk.drawing(writing: "大", origin: CGPoint(x: 100, y: 600))
        d.inkChanged(PKDrawing()); d.inkChanged(both(a, b))
        d.merge(lines: [RecognizedLine(text: "电脑 diàn nǎo computer", bounds: a.bounds), RecognizedLine(text: "学习 xué xí to study", bounds: b.bounds)], digest: d.currentDigest!)
        #expect(d.cards.contains { $0.front == "你好" })
    }


    @Test func redoOfAReplaceDuringARead() async throws {
        let n1 = SyntheticInk.drawing(writing: "大人", origin: CGPoint(x: 100, y: 100))
        let n2 = SyntheticInk.drawing(writing: "大人大人", origin: CGPoint(x: 100, y: 600))
        let mark = SyntheticInk.drawing(writing: "一", origin: CGPoint(x: n1.bounds.midX, y: 90), glyphSize: 20)
        let ids = { (d: PKDrawing) in Set(d.strokes.map(InkSelection.identity)) }
        // A note completed in place, whose added mark was undone (its receipt stays).
        let note = AcceptedAnnotation(id: UUID(), text: "大人 · dà ren · adult", edited: false, anchor: n1.bounds.union(mark.bounds), recognizedText: "大人",
                                      hanzi: "大人", pinyin: "dà ren", gloss: "adult",
                                      replacement: InkReplacement(originalInk: PKDrawing().dataRepresentation(), originalIndices: [],
                                                                  replacementStrokeIDs: ids(mark), keptStrokeIDs: ids(n1)))
        try SuggestionStore(directory: store.directory).save([note], pageID: "page-1")
        var line = RecognizedLine(text: "负责", bounds: n2.bounds, resolved: ResolvedNote(hanzi: .init(value: "负责", status: .confirmed), pinyin: .absent, english: .absent, diagnostics: []))
        line.strokeIndices = Array(n1.strokes.count..<(n1.strokes.count + n2.strokes.count))
        let gate = Gate()
        let page = NotePageModel(pageID: "page-1", store: store, autosaveDelay: .seconds(60), lineReader: GatedLines(gate: gate, result: [line]))
        let undone = PKDrawing(strokes: n1.strokes + n2.strokes)
        page.drawingDidChange(undone)
        let t = page.flashcards.refresh(from: page.drawing, annotations: page.suggestions.annotations)
        page.drawingDidChange(PKDrawing(strokes: undone.strokes + mark.strokes))   // native Redo
        await gate.release(); await t.value
        // The read is dropped; whatever is offered must stand on whole notes.
        #expect(page.flashcards.status == .idle)
        #expect(page.suggestions.pending.allSatisfy { $0.sourceStrokeIDs == ids(n2) })
    }

    @Test func aKeptDraftIsNotTakenByAnotherWord() throws {
        let d = try deck("你好 nǐ hǎo hello")
        d.inkChanged(PKDrawing())
        d.keep(d.cards[0].id)
        d.inkChanged(other)
        d.merge(lines: [RecognizedLine(text: "谢谢 xiè xie thanks", bounds: other.bounds)], digest: d.currentDigest!)
        #expect(Set(d.cards.map(\.front)) == ["你好", "谢谢"])
    }

    @Test func theSameHanziReadAnotherWayIsAnotherWord() throws {
        let d = try deck("长 cháng long")
        d.inkChanged(other)
        d.merge(lines: [RecognizedLine(text: "长 zhǎng to grow", bounds: other.bounds)], digest: d.currentDigest!)
        #expect(d.cards.map(\.back) == ["cháng — long", "zhǎng — to grow"])
    }

    @Test(arguments: [false, true])
    func aKeptCardStaysApprovedWhileItsNoteStands(edited: Bool) throws {
        let d = PageFlashcards(pageID: "page-1", store: store)
        let n = note(ids: hello.strokes.map(InkSelection.identity))
        d.inkChanged(hello)
        d.merge(lines: [RecognizedLine(text: "你好", bounds: hello.bounds)], digest: d.currentDigest!, corrections: [n], drawing: hello)
        if edited { d.edit(d.cards[0].id, front: "你好", back: "nǐ hǎo — hello there") }
        let back = d.cards[0].back
        d.approve(d.cards[0].id)
        let now = both(hello, SyntheticInk.drawing(writing: "一", origin: CGPoint(x: 150, y: 110), glyphSize: 40))
        d.inkChanged(now)
        d.keep(d.cards[0].id)
        d.approve(d.cards[0].id)
        d.merge(lines: [RecognizedLine(text: "你好", bounds: hello.bounds)], digest: d.currentDigest!, corrections: [n], drawing: now)
        d.notesChanged([n], drawing: now)
        #expect(d.approvedCurrent.map(\.back) == [back])
        // And still when the note itself is undone.
        d.notesChanged([], drawing: now)
        #expect(d.approvedCurrent.map(\.back) == [back])
    }
}
