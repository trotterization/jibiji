import CoreGraphics
import CryptoKit
import Foundation
import Observation
import PencilKit

/// One flashcard on a page. Stored apart from the ink.
struct PageFlashcard: Codable, Identifiable, Equatable {
    enum Status: String, Codable { case draft, approved, discarded }

    var id: UUID
    var front: String
    var back: String
    var kind: FlashcardKind
    var sourceText: String
    var needsReview: Bool
    /// Where the source line sat on the page (drawing coordinates).
    var sourceBounds: CGRect
    /// SHA256 (hex) of the drawing bytes this card was read from.
    var inkDigest: String
    var status: Status
    var edited: Bool
    /// Stable identity from the originally extracted front/back/kind. Set once; never changes on edit.
    /// Optional so files saved before this field existed still load (filled in on load).
    var dedupeKey: String? = nil
    /// Set when the card came from an accepted inline correction. Optional for older files.
    var correction: CardCorrection? = nil
    /// The student kept this card after its ink changed: it stands on its own, whatever becomes of its note or its place.
    var kept: Bool? = nil
    /// Identifies the ink at `sourceBounds` when the card was last matched to it, so writing elsewhere on the page leaves the
    /// card alone. Optional: without it (older files) any change to the page counts.
    var sourceDigest: String? = nil
}

/// Links a card to the accepted note it was built from.
struct CardCorrection: Codable, Equatable {
    var annotationID: UUID
    /// Recognized line text + Hanzi: identifies the same correction if the note is re-accepted with new wording.
    var slot: String
    /// Hanzi, pinyin and accepted gloss at the time of generation.
    var signature: String
}

/// On-disk form: `<pageID>.flashcards.json` beside `<pageID>.drawing`.
struct PageFlashcardFile: Codable, Equatable {
    var version = 1
    var pageID: String
    var cards: [PageFlashcard]
}

@MainActor
@Observable
final class PageFlashcards {
    enum Status: Equatable {
        case idle
        case reading
        case message(String)
    }

    let pageID: String
    private(set) var cards: [PageFlashcard] = []
    private(set) var status: Status = .idle
    /// Set when the saved file couldn't be read. The file is left untouched and nothing is saved over it.
    private(set) var loadError: String?
    /// Whether the unreadable file is damaged, so starting over makes sense: not when a newer app wrote it or it can't be opened now.
    private(set) var canStartOver = false
    /// The page as last seen. Hashed only when cards are looked at, never on the stroke callback.
    private var sourceDrawing: PKDrawing?
    @ObservationIgnored private var cachedDigest: String?
    @ObservationIgnored private var cachedRegions: [[CGFloat]: String?] = [:]
    @ObservationIgnored private var cachedStrokeIDs: [Int: String] = [:]
    var currentDigest: String? {
        guard let sourceDrawing else { return nil }
        if let cachedDigest { return cachedDigest }
        let digest = Self.digest(of: sourceDrawing)
        cachedDigest = digest
        return digest
    }
    /// Accepted notes found on the page that could not become a card (no usable English), from the last merge.
    private(set) var skippedNotes = 0

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let reader: any InkLineReader
    @ObservationIgnored private var generation = 0
    /// Strokes written while the page is being read.
    @ObservationIgnored private var addedDuringRead: [CGRect] = []
    /// The page's accepted notes, if they changed while the page is being read.
    @ObservationIgnored private var notesDuringRead: [AcceptedAnnotation]?
    @ObservationIgnored private var canSave = true
    /// The last save failed: what is shown is not on disk yet.
    @ObservationIgnored private(set) var saveFailed = false
    /// Called when a save fails. The page tries again, with its ink.
    @ObservationIgnored var onSaveFailed: (() -> Void)?
    /// Exposed so tests can wait for a refresh.
    @ObservationIgnored private(set) var task: Task<Void, Never>?
    /// The app's cards take tones from the bundled dictionary; tests with injected readers keep the small starter list.
    @ObservationIgnored var usesDictionary = false
    /// Called after a read with the lines whose cards were filled from the dictionary (tones, Pinyin or a meaning the student
    /// did not write), while the ink is still the ink that was read. The page offers each fill as a suggestion.
    @ObservationIgnored var onFilled: (([RecognizedLine]) -> Void)?
    /// Bounds of the lines the last merge filled in.
    @ObservationIgnored private var filledBounds: [CGRect] = []

    init(pageID: String, store: NoteStore, reader: any InkLineReader = PencilInkLineReader(mode: .primaryOnly)) {
        self.pageID = pageID
        self.reader = reader
        self.fileURL = Self.fileURL(pageID: pageID, store: store)
        load()
    }

    static func fileURL(pageID: String, store: NoteStore) -> URL {
        store.directory.appending(path: "\(pageID).flashcards.json", directoryHint: .notDirectory)
    }

    // MARK: - Derived lists

    /// Whether the ink the card was made from is still as it was. Writing elsewhere on the page does not matter.
    func isCurrent(_ card: PageFlashcard) -> Bool {
        guard sourceDrawing != nil else { return false }
        if let source = card.sourceDigest { return source == regionDigest(card.sourceBounds) ?? Self.noInk }
        return card.inkDigest == currentDigest
    }
    /// The source digest of a card the student kept after erasing its note. It is current until something is written there.
    private static let noInk = "none"
    /// Drafts awaiting review, from the current ink.
    var currentDrafts: [PageFlashcard] { cards.filter { $0.status == .draft && isCurrent($0) } }
    /// Approved cards from the current ink.
    var approvedCurrent: [PageFlashcard] { cards.filter { $0.status == .approved && isCurrent($0) } }
    /// Non-discarded cards that no longer match the ink. Kept visible; never exported.
    var staleCards: [PageFlashcard] { cards.filter { $0.status != .discarded && !isCurrent($0) } }
    var staleCount: Int { staleCards.count }

    // MARK: - Digest

    /// Identifies the strokes that make up the writing at `bounds` now: any stroke added there, erased, moved or partly rubbed
    /// out changes it. A stroke that only passes by, like an arrow to another note, is not part of the writing. Nil when
    /// there is no writing there to identify.
    private func regionDigest(_ bounds: CGRect) -> String? {
        guard let sourceDrawing, !bounds.isEmpty else { return nil }
        let key = [bounds.minX, bounds.minY, bounds.width, bounds.height]
        if let cached = cachedRegions[key] { return cached }
        // Room above and beside for a tone mark or a dot added later. None below: small marks there belong to the next line.
        let region = CGRect(x: bounds.minX - 8, y: bounds.minY - 8, width: bounds.width + 16, height: bounds.height + 8)
        let strokes = sourceDrawing.strokes
        var ids: [String] = []
        for (index, stroke) in strokes.enumerated() where stroke.renderBounds.intersects(region) {
            let points = stroke.path.map { $0.location.applying(stroke.transform) }
            guard !points.isEmpty, points.filter(region.contains).count * 4 >= points.count else { continue }
            let id = cachedStrokeIDs[index] ?? InkSelection.identity(stroke)
            cachedStrokeIDs[index] = id
            ids.append(id)
        }
        let digest = ids.isEmpty ? nil
            : SHA256.hash(data: Data(ids.sorted().joined(separator: ",").utf8)).map { String(format: "%02x", $0) }.joined()
        cachedRegions[key] = .some(digest)
        return digest
    }

    /// Ties a card to the ink it was just matched with. An approval stands when that ink has not changed since.
    private func anchor(_ index: Int, to bounds: CGRect, digest: String) {
        let unchanged = digest == currentDigest && isCurrent(cards[index])
        if !unchanged, cards[index].status == .approved { cards[index].status = .draft }
        cards[index].inkDigest = digest
        cards[index].sourceBounds = bounds
        cards[index].sourceDigest = digest == currentDigest ? regionDigest(bounds) : nil
    }

    nonisolated static func digest(of drawing: PKDrawing) -> String {
        // Hash the stroke content, not `dataRepresentation()`: PencilKit's bytes carry per-instance identity,
        // so two equal drawings (even two empty ones) serialize differently. Exact geometry still changes the hash.
        var hasher = SHA256()
        func add(_ values: CGFloat...) {
            for v in values { withUnsafeBytes(of: Double(v).bitPattern) { hasher.update(bufferPointer: $0) } }
        }
        for stroke in drawing.strokes {
            hasher.update(data: Data("\(stroke.ink.inkType.rawValue)".utf8))
            var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
            stroke.ink.color.getRed(&r, green: &g, blue: &b, alpha: &a)
            let t = stroke.transform
            add(r, g, b, a, t.a, t.b, t.c, t.d, t.tx, t.ty)
            for p in stroke.path {
                add(p.location.x, p.location.y, p.timeOffset, p.size.width, p.size.height,
                    p.opacity, p.force, p.azimuth, p.altitude)
            }
            // Bitmap erasing only changes the mask, so it must be part of the identity.
            hasher.update(data: Data([0xFE]))
            if let mask = stroke.mask {
                hasher.update(data: Data([0x01]))
                mask.cgPath.applyWithBlock { elementPtr in
                    let element = elementPtr.pointee
                    let count: Int
                    switch element.type {
                    case .moveToPoint: count = 1
                    case .addLineToPoint: count = 1
                    case .addQuadCurveToPoint: count = 2
                    case .addCurveToPoint: count = 3
                    case .closeSubpath: count = 0
                    @unknown default: count = 0
                    }
                    hasher.update(data: Data([0xFD, UInt8(truncatingIfNeeded: element.type.rawValue), UInt8(count)]))
                    for i in 0..<count { add(element.points[i].x, element.points[i].y) }
                }
            } else {
                hasher.update(data: Data([0x00]))
            }
            hasher.update(data: Data([0xFF]))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Call when the ink changes. A running read is cancelled, so its result can't be applied, unless strokes were only
    /// `added`: then it goes on, and what it says about ink near those strokes is dropped.
    func inkChanged(_ drawing: PKDrawing, added: [CGRect]? = nil) {
        sourceDrawing = drawing
        cachedDigest = nil
        cachedRegions = [:]
        cachedStrokeIDs = [:]
        if let added, status == .reading {
            addedDuringRead += added
            return
        }
        generation += 1
        task?.cancel()
        task = nil
        if status == .reading { status = .idle }
    }

    // MARK: - Refresh

    /// Reads the page's lines and adds new drafts. Returns the running task (also in `task`).
    @discardableResult
    func refresh(from drawing: PKDrawing, annotations: [AcceptedAnnotation] = []) -> Task<Void, Never> {
        inkChanged(drawing)
        let corrections = Self.standing(annotations, in: drawing)
        // Cards read the student's own strokes, exactly as Suggest does: generated replacement ink is confirmed text.
        let readable = PageSuggestionModel.readableInk(drawing, excluding: annotations)
        let digest = currentDigest!
        let token = generation
        // Accepted notes already hold their Hanzi, Pinyin and English: their cards appear at once, before any reading.
        let early = corrections.isEmpty ? 0 : merge(lines: [], digest: digest, corrections: corrections, drawing: readable)
        status = .reading
        addedDuringRead = []
        notesDuringRead = nil
        let reader = reader
        let newTask = Task { [weak self] in
            let result: Result<[RecognizedLine], Error>
            do { result = .success(try await reader.lines(in: readable)) } catch { result = .failure(error) }
            guard let self, !Task.isCancelled, self.generation == token else { return }
            switch result {
            case .success(let read):
                let nearby = self.addedDuringRead
                let lines = nearby.isEmpty ? read : read.filter { !InkSelection.touches($0.bounds, nearby) }
                let changed = lines.count < read.count
                // A note accepted or undone during the read counts as it is now.
                let corrections = self.notesDuringRead.map { Self.standing($0, in: drawing) } ?? corrections
                let added = early + self.merge(lines: lines, digest: self.currentDigest ?? digest, corrections: corrections, drawing: readable)
                let filled = lines.filter { line in self.filledBounds.contains(line.bounds) }
                if !filled.isEmpty { self.onFilled?(filled) }
                // Don't overwrite a save error from the merge.
                if !self.saveFailed {
                    self.status = changed ? .message("Part of the page changed while it was read. Generate again for that part.") : lines.isEmpty && corrections.isEmpty ? .message("No writing found on this page.")
                        : added == 0 && self.skippedNotes > 0 ? .message("An accepted note has no English meaning yet, so no card was made from it. Add one and try again.")
                        : added == 0 ? .message("No new cards found.") : .idle
                }
            case .failure(let error):
                self.status = error is CancellationError ? .idle
                    : .message(error is InkLineReaderError ? error.localizedDescription : "Couldn't read this page right now.")
            }
            self.task = nil
        }
        task = newTask
        return newTask
    }

    /// Adds drafts for `lines`; returns how many are new or changed. Also usable directly with injected lines.
    @discardableResult
    func merge(lines: [RecognizedLine], digest: String, corrections: [AcceptedAnnotation] = [],
               vocabulary: StarterVocabulary = .standard, drawing: PKDrawing? = nil) -> Int {
        // A replacement is already confirmed text. Don't ask a stroke recognizer
        // to reinterpret the glyph-fill paths and override what the student approved.
        // Replacing, restoring and replacing again leaves two notes for the same ink; only the newest one speaks for it.
        let corrections = corrections.enumerated().filter { index, note in
            note.replacement == nil || !corrections[(index + 1)...].contains {
                $0.replacement != nil && $0.text == note.text && $0.anchor == note.anchor
            }
        }.map(\.element)
        let replacements = corrections.filter { $0.replacement != nil }
        let lines = RecognitionCrossCheck.resolve(lines, vocabulary: vocabulary).filter { line in
            !replacements.contains { note in
                let overlap = note.anchor.intersection(line.bounds)
                return !overlap.isNull && overlap.width * overlap.height >= line.bounds.width * line.bounds.height * 0.5
            }
        } + replacements.map { RecognizedLine(text: $0.text, bounds: $0.anchor) }
        // Which strokes each line is made of, so a note is matched to its source ink even if this read spells the
        // text differently from the one Suggest saw.
        let needsStrokeMatch = drawing != nil && corrections.contains { $0.replacement == nil && !($0.sourceStrokeIDs ?? []).isEmpty }
        // Stroke identities are content hashes: compute them once for the page, not per line.
        let pageIDs = needsStrokeMatch ? drawing!.strokes.map(InkSelection.identity) : []
        let pageIDSet = Set(pageIDs)
        let lineStrokes = needsStrokeMatch
            ? lines.map { line in
                line.strokeIndices.map { Set($0.filter(pageIDs.indices.contains).map { pageIDs[$0] }) }
                    ?? Set(InkSelection.indices(in: drawing!, bounds: line.bounds).map { pageIDs[$0] })
            } : []
        skippedNotes = 0
        filledBounds = []
        var added = 0
        var claimedLines = Set<Int>()
        var activeNotes = Set<UUID>()
        var usedCards = Set<UUID>()
        for note in corrections {
            // Exact source text only; if several lines match, the one overlapping the note's anchor most.
            func textMatches(_ index: Int) -> Bool {
                note.replacement != nil ? lines[index].text == note.text && note.anchor.intersects(lines[index].bounds)
                    : lines[index].wasRead(as: note.recognizedText) && note.anchor.intersects(lines[index].bounds)
            }
            var candidates = lines.indices.filter(textMatches)
            if needsStrokeMatch, note.replacement == nil, let ids = note.sourceStrokeIDs, !ids.isEmpty {
                // The exact source strokes decide; the text is only a fallback when no line is made of them.
                let bySource = lines.indices.filter { Set(ids) == lineStrokes[$0] }
                if !bySource.isEmpty { candidates = bySource }
            }
            let match = candidates.max { Self.overlap(note.anchor, lines[$0].bounds) < Self.overlap(note.anchor, lines[$1].bounds) }
            // A note whose exact source strokes are all still on the page carries its own fields, so it makes its card
            // even when this read of the ink spells the line differently (or before any read). A matched line is
            // claimed, so the same ink does not also become a second card. A note whose ink is gone or changed does not.
            let inkUnchanged = needsStrokeMatch && note.replacement == nil
                && !(note.sourceStrokeIDs ?? []).isEmpty && Set(note.sourceStrokeIDs ?? []).isSubset(of: pageIDSet)
            guard let line = match.map({ lines[$0] })
                    ?? (inkUnchanged ? RecognizedLine(text: note.recognizedText, bounds: note.anchor) : nil) else { continue }
            // A note that only added what was missing (`(hǎoxiàng)` beside the student's own English) holds no English. Its card
            // already does, read from the student's writing: that meaning stays, and the note supplies the rest.
            var resolved = Self.resolve(note, line: line, vocabulary: vocabulary)
            if resolved == nil, note.gloss == nil, let hanzi = note.hanzi, !hanzi.isEmpty,
               let card = cards.first(where: { card in
                   card.status != .discarded && card.front == hanzi
                       && (card.correction?.annotationID == note.id || (card.correction == nil && Self.overlap(card.sourceBounds, note.anchor) > 0))
               }) {
                let meaning = card.back.components(separatedBy: " — ").last ?? card.back
                if !meaning.isEmpty { resolved = (hanzi, note.pinyin, meaning) }
            }
            guard let r = resolved else {
                skippedNotes += 1   // an accepted note with no usable English: say so rather than drop it silently
                continue
            }
            if let li = match { claimedLines.insert(li) }
            activeNotes.insert(note.id)
            let back = r.pinyin.map { "\($0) — \(r.gloss)" } ?? r.gloss
            let slot = "\(line.rawText)\u{1F}\(r.hanzi)"
            let correction = CardCorrection(annotationID: note.id, slot: slot, signature: "\(r.hanzi)|\(r.pinyin ?? "")|\(r.gloss)")
            let key = Self.dedupeKey(front: r.hanzi, back: back, kind: .vocabulary)
            let i = cards.indices.first { !usedCards.contains(cards[$0].id) && cards[$0].correction?.annotationID == note.id }
                ?? cards.indices.first { !usedCards.contains(cards[$0].id) && cards[$0].correction?.slot == slot }
                ?? cards.indices.first { !usedCards.contains(cards[$0].id) && cards[$0].correction == nil && cards[$0].sourceText == line.rawText }
                ?? cards.indices.first { !usedCards.contains(cards[$0].id) && (cards[$0].dedupeKey ?? Self.dedupeKey(front: cards[$0].front, back: cards[$0].back, kind: cards[$0].kind)) == key }
                // The card read from this note's ink before it was accepted (its fill shown as the suggestion): same Hanzi, same place.
                ?? cards.indices.first { !usedCards.contains(cards[$0].id) && cards[$0].correction == nil && cards[$0].front == r.hanzi
                    && Self.overlap(cards[$0].sourceBounds, note.anchor) > 0 }
            guard let i else {
                let card = PageFlashcard(id: UUID(), front: r.hanzi, back: back, kind: .vocabulary, sourceText: line.rawText,
                                         needsReview: false, sourceBounds: line.bounds, inkDigest: digest,
                                         status: .draft, edited: false, dedupeKey: key, correction: correction,
                                         sourceDigest: digest == currentDigest ? regionDigest(line.bounds) : nil)
                cards.append(card)
                usedCards.insert(card.id)
                added += 1
                continue
            }
            usedCards.insert(cards[i].id)
            if cards[i].status == .discarded, cards[i].correction?.annotationID != note.id {
                // Accepting a note is an explicit request for its card, even if an identical card was discarded earlier.
                cards[i].front = r.hanzi
                cards[i].back = back
                cards[i].kind = .vocabulary
                cards[i].needsReview = false
                cards[i].edited = false
                cards[i].dedupeKey = key
                cards[i].status = .draft
                anchor(i, to: line.bounds, digest: digest)
                cards[i].sourceText = line.rawText
                cards[i].correction = correction
                added += 1
                continue
            }
            if cards[i].correction?.signature == correction.signature {
                anchor(i, to: line.bounds, digest: digest)
            } else if cards[i].status != .discarded {
                // The accepted source changed: re-draft. Explicit card edits are kept, but flagged.
                if cards[i].edited {
                    cards[i].needsReview = true
                } else {
                    cards[i].front = r.hanzi
                    cards[i].back = back
                    cards[i].kind = .vocabulary
                    cards[i].needsReview = false
                    cards[i].dedupeKey = key
                }
                cards[i].status = .draft
                anchor(i, to: line.bounds, digest: digest)
                cards[i].sourceText = line.rawText
            }
            cards[i].correction = correction
        }
        // Cards built from a note that no longer matches are re-drafted and flagged; they stay visible.
        for i in cards.indices {
            guard let c = cards[i].correction, cards[i].kept != true, !activeNotes.contains(c.annotationID),
                  !usedCards.contains(cards[i].id), cards[i].status != .discarded else { continue }
            cards[i].status = .draft
            cards[i].needsReview = true
        }
        var drafts: [(line: RecognizedLine, draft: FlashcardDraft, key: String, card: Int?)] = []
        for (index, line) in lines.enumerated() where !claimedLines.contains(index) {
            guard var draft = FlashcardExtractor.extract(from: line, vocabulary: vocabulary,
                                                         lexicon: usesDictionary ? Lexicon.ifLoaded : nil) else { continue }
            draft.sourceText = line.rawText
            draft.needsReview = draft.needsReview || line.needsReview
            let key = Self.dedupeKey(front: draft.front, back: draft.back, kind: draft.kind)
            let card = cards.firstIndex { ($0.dedupeKey ?? Self.dedupeKey(front: $0.front, back: $0.back, kind: $0.kind)) == key }
            drafts.append((line, draft, key, card))
        }
        let matched = Set(drafts.compactMap(\.card))
        for (line, draft, key, found) in drafts {
            // Also a card this read has just made: a new word written twice on the page is one card.
            let card = found ?? cards.firstIndex { $0.dedupeKey == key && usedCards.contains($0.id) }
            if draft.filled, card.map({ cards[$0].status != .discarded }) ?? true { filledBounds.append(line.bounds) }
            if let i = card {
                // The word is on the page twice, or an accepted note already speaks for its card.
                guard usedCards.insert(cards[i].id).inserted else { continue }
                sawAgain(i, as: draft, line: line, digest: digest, activeNotes: activeNotes)
                cards[i].dedupeKey = key
                continue
            }
            // The note at this place made a card before, and now reads differently: it was finished or corrected. That card
            // follows it, rather than a second card appearing for the same note. Never for another word written there: what the
            // student approved or typed stays, out of date, and the new word gets its own card.
            if let i = cards.indices.first(where: { i in
                !matched.contains(i) && !usedCards.contains(cards[i].id) && cards[i].correction == nil
                    && cards[i].status != .discarded && Self.samePlace(cards[i].sourceBounds, line.bounds)
                    && (Self.sameWord(cards[i], draft) || (cards[i].status == .draft && !cards[i].edited && cards[i].kept != true))
            }) {
                usedCards.insert(cards[i].id)
                let sameInk = digest == currentDigest && cards[i].sourceDigest != nil && isCurrent(cards[i])
                    && cards[i].sourceDigest == regionDigest(line.bounds)
                // The same ink read another way is no reason to change what the student checked or typed.
                if sameInk, cards[i].edited || cards[i].status == .approved { continue }
                if cards[i].edited {
                    cards[i].needsReview = true
                } else {
                    cards[i].front = draft.front
                    cards[i].back = draft.back
                    cards[i].kind = draft.kind
                    cards[i].needsReview = draft.needsReview
                }
                cards[i].status = .draft
                cards[i].sourceText = draft.sourceText
                cards[i].dedupeKey = key
                anchor(i, to: line.bounds, digest: digest)
                added += 1
                continue
            }
            let new = PageFlashcard(
                id: UUID(), front: draft.front, back: draft.back, kind: draft.kind,
                sourceText: draft.sourceText, needsReview: draft.needsReview,
                sourceBounds: line.bounds, inkDigest: digest, status: .draft, edited: false,
                dedupeKey: key, sourceDigest: digest == currentDigest ? regionDigest(line.bounds) : nil
            )
            cards.append(new)
            usedCards.insert(new.id)
            added += 1
        }
        save()
        return added
    }

    /// The same card read again: the student's edits and approval are kept while its ink is the same.
    private func sawAgain(_ i: Int, as draft: FlashcardDraft, line: RecognizedLine, digest: String, activeNotes: Set<UUID>) {
        if line.needsReview, cards[i].status != .discarded {
            // The readings of this ink now disagree: flag it, and an approved card must be approved again.
            cards[i].needsReview = true
            if cards[i].status == .approved { cards[i].status = .draft }
        }
        // If its ink changed since it was approved, it must be approved again.
        anchor(i, to: line.bounds, digest: digest)
        // The accepted note it was made from is gone (undone, say): the card stands on this reading now.
        if let note = cards[i].correction?.annotationID, !activeNotes.contains(note) { cards[i].correction = nil }
        // An unchecked card takes this reading's punctuation and doubts, which may have been cleared up.
        if cards[i].status == .draft, !cards[i].edited, cards[i].correction == nil {
            cards[i].front = draft.front
            cards[i].back = draft.back
            cards[i].needsReview = draft.needsReview
        }
    }

    /// The accepted notes that speak for ink on the page: not those whose ink is erased, nor those completed in place whose
    /// handwriting has changed since.
    private static func standing(_ annotations: [AcceptedAnnotation], in drawing: PKDrawing) -> [AcceptedAnnotation] {
        let present = annotations.contains { $0.replacement?.isInline == true } ? Set(drawing.strokes.map(InkSelection.identity)) : []
        return annotations.filter {
            $0.replacement?.isInline == true ? PageSuggestionModel.isCurrent($0, strokeIDs: present) : PageSuggestionModel.isVisible($0, in: drawing)
        }
    }

    /// Accepted notes changed (accepted, replaced, undone): the cards already made follow them at once, without reading the page
    /// again. A card filled from the dictionary becomes the accepted note's card, and its review flag clears. Nothing happens
    /// on a page with no cards yet: cards are only made when asked for.
    func notesChanged(_ annotations: [AcceptedAnnotation], drawing: PKDrawing) {
        if status == .reading { notesDuringRead = annotations }
        guard !cards.isEmpty, let digest = currentDigest else { return }
        let corrections = Self.standing(annotations, in: drawing)
        // The last note was removed: its card must not go on looking approved.
        guard !corrections.isEmpty else { invalidateRemovedCorrections(activeIDs: []); return }
        merge(lines: [], digest: digest, corrections: corrections, drawing: PageSuggestionModel.readableInk(drawing, excluding: annotations))
    }

    /// Cards whose accepted note is no longer on the page go back to flagged drafts, so a removed or undone note can't be
    /// exported and its card doesn't look checked. Other cards are untouched.
    func invalidateRemovedCorrections(activeIDs: Set<UUID>) {
        var changed = false
        for i in cards.indices {
            guard let c = cards[i].correction, cards[i].kept != true, cards[i].status == .approved || (cards[i].status == .draft && !cards[i].needsReview),
                  !activeIDs.contains(c.annotationID) else { continue }
            cards[i].status = .draft
            cards[i].needsReview = true
            changed = true
        }
        if changed { save() }
    }

    /// The same Hanzi with the same Pinyin, or with none on one side. 长 cháng and 长 zhǎng are two words.
    private static func sameWord(_ card: PageFlashcard, _ draft: FlashcardDraft) -> Bool {
        guard card.front == draft.front else { return false }
        func letters(_ back: String) -> String? {
            let parts = back.components(separatedBy: " — ")
            return parts.count > 1 ? FieldValidation.letters(FieldValidation.words(parts[0])) : nil
        }
        guard let a = letters(card.back), let b = letters(draft.back) else { return true }
        return a == b
    }

    /// Whether one of two notes lies mostly within the other: the same note, before and after it was finished.
    private static func samePlace(_ a: CGRect, _ b: CGRect) -> Bool {
        let smaller = min(a.width * a.height, b.width * b.height)
        return smaller > 0 && overlap(a, b) >= smaller * 0.6
    }

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let r = a.intersection(b)
        return r.isNull ? 0 : r.width * r.height
    }

    /// Hanzi, pronunciation and the user-approved English for a note. Nil if the note carries no usable gloss.
    /// Structured metadata wins; older notes are read from their text only when that is unambiguous.
    static func resolve(_ note: AcceptedAnnotation, line: RecognizedLine, vocabulary: StarterVocabulary)
        -> (hanzi: String, pinyin: String?, gloss: String)? {
        func clean(_ s: String?) -> String? {
            let t = s?.trimmingCharacters(in: .whitespacesAndNewlines)
            return t?.isEmpty == false ? t : nil
        }
        if let hanzi = clean(note.hanzi) {
            guard let gloss = clean(note.gloss) else { return nil }
            // Older notes may hold Pinyin the parser filed as English. A romanization is never a definition:
            // no card is built from it (the note stays as it is and its line is read fresh).
            // An exact romanization the student approved next to real Pinyin is kept (a loanword such as "feng shui");
            // a near miss, or an exact one with no Pinyin field beside it, is the old misfiling.
            if let kind = PinyinSlot.classify(gloss, of: hanzi, vocabulary: vocabulary), !(kind.exact && clean(note.pinyin) != nil) {
                return nil
            }
            return (hanzi, clean(note.pinyin), gloss)
        }
        // Legacy note: only `text`.
        let first = AcceptedAnnotation.parse(note.text, knownPinyin: nil)
        let hanzi = first.hanzi ?? vocabulary.proposal(forRecognizedText: line.rawText)?.candidates.first?.hanzi
        guard let hanzi else { return nil }
        let entry = vocabulary.entries.first { $0.hanzi == hanzi }
        let parsed = AcceptedAnnotation.parse(note.text, knownPinyin: entry?.pinyin)
        guard !parsed.ambiguous, parsed.glossParts.count == 1, let gloss = clean(parsed.glossParts[0]) else { return nil }
        return (hanzi, entry?.pinyin, gloss)
    }

    static func dedupeKey(front: String, back: String, kind: FlashcardKind) -> String {
        normalizedKey("\(kind)\u{1F}\(front)\u{1F}\(back)")
    }

    /// Punctuation does not make another card: `to know; to recognize` is the card made when English lost its marks
    /// (`to know to recognize`), so keys saved then still match.
    private static func normalizedKey(_ key: String) -> String {
        key.split(separator: "\u{1F}", omittingEmptySubsequences: false).map { field in
            String(field).precomposedStringWithCanonicalMapping.lowercased()
                .components(separatedBy: .punctuationCharacters).joined()
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }.joined(separator: "\u{1F}")
    }

    // MARK: - Review

    /// Drafts of the current ink with nothing to check: approving them all is one decision.
    var readyDrafts: [PageFlashcard] { currentDrafts.filter { !$0.needsReview && Self.isComplete(front: $0.front, back: $0.back) } }

    func approveReady() {
        let ready = Set(readyDrafts.map(\.id))
        guard !ready.isEmpty else { return }
        for i in cards.indices where ready.contains(cards[i].id) { cards[i].status = .approved }
        save()
    }

    /// A card needs something on both sides.
    static func isComplete(front: String, back: String) -> Bool {
        [front, back].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// Blank front or back is declined; the card is left unchanged.
    func edit(_ id: UUID, front: String, back: String) {
        guard let i = cards.firstIndex(where: { $0.id == id }), Self.isComplete(front: front, back: back) else { return }
        cards[i].front = front
        cards[i].back = back
        cards[i].edited = true
        cards[i].needsReview = false
        save()
    }

    /// Approves a card. Stale cards can't be approved; they no longer match the ink.
    func approve(_ id: UUID) {
        guard let i = cards.firstIndex(where: { $0.id == id }), isCurrent(cards[i]) else { return }
        let card = cards[i]
        guard Self.isComplete(front: card.front, back: card.back) else { return }
        cards[i].status = .approved
        cards[i].needsReview = false
        save()
    }

    func discard(_ id: UUID) {
        guard let i = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[i].status = .discarded
        save()
    }

    /// Keeps an out-of-date card as it is: a draft tied to the ink that is there now, for the student to approve again.
    func keep(_ id: UUID) {
        guard let i = cards.firstIndex(where: { $0.id == id }), let digest = currentDigest, !isCurrent(cards[i]) else { return }
        cards[i].status = .draft
        cards[i].kept = true
        cards[i].inkDigest = digest
        cards[i].sourceDigest = cards[i].sourceBounds.isEmpty ? nil : regionDigest(cards[i].sourceBounds) ?? Self.noInk
        save()
    }

    /// Returns a discarded or approved card to draft.
    func restoreToDraft(_ id: UUID) {
        guard let i = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[i].status = .draft
        save()
    }

    // MARK: - Export

    /// Quizlet import text: `front<TAB>back` per line, `\n` between cards, approved current cards only.
    /// Tabs and line breaks inside a field become spaces; all other Unicode is kept as written.
    var quizletExport: String { Self.quizletText(for: approvedCurrent) }

    var quizletData: Data { Data(quizletExport.utf8) }

    /// The same word noted twice on a page is one row.
    static func quizletText(for cards: [PageFlashcard]) -> String {
        var seen = Set<String>()
        return cards.map { "\(sanitize($0.front))\t\(sanitize($0.back))" }.filter { seen.insert($0).inserted }.joined(separator: "\n")
    }

    /// A file name from the page's title: `Lesson 5: 复习` → `Lesson 5 复习 cards`.
    static func exportName(title: String) -> String {
        let unsafe = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
        let clean = title.components(separatedBy: unsafe).joined(separator: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return clean.isEmpty ? "Cards" : "\(clean.prefix(60)) cards"
    }

    static func sanitize(_ field: String) -> String {
        var out = ""
        var lastWasSpace = false
        for ch in field.trimmingCharacters(in: .whitespacesAndNewlines) {
            // Character groups "\r\n" as one, so this covers CRLF too.
            let isSeparator = ch == "\t" || ch.isNewline
                || ch.unicodeScalars.contains { $0 == "\u{2028}" || $0 == "\u{2029}" }
            if isSeparator {
                if !lastWasSpace { out.append(" ") }
                lastWasSpace = true
            } else {
                out.append(ch)
                lastWasSpace = ch == " "
            }
        }
        return out
    }

    // MARK: - Storage

    private func load() {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return
        } catch {
            fail("couldn't be opened")
            return
        }
        struct Header: Decodable { var version: Int }
        if let header = try? JSONDecoder().decode(Header.self, from: data), header.version > 1 {
            fail("were saved by a newer version of JIBIJI")
            return
        }
        do {
            let file = try JSONDecoder().decode(PageFlashcardFile.self, from: data)
            guard file.version == 1, file.pageID == pageID else {
                throw CocoaError(.fileReadCorruptFile)
            }
            // Migrate older files: derive the key from what was stored.
            cards = file.cards.map { c in
                var c = c
                c.dedupeKey = c.dedupeKey.map(Self.normalizedKey) ?? Self.dedupeKey(front: c.front, back: c.back, kind: c.kind)
                return c
            }
        } catch {
            fail("couldn't be read")
            canStartOver = true
        }
    }

    private func fail(_ reason: String) {
        canSave = false
        loadError = "Saved flashcards (\(fileURL.lastPathComponent)) \(reason), so changes won't be saved. The file is untouched."
    }

    /// Keeps the unreadable file under another name and starts this page's cards again. Only ever at the student's request.
    func startOver() {
        guard canStartOver else { return }
        do {
            _ = try NoteStore.setAside(fileURL)
            loadError = nil
            canStartOver = false
            canSave = true
            status = .idle
            save()
        } catch {
            status = .message("The unreadable file couldn't be moved: \(error.localizedDescription)")
        }
    }

    /// The page was deleted: nothing more is written for it.
    func close() {
        generation += 1
        task?.cancel()
        task = nil
        canSave = false
    }

    private func save() {
        guard canSave else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(PageFlashcardFile(pageID: pageID, cards: cards)).write(
                to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
            saveFailed = false
        } catch {
            saveFailed = true
            status = .message(Self.saveProblem)
            onSaveFailed?()
        }
    }

    private static let saveProblem = "Couldn't save flashcards. They are kept, and saving will be tried again."

    /// Tries a failed save again.
    func saveIfNeeded() {
        guard saveFailed else { return }
        save()
        if !saveFailed, status == .message(Self.saveProblem) { status = .idle }
    }
}
