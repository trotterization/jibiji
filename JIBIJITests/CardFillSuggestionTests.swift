import Foundation
import PencilKit
import Testing
@testable import JIBIJI

/// Issue #30: what a card fills in from the dictionary is shown on the page as a suggestion, and an accepted note drives its card.
@MainActor
@Suite("Card fills on the page")
struct CardFillSuggestionTests {
    private struct Reader: InkLineReader {
        let pinyin: String
        let pinyinStatus: FieldStatus
        func lines(in drawing: PKDrawing) async throws -> [RecognizedLine] {
            var line = RecognizedLine(text: "好像 \(pinyin) to seem like", bounds: drawing.bounds)
            line.strokeIndices = Array(drawing.strokes.indices)
            line.resolved = ResolvedNote(hanzi: .init(value: "好像", status: .confirmed),
                                         pinyin: .init(value: pinyin, status: pinyinStatus),
                                         english: .init(value: "to seem like", status: .confirmed), diagnostics: [])
            return [line]
        }
    }

    private func page(pinyin: String, status: FieldStatus = .confirmed) -> (NotePageModel, PKDrawing, URL) {
        let directory = FileManager.default.temporaryDirectory.appending(path: "card-fill-\(UUID().uuidString)")
        let ink = SyntheticInk.drawing(writing: "大人")
        let page = NotePageModel(pageID: "page-1", store: NoteStore(directory: directory), lineReader: Reader(pinyin: pinyin, pinyinStatus: status))
        page.drawingDidChange(ink)
        return (page, ink, directory)
    }

    @Test func cardsFillingInTonesAlsoSuggestThemOnThePage() async throws {
        let (page, _, directory) = page(pinyin: "hao xiang")
        defer { try? FileManager.default.removeItem(at: directory) }
        await page.flashcards.refresh(from: page.drawing, annotations: page.suggestions.annotations).value
        let card = try #require(page.flashcards.currentDrafts.first)
        #expect(card.back == "hǎoxiàng — to seem like")
        // Without tapping Suggest, the page shows the same fill, as Suggest would.
        let item = try #require(page.suggestions.pending.first)
        #expect(item.candidate.hanzi == "好像")
        #expect(item.candidate.pinyin == "hǎoxiàng")
        #expect(page.suggestions.pending.count == 1)
    }

    @Test func acceptingTheSuggestionMakesTheCardAgreeAndClearsItsFlag() async throws {
        let (page, _, directory) = page(pinyin: "hao xiang", status: .tentative)
        defer { try? FileManager.default.removeItem(at: directory) }
        await page.flashcards.refresh(from: page.drawing, annotations: page.suggestions.annotations).value
        #expect(page.flashcards.currentDrafts.first?.needsReview == true)
        let item = try #require(page.suggestions.pending.first)
        page.suggestions.accept(item.id)
        // No new read: the card follows the accepted note at once, and stays one card.
        let cards = page.flashcards.cards.filter { $0.status != .discarded }
        #expect(cards.count == 1)
        let card = try #require(cards.first)
        #expect(card.needsReview == false)
        #expect(card.correction?.annotationID == page.suggestions.annotations.last?.id)
        #expect(card.back == "hǎoxiàng — to seem like")
        // Generating cards again keeps the one card, unflagged, and offers no suggestion for the accepted note.
        await page.flashcards.refresh(from: page.drawing, annotations: page.suggestions.annotations).value
        let again = page.flashcards.cards.filter { $0.status != .discarded }
        #expect(again.count == 1)
        #expect(again.first?.needsReview == false)
        #expect(page.suggestions.pending.isEmpty)
    }

    @Test func dismissingTheSuggestionLeavesTheCardFlagged() async throws {
        let (page, _, directory) = page(pinyin: "hao xiang", status: .tentative)
        defer { try? FileManager.default.removeItem(at: directory) }
        await page.flashcards.refresh(from: page.drawing, annotations: page.suggestions.annotations).value
        let item = try #require(page.suggestions.pending.first)
        page.suggestions.dismiss(item.id)
        #expect(page.flashcards.currentDrafts.first?.needsReview == true)
        #expect(page.suggestions.pending.isEmpty)
    }

    @Test func aCardThatNeededNoFillAddsNoSuggestion() async throws {
        let (page, _, directory) = page(pinyin: "hǎoxiàng")
        defer { try? FileManager.default.removeItem(at: directory) }
        await page.flashcards.refresh(from: page.drawing, annotations: page.suggestions.annotations).value
        #expect(page.flashcards.currentDrafts.first?.back == "hǎoxiàng — to seem like")
        #expect(page.suggestions.pending.isEmpty)
    }

    @Test func acceptingANoteOnAPageWithNoCardsMakesNoCard() async throws {
        let (page, ink, directory) = page(pinyin: "hao xiang")
        defer { try? FileManager.default.removeItem(at: directory) }
        page.suggestions.request(for: ink)
        await page.suggestions.task?.value
        let item = try #require(page.suggestions.pending.first)
        page.suggestions.accept(item.id)
        #expect(page.flashcards.cards.isEmpty)
    }
}
