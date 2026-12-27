import CoreGraphics
import Foundation
import PencilKit

/// Reads a page as *notes*, not as horizontal lines.
///
/// Layout proposes cells (`NoteLayout`), each cell is read on its own, and `NoteGrouping` decides which cells
/// belong to one entry (Hanzi, Pinyin, English), whether they sit side by side or stacked. Each entry becomes
/// one `RecognizedLine` that carries the exact strokes it was read from, so a neighbouring note is never
/// swept into its bounds. Pure and recognizer-agnostic: the caller supplies how one cell is read. It never
/// changes a drawing.
enum NoteReading {
    /// One layout cell as read. `text` is what grouping uses; `sourceText` is the raw reading when it was refined.
    struct CellRead: Sendable, Equatable {
        var text: String
        var sourceText: String? = nil
        /// Other readings of the same ink.
        var readings: [String] = []
        /// Engine-tagged readings of this cell. When empty, `text` and `readings` stand in as evidence.
        var evidence: [NoteEvidence.Reading] = []
    }

    /// Reads a set of strokes as one region with every engine. Used for a field's joined strokes and for the whole note.
    typealias RegionReader = (_ strokes: [PKStroke]) async throws -> [NoteEvidence.Reading]

    /// Whether pages are read as grouped notes. On by default; set the default `JibijiNoteGrouping` to false to
    /// fall back to the earlier line-based reading.
    static var isEnabled: Bool { UserDefaults.standard.object(forKey: "JibijiNoteGrouping") as? Bool ?? true }

    static func lines(
        in drawing: PKDrawing,
        vocabulary: StarterVocabulary = .standard,
        readRegion: RegionReader? = nil,
        readCell: (_ strokes: [PKStroke], _ cell: NoteLayout.CellCandidate) async throws -> CellRead?
    ) async throws -> [RecognizedLine] {
        let rows = NoteLayout.candidates(in: drawing)
        var cells = mergedCells(rows)
        // Short Pinyin is hard to read from a tiny crop of one syllable (`xué` alone) and easy to read inside its line.
        // Read each multi-cell row as one line first; when its words line up with the row's cells, each cell gets the
        // word read in context. The cell's own reading stays as evidence beside it.
        var rowReads: [(cells: [NoteLayout.CellCandidate], readings: [NoteEvidence.Reading])] = []
        if let readRegion {
            for row in rows {
                try Task.checkCancellation()
                let rowCells = mergedCells([row])
                guard rowCells.count >= 2 else { continue }
                let readings = try await readRegion(row.strokeIndices.map { drawing.strokes[$0] })
                let ordered = readings.filter { !$0.alternate }.sorted { Self.rowPriority($0.engine) < Self.rowPriority($1.engine) }
                #if DEBUG
                DebugTrace.log("row read cells=\(rowCells.count): " + ordered.map { "\($0.engine.rawValue)=\($0.text.replacingOccurrences(of: "\n", with: "|"))" }.joined(separator: " ; "))
                #endif
                rowReads.append((rowCells, ordered))
            }
        }
        var ownReads: [[Int]: CellRead] = [:]
        for cell in cells {
            try Task.checkCancellation()
            ownReads[cell.strokeIndices] = try await readCell(cell.strokeIndices.map { drawing.strokes[$0] }, cell)
        }
        // A row of Pinyin alone whose syllables, read together, spell one dictionary word (`hu tou she wei` → 虎头蛇尾) is
        // one note: four syllables written side by side are not four notes. Its cells become one before grouping, so a
        // syllable that is also an English word (`she`) is never taken for a meaning and split off.
        var phraseRows = Set<[Int]>()
        for row in rowReads {
            guard let phrase = phraseReading(row.readings, vocabulary: vocabulary),
                  !NoteGrouping.haveOwnHanzi(row.cells, hanzi: cells.filter { !StarterVocabulary.hanzi(in: ownReads[$0.strokeIndices]?.text ?? "").isEmpty }) else { continue }
            let keys = Set(row.cells.map(\.strokeIndices))
            guard let at = cells.firstIndex(where: { keys.contains($0.strokeIndices) }) else { continue }
            var whole = row.cells[0]
            whole.strokeIndices = row.cells.flatMap(\.strokeIndices).sorted()
            whole.bounds = row.cells.dropFirst().reduce(whole.bounds) { $0.union($1.bounds) }
            whole.scale = row.cells.map(\.scale).max() ?? whole.scale
            cells.removeAll { keys.contains($0.strokeIndices) }
            cells.insert(whole, at: at)
            // Readers that spelled the word count as readings of it; the others (`hu you she we`) are kept only as
            // alternates, so a misread syllable that happens to be English never outvotes the dictionary word.
            let letters = Lexicon.foldedLetters(phrase.text)
            let evidence = row.readings.map { reading -> NoteEvidence.Reading in
                var r = reading
                r.scope = .cell
                if Lexicon.foldedLetters(r.text) != letters { r.alternate = true }
                return r
            }
            ownReads[whole.strokeIndices] = CellRead(text: phrase.text, evidence: evidence)
            phraseRows.insert(whole.strokeIndices)
            #if DEBUG
            DebugTrace.log("row read as one word: \(phrase.text)")
            #endif
        }
        // Every word of the row must be the kind of writing (Hanzi or Latin) at least one reader saw in its cell. One that
        // is not means the row was miscounted (two Hanzi cells read as one word, say) and every word after it has shifted,
        // so none of that reading's words are used.
        var wordForCell: [[Int]: NoteEvidence.Reading] = [:]
        for row in rowReads where !phraseRows.contains(row.cells.flatMap(\.strokeIndices).sorted()) {
            for reading in row.readings {
                let words = rowWords(in: reading.text)
                guard words.count == row.cells.count, zip(row.cells, words).allSatisfy({ cell, word in
                    guard let own = ownReads[cell.strokeIndices] else { return true }
                    return rowWord(word, fits: [own.text] + own.readings + own.evidence.map(\.text))
                }) else { continue }
                for (cell, word) in zip(row.cells, words) { wordForCell[cell.strokeIndices] = .init(text: word, engine: reading.engine, scope: .cell) }
                break
            }
        }
        var reads: [[Int]: CellRead] = [:]
        var readings: [NoteGrouping.Reading] = []
        for cell in cells {
            var read = ownReads[cell.strokeIndices]
            if let word = wordForCell[cell.strokeIndices], isUsableRowWord(word.text) {
                var evidence = read?.evidence ?? []
                if evidence.isEmpty, let own = read { evidence = [.init(text: own.text, engine: .other, scope: .cell)] }
                #if DEBUG
                DebugTrace.log("cell \(cell.strokeIndices.count) strokes: own=\(read?.text ?? "-") row-word=\(word.text)")
                #endif
                if read?.text != word.text {
                    read = CellRead(text: word.text, sourceText: read?.text, readings: read.map { [$0.text] + $0.readings } ?? [], evidence: [word] + evidence)
                }
            }
            if let read, !read.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { reads[cell.strokeIndices] = read }
            let engines = (read?.evidence ?? []).filter { !$0.alternate && $0.engine != .other }.map { ($0.engine.rawValue, $0.text) }
            readings.append(.init(cell: cell, text: read?.text, engines: Dictionary(engines, uniquingKeysWith: { first, _ in first })))
        }
        try Task.checkCancellation()
        #if DEBUG
        print("NOTEREADING cells=\(cells.count) readings=\(readings.map { $0.text ?? "-" })")
        #endif
        var lines: [RecognizedLine] = []
        for entry in NoteGrouping.entries(from: readings, vocabulary: vocabulary) {
            try Task.checkCancellation()
            var evidence = cellEvidence(for: entry, cells: cells, reads: reads)
            // A phrase row was already read whole; reading the same ink again would only bring back the misreadings.
            let isPhrase = phraseRows.contains(entry.strokeIndices.sorted())
            if let readRegion, !isPhrase {
                // Whole-line context is kept beside the per-field readings: the note as one line, and each Latin
                // field's strokes together (`hǎo` + `xiang`), read by every engine before anything is decided.
                for kind in NoteGrouping.FieldKind.allCases {
                    guard let field = entry.field(kind) else { continue }
                    // Pinyin and English on the same strokes are one run of writing: read once, as a line.
                    let sharesPinyinInk = kind != .hanzi && entry.pinyin?.strokeIndices == entry.english?.strokeIndices
                    if sharesPinyinInk, kind == .english { continue }
                    // A field that is one cell was already read as that cell; reading it again would only count one reading twice.
                    let members = cells.filter { !$0.strokeIndices.isEmpty && Set($0.strokeIndices).isSubset(of: Set(field.strokeIndices)) }
                    guard members.count > 1 else { continue }
                    let strokes = field.strokeIndices.map { drawing.strokes[$0] }
                    let more = try await readRegion(strokes)
                    evidence += more.map { $0.placed(.field, in: sharesPinyinInk ? nil : kind) }
                }
                if entry.fields.count > 1 || entry.strokeIndices.count > 1 {
                    let strokes = entry.strokeIndices.map { drawing.strokes[$0] }
                    let more = try await readRegion(strokes)
                    evidence += more.map { $0.placed(.entry, in: nil) }
                }
            }
            #if DEBUG
            print("NOTEREADING resolving entry strokes=\(entry.strokeIndices.count) evidence=\(evidence.count)")
            DebugTrace.log("resolving entry strokes=\(entry.strokeIndices.count) evidence=\(evidence.count)")
            #endif
            let built = line(for: entry, evidence: evidence, vocabulary: vocabulary)
            #if DEBUG
            DebugTrace.log("resolved entry -> \(built?.text ?? "nil")")
            #endif
            if let line = built { lines.append(line) }
        }
        return lines
    }

    /// The first of a row's readings that is Pinyin alone (two or more syllables, no Hanzi, no English-only word) and spells,
    /// letter for letter, one dictionary word with at least as many syllables as were written and tones that agree with any
    /// written marks. Nil for anything else, so ordinary rows are read as before.
    static func phraseReading(_ readings: [NoteEvidence.Reading], vocabulary: StarterVocabulary) -> NoteEvidence.Reading? {
        readings.first { spellsOneWord($0.text, vocabulary: vocabulary) }
    }

    /// Whether text is Pinyin alone (two or more syllables, no Hanzi, no English-only word) that spells, letter for letter,
    /// one dictionary word with at least as many syllables as were written and tones that agree with any written marks.
    static func spellsOneWord(_ text: String, vocabulary: StarterVocabulary) -> Bool {
        let words = FieldValidation.words(text)
        guard words.count >= 2, !containsHanzi(text),
              words.allSatisfy({ [.pinyinToned, .pinyinPlain].contains(FieldValidation.kind(of: $0)) }) else { return false }
        let letters = Lexicon.foldedLetters(text)
        let marks = Lexicon.writtenMarks(text)
        let starter = vocabulary.entries.contains {
            $0.syllables.count >= words.count && $0.syllables.joined() == letters && Lexicon.isSubsequence(marks, of: Lexicon.writtenMarks($0.pinyin))
        }
        if starter { return true }
        return Lexicon.shared?.rows(forLetters: letters).contains {
            !$0.isReference && $0.tones.count >= max(words.count, 2) && Lexicon.isSubsequence(marks, of: $0.tones)
        } ?? false
    }

    /// Which engine's whole-row reading is tried first: the larger Paddle model, then the mobile one, then the rest.
    private static func rowPriority(_ engine: NoteEvidence.Engine) -> Int {
        switch engine { case .paddleServer: 0; case .paddle: 1; default: 2 }
    }

    /// Words of a row reading, split where the script changes: `好hǎo xiang` → `好`, `hǎo`, `xiang`.
    static func rowWords(in text: String) -> [String] {
        var words: [String] = []
        var current = ""
        var currentIsHan = false
        for character in text {
            if character.isWhitespace {
                if !current.isEmpty { words.append(current); current = "" }
                continue
            }
            let han = character.unicodeScalars.contains { (0x3400...0x9FFF).contains($0.value) }
            if !current.isEmpty, han != currentIsHan { words.append(current); current = "" }
            current.append(character)
            currentIsHan = han
        }
        if !current.isEmpty { words.append(current) }
        return words
    }

    /// Whether a word of the row reading can be what a cell's own readers saw: Hanzi for a cell read as Hanzi, letters for
    /// a cell read as letters. A speck or a dash, read only as `-` or `·`, is never given a syllable (`xī`) from the row.
    static func rowWord(_ word: String, fits seen: [String]) -> Bool {
        let hanzi = FieldValidation.isHanzi(word)
        return seen.contains { text in
            hanzi ? containsHanzi(text) : !containsHanzi(text) && text.unicodeScalars.contains { CharacterSet.letters.contains($0) }
        }
    }

    private static func containsHanzi(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x3400...0x9FFF).contains($0.value) }
    }

    /// A word read in context is used for its cell only when it is Hanzi or spelled as Pinyin; anything else is left to
    /// the cell's own reading.
    static func isUsableRowWord(_ word: String) -> Bool {
        FieldValidation.isHanzi(word) || PinyinValidator.analyze(word).isValid
    }

    /// The cell readings behind an entry, tagged by the field they are about (and whether they are only part of it).
    private static func cellEvidence(for entry: NoteGrouping.Entry, cells: [NoteLayout.CellCandidate],
                                     reads: [[Int]: CellRead]) -> [NoteEvidence.Reading] {
        var result: [NoteEvidence.Reading] = []
        for kind in NoteGrouping.FieldKind.allCases {
            guard let field = entry.field(kind) else { continue }
            let members = cells.filter { !$0.strokeIndices.isEmpty && Set($0.strokeIndices).isSubset(of: Set(field.strokeIndices)) }
            let whole = members.count == 1 && members[0].strokeIndices == field.strokeIndices
            let sole = Set(entry.fields.map(\.strokeIndices)).count == 1   // one cell holds several fields
            for cell in members {
                guard let read = reads[cell.strokeIndices] else { continue }
                // A cell that holds two fields (`nong fu shi ji farmers market`) is read as a line, not as either field.
                let shared = entry.fields.filter { Set(cell.strokeIndices).isSubset(of: Set($0.strokeIndices)) }.count > 1
                for reading in tagged(read) {
                    var r = reading
                    r.field = sole || shared ? nil : kind
                    r.partial = !whole
                    if !result.contains(r) { result.append(r) }
                }
            }
        }
        return result
    }

    private static func tagged(_ read: CellRead) -> [NoteEvidence.Reading] {
        if !read.evidence.isEmpty { return read.evidence.map { var r = $0; r.scope = .cell; return r } }
        var list = [NoteEvidence.Reading(text: read.text, engine: .pencilKit, scope: .cell)]
        if let source = read.sourceText, source != read.text { list.append(.init(text: source, engine: .pencilKit, scope: .cell)) }
        for reading in read.readings where reading != read.text { list.append(.init(text: reading, engine: .vision, scope: .cell)) }
        return list
    }

    /// Layout cuts a row wherever there is a small gap, which also splits one word (`你 | 好`) or one Pinyin field
    /// (`hǎo | xiang`) written with ordinary spacing. Neighbouring cells of the same writing size with only a tight
    /// gap between them are one piece of writing, so they are read together, with the whole piece's context.
    /// A clear gap, or a change of writing size (Pinyin beside Hanzi), still separates cells.
    static func mergedCells(_ rows: [NoteLayout.RowCandidate]) -> [NoteLayout.CellCandidate] {
        var result: [NoteLayout.CellCandidate] = []
        for row in rows {
            var current: NoteLayout.CellCandidate?
            for cell in row.cells {
                if var open = current, let gap = cell.gapBefore,
                   gap.evidence == .tightGap, gap.scaleRatio < NoteLayout.scaleChangeRatio {
                    open.strokeIndices = (open.strokeIndices + cell.strokeIndices).sorted()
                    open.bounds = open.bounds.union(cell.bounds)
                    open.scale = max(open.scale, cell.scale)
                    current = open
                } else {
                    if let open = current { result.append(open) }
                    current = cell
                }
            }
            if let open = current { result.append(open) }
        }
        return result
    }

    private static func line(for entry: NoteGrouping.Entry, evidence: [NoteEvidence.Reading], vocabulary: StarterVocabulary) -> RecognizedLine? {
        guard !entry.fields.isEmpty, !entry.bounds.isEmpty else { return nil }
        let resolved = FieldResolver.resolve(entry: entry, readings: evidence, vocabulary: vocabulary)
        #if DEBUG
        print("RESOLVED text=\(resolved.cleanText) pinyin=\(resolved.pinyin.status.rawValue) hanzi=\(resolved.hanzi.status.rawValue) english=\(resolved.english.status.rawValue)")
        #endif
        var line = RecognizedLine(text: resolved.cleanText, bounds: entry.bounds)
        line.strokeIndices = entry.strokeIndices
        line.fieldStrokes = Dictionary(uniqueKeysWithValues: NoteGrouping.FieldKind.allCases.compactMap { kind in
            entry.field(kind).map { (kind, $0.strokeIndices) }
        })
        line.resolved = resolved
        line.alsoRead = [entry.text]
        // Raw OCR readings are diagnostics (`resolved.diagnostics`). They are not "other readings" and not alternatives.
        var notes: [String] = []
        if let doubt = resolved.reviewNote { notes.append(doubt) }
        // Grouping's own doubts: a Pinyin that fits no Hanzi reading, or several Hanzi runs in one cell.
        let explained = vocabulary.proposal(forRecognizedText: resolved.cleanText) != nil
        notes += entry.uncertainty.filter { ($0.contains("doesn't match") && !explained && resolved.pinyin.status != .confirmed) || $0.hasPrefix("Several Hanzi runs") }
        if !notes.isEmpty || !resolved.inkReplacementIsSafe {
            line.reviewNote = notes.isEmpty ? resolved.reviewNote : notes.joined(separator: "; ")
            line.inkEditSuppressed = true
        }
        return line
    }
}
