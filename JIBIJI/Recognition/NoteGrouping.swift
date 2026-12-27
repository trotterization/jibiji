import CoreGraphics
import Foundation

/// Final note grouping: turns layout candidates plus the text read from each cell into vocabulary entries
/// (Hanzi, Pinyin, English). Pure and always compiled; it never recognizes ink and never changes a drawing.
/// Layout only proposes cells. Here the recognized text and layout together decide who belongs with whom.
enum NoteGrouping {
    enum FieldKind: String, Sendable, CaseIterable {
        case hanzi = "Hanzi", pinyin = "Pinyin", english = "English"
    }

    /// One field of an entry and where it came from on the page.
    struct Field: Equatable, Sendable {
        var text: String
        /// Cell text as read, when the field came from part of a cell.
        var cellText: String
        var strokeIndices: [Int]
        var bounds: CGRect
    }

    enum Arrangement: String, Sendable {
        case oneCell = "one cell", sideBySide = "side by side", stacked = "stacked", single = "single field"
    }

    struct Entry: Equatable, Sendable {
        var hanzi: Field?
        var pinyin: Field?
        var english: Field?
        var arrangement: Arrangement
        /// Plain-language reasons this entry is uncertain (empty when nothing stands out).
        var uncertainty: [String]

        var missing: [FieldKind] { FieldKind.allCases.filter { field($0) == nil } }
        var fields: [Field] { [hanzi, pinyin, english].compactMap { $0 } }
        var bounds: CGRect { fields.dropFirst().reduce(fields.first?.bounds ?? .zero) { $0.union($1.bounds) } }
        var strokeIndices: [Int] { Array(Set(fields.flatMap(\.strokeIndices))).sorted() }

        func field(_ kind: FieldKind) -> Field? {
            switch kind { case .hanzi: hanzi; case .pinyin: pinyin; case .english: english }
        }

        var text: String { fields.map(\.text).joined(separator: " ") }
    }

    /// One cell's text. `nil` means nothing was read.
    struct Reading: Equatable, Sendable {
        var cell: NoteLayout.CellCandidate
        var text: String?
        /// Each engine's own reading of the cell. Used only to see where Pinyin ends in a run of cells, never as a value.
        var engines: [String: String] = [:]
    }

    // MARK: - Parsing one cell's text

    private static let toneMarked = Set("āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜĀÁǍÀĒÉĚÈĪÍǏÌŌÓǑÒŪÚǓÙ")

    struct Parsed: Equatable, Sendable {
        var hanzi: String?
        var pinyin: String?
        var english: String?
        /// Latin text that is valid Pinyin syllables but has no tone marks and no Hanzi context yet.
        var ambiguousLatin: String?
        var notes: [String] = []
    }

    /// Splits text into Hanzi, tone-marked or vocabulary-known Pinyin, and English. Bare Latin that merely
    /// looks like syllables is held back as `ambiguousLatin` until an anchor's Hanzi can confirm it.
    static func parse(_ text: String, vocabulary: StarterVocabulary = .standard) -> Parsed {
        var result = Parsed()
        let runs = StarterVocabulary.hanziRuns(in: text)
        if runs.count == 1 {
            result.hanzi = runs[0]
        } else if runs.count > 1 {
            result.hanzi = runs[0]
            result.notes.append("Several Hanzi runs in one cell (\(runs.joined(separator: ", "))); kept the first")
        }

        let latin = text.unicodeScalars.map { (0x3400...0x9FFF).contains($0.value) ? " " : String($0) }.joined()
        let tokens = latin.split { !($0.isLetter || $0 == "'" || $0 == "’") }.map(String.init)
        guard !tokens.isEmpty else { return result }

        let folded = tokens.map { StarterVocabulary.latinTokens($0).joined() }
        let start = tokens.indices.first { i in
            toneMarked.contains(where: tokens[i].contains) || hasDiacritic(tokens[i]) || vocabularyKnows(Array(folded[i...]), vocabulary)
        }
        // A word with a tone-like diacritic was meant as Pinyin even when OCR garbled it (`hňo`): it stays in the
        // Pinyin position and is validated later. It is never filed as English.
        guard let start, isSyllable(folded[start]) || hasDiacritic(tokens[start]) else {
            // Syllables that spell one dictionary word together (`hu tou she wei`) are that word's Pinyin, even with no
            // Hanzi beside them and a syllable that is also English (`she`).
            if tokens.count >= 2, NoteReading.spellsOneWord(tokens.joined(separator: " "), vocabulary: vocabulary) {
                result.pinyin = tokens.joined(separator: " ")
            } else if tokens.allSatisfy({ isSyllable(StarterVocabulary.latinTokens($0).joined()) }) {
                result.ambiguousLatin = tokens.joined(separator: " ")
            } else {
                result.english = tokens.joined(separator: " ")
            }
            return result
        }
        var end = start + 1
        while end < tokens.count, isSyllable(folded[end]) || hasDiacritic(tokens[end]) { end += 1 }
        if let hanzi = result.hanzi, let cut = readingEnd(of: hanzi, in: Array(tokens[start..<end]), vocabulary: vocabulary) { end = start + cut }
        result.pinyin = tokens[start..<end].joined(separator: " ")
        let rest = Array(tokens[..<start]) + Array(tokens[end...])
        if !rest.isEmpty { result.english = rest.joined(separator: " ") }
        return result
    }

    static func hasDiacritic(_ token: String) -> Bool {
        token.decomposedStringWithCanonicalMapping.unicodeScalars.contains { (0x0300...0x036F).contains($0.value) && $0.value != 0x0308 }
            || token.precomposedStringWithCanonicalMapping.contains { !$0.isASCII && $0.isLetter && !(0x3400...0x9FFF).contains($0.unicodeScalars.first!.value) }
    }

    private static func vocabularyKnows(_ folded: [String], _ vocabulary: StarterVocabulary) -> Bool {
        vocabulary.entries.contains { entry in
            let syllables = entry.syllables
            guard folded.count >= 1 else { return false }
            return folded.joined().hasPrefix(syllables.joined()) && !syllables.isEmpty
        }
    }

    private static let initials = ["zh", "ch", "sh", "b", "p", "m", "f", "d", "t", "n", "l", "g", "k", "h", "j", "q", "x", "r", "z", "c", "s", "y", "w"]
    private static let finals: Set<String> = [
        "a", "o", "e", "ai", "ei", "ao", "ou", "an", "en", "ang", "eng", "ong", "er", "i", "ia", "ie", "iao", "iu", "ian", "in",
        "iang", "ing", "iong", "u", "ua", "uo", "uai", "ui", "uan", "un", "uang", "ue", "v",
    ]

    /// One or more Pinyin syllables written together ("fuze", "haoxiang"), tones and ü folded away. Permissive on purpose.
    static func isSyllable(_ folded: String) -> Bool {
        guard !folded.isEmpty, folded.count <= 16, folded.allSatisfy({ $0.isASCII && $0.isLetter }) else { return false }
        let letters = Array(folded)
        // reachable[i]: the first i letters split into valid syllables.
        var reachable = [Bool](repeating: false, count: letters.count + 1)
        reachable[0] = true
        for end in 1...letters.count {
            for start in max(0, end - 6)..<end where reachable[start] && isOneSyllable(String(letters[start..<end])) {
                reachable[end] = true
                break
            }
        }
        return reachable[letters.count]
    }

    private static func isOneSyllable(_ folded: String) -> Bool {
        if finals.contains(folded) { return true }
        return initials.contains { initial in
            guard folded.hasPrefix(initial) else { return false }
            let final = String(folded.dropFirst(initial.count))
            // A bare "o" final only follows b, p, m, f (and w); so "to", "so", "no" are English, not Pinyin.
            if final == "o" { return ["b", "p", "m", "f", "w"].contains(initial) }
            return finals.contains(final)
        }
    }

    // MARK: - Grouping

    /// Groups cells into entries. `readings` are the cells of every row in reading order.
    private struct Piece {
        var reading: Reading
        var parsed: Parsed
        var cellText: String
    }

    /// Latin writing right beside a Hanzi that is *almost* the start of its romanization (`ho` for 好 `hao`) is
    /// Pinyin the recognizer lost a tone mark from, not English. It is filed as Pinyin, where it fails validation and
    /// stays unresolved, instead of becoming the English field. Stacked writing is not judged this way.
    private static func reclassifyMisreadPinyin(_ input: [Piece], vocabulary: StarterVocabulary) -> [Piece] {
        var pieces = input
        for index in pieces.indices {
            let p = pieces[index]
            guard p.parsed.hanzi == nil, p.parsed.pinyin == nil, let english = p.parsed.english else { continue }
            let letters = StarterVocabulary.latinTokens(english).joined()
            guard letters.count >= 2 else { continue }
            let cell = p.reading.cell.bounds
            let anchor = pieces.filter { a in
                guard let hanzi = a.parsed.hanzi, !hanzi.isEmpty else { return false }
                let b = a.reading.cell.bounds
                return cell.minX >= b.maxX - 1 && min(b.maxY, cell.maxY) - max(b.minY, cell.minY) > 0.3 * min(b.height, cell.height)
            }.min { $0.reading.cell.bounds.maxX < $1.reading.cell.bounds.maxX ? false : true }
            guard let hanzi = anchor?.parsed.hanzi else { continue }
            let rom = ReadingCrossCheck.romanizations(of: hanzi)
            let vocab = vocabulary.entries.filter { $0.hanzi.hasPrefix(hanzi) }.map { $0.syllables.joined() }
            let near = letters.count <= 8 && (rom + vocab).contains { target in
                !target.isEmpty && ((max(1, letters.count - 1))...(letters.count + 1)).contains { n in
                    n <= target.count && StarterVocabulary.editDistance(letters, String(target.prefix(n))) <= 1
                }
            }
            // Pinyin and English written as one run (`nong fu shi ji farmers market`) with the Pinyin misread as English
            // words (`none fu shi ji`): the leading words that spell the Hanzi's reading, within a few letters, are the
            // Pinyin, and the rest stays English.
            let words = english.split(separator: " ").map(String.init)
            if !near, let lead = (rom + vocab).compactMap({ StarterVocabulary.leadingRun(of: words, near: $0) }).min(by: { $0.distance < $1.distance }) {
                var parsed = p.parsed
                parsed.pinyin = words[..<lead.count].joined(separator: " ")
                parsed.english = lead.count < words.count ? words[lead.count...].joined(separator: " ") : nil
                parsed.notes.append("“\(parsed.pinyin!)” looks like a misread Pinyin for \(hanzi)")
                pieces[index].parsed = parsed
                continue
            }
            if near {
                var parsed = p.parsed
                parsed.pinyin = english
                parsed.english = nil
                parsed.notes.append("“\(english)” looks like a misread Pinyin for \(hanzi)")
                pieces[index].parsed = parsed
            }
        }
        return pieces
    }

    /// Whether `latin` spells the Hanzi, in the system's reading of them or any the dictionary has (长: zhang, chang).
    private static func spells(_ hanzi: String, latin: String) -> Bool {
        if PinyinContextHint.matches(hanzi: hanzi, latin: latin) { return true }
        guard let letters = PinyinContextHint.latinLetters(latin) else { return false }
        return ReadingCrossCheck.romanizations(of: hanzi).contains(letters)
    }

    /// Whether `latin` spells a longer dictionary word that begins with the Hanzi: only the start of the word was written in
    /// Hanzi (`hǎo xiang` under 好, for 好像).
    private static func spellsLongerWord(_ hanzi: String, latin: String, vocabulary: StarterVocabulary) -> Bool {
        let letters = FieldValidation.letters(FieldValidation.words(latin))
        guard !letters.isEmpty else { return false }
        return vocabulary.entries.contains { $0.hanzi.hasPrefix(hanzi) && $0.hanzi != hanzi && $0.syllables.joined() == letters }
            || (Lexicon.ifLoaded?.rows(withHanziPrefix: hanzi).contains { $0.hanzi != hanzi && !$0.isReference && $0.letters == letters } ?? false)
    }

    /// The Hanzi written just before a piece on its row, if any.
    private static func hanziBefore(_ piece: Piece, in pieces: [Piece]) -> String? {
        let b = piece.reading.cell.bounds
        return pieces.filter { other in
            let h = other.reading.cell.bounds
            return other.parsed.hanzi != nil && h.maxX <= b.minX + 1 && min(h.maxY, b.maxY) - max(h.minY, b.minY) > 0.3 * min(h.height, b.height)
        }.max { $0.reading.cell.bounds.maxX < $1.reading.cell.bounds.maxX }?.parsed.hanzi
    }

    /// Many English words are also Pinyin syllables (`you`, `he`, `can`, `tea`). After Pinyin that already spells the whole
    /// Hanzi they are English: the number of `words` that are the Pinyin of `hanzi`, when others without tone marks follow.
    /// Nil when nothing is certain, and when the words go on to spell a longer dictionary word that begins with the Hanzi
    /// (`好 hǎo xiang`), unless what follows is one of the Hanzi's own meanings (`长 cháng long`, not 长龙).
    static func readingEnd(of hanzi: String, in words: [String], vocabulary: StarterVocabulary) -> Int? {
        guard words.count >= 2 else { return nil }
        let readings = Set(ReadingCrossCheck.romanizations(of: hanzi) + vocabulary.entries.filter { $0.hanzi == hanzi }.map { $0.syllables.joined() })
        guard let end = (1..<words.count).first(where: { readings.contains(FieldValidation.letters(Array(words[..<$0]))) }),
              !words[end...].contains(where: { hasDiacritic($0) || $0.contains(where: \.isNumber) }) else { return nil }
        if FieldResolver.isMeaning(words[end...].joined(separator: " "), of: hanzi, vocabulary: vocabulary) { return end }
        // An English word is more likely than the rest of a word hardly anyone uses (`说 shuō he says`, not 说合).
        let rarest = FieldValidation.isEnglishWord(words[end], vocabulary: vocabulary) ? 100 : 0
        let longer = Set(vocabulary.entries.filter { $0.hanzi.hasPrefix(hanzi) && $0.hanzi != hanzi }.map { $0.syllables.joined() }
            + (Lexicon.ifLoaded?.rows(withHanziPrefix: hanzi).filter { $0.hanzi != hanzi && !$0.isReference && $0.frequency >= rarest }.map(\.letters) ?? []))
        return (end + 1...words.count).contains { longer.contains(FieldValidation.letters(Array(words[..<$0]))) } ? nil : end
    }

    /// Pinyin and an English word that looks like a syllable, read as one cell (`nǐ you` beside 你).
    private static func splitEnglishFromPinyin(_ input: [Piece], vocabulary: StarterVocabulary) -> [Piece] {
        input.map { piece in
            guard piece.parsed.hanzi == nil, piece.parsed.english == nil, let pinyin = piece.parsed.pinyin,
                  let hanzi = hanziBefore(piece, in: input) else { return piece }
            let words = FieldValidation.words(pinyin)
            guard let end = readingEnd(of: hanzi, in: words, vocabulary: vocabulary) else { return piece }
            var piece = piece
            piece.parsed.pinyin = words[..<end].joined(separator: " ")
            piece.parsed.english = words[end...].joined(separator: " ")
            return piece
        }
    }

    /// Whether two of these cells, side by side, are each directly under or over Hanzi of their own. In notes set out in columns,
    /// `jí` under 集 and `zhào` under 照 share a row and happen to spell a word, but they are two notes.
    static func haveOwnHanzi(_ row: [NoteLayout.CellCandidate], hanzi: [NoteLayout.CellCandidate]) -> Bool {
        let owners = row.map { cell in
            Set(hanzi.filter { other in
                let gap = max(cell.bounds.minY - other.bounds.maxY, other.bounds.minY - cell.bounds.maxY)
                return gap >= -1 && gap <= 2 * max(cell.bounds.height, other.bounds.height)
                    && isInColumn(cell.bounds, other.bounds)
            }.map(\.strokeIndices))
        }.filter { !$0.isEmpty }
        return owners.indices.contains { i in owners[(i + 1)...].contains { $0.isDisjoint(with: owners[i]) } }
    }

    /// Pinyin written with a word space (`hǎo | xiang`) is several cells. A Pinyin piece followed on the same row by
    /// pieces that are only Pinyin syllables is one Pinyin field; its syllables are not English and are not lost.
    private static func joinLatinNeighbours(_ input: [Piece], vocabulary: StarterVocabulary) -> [Piece] {
        var pieces = input
        let hanzi = input.filter { $0.parsed.hanzi != nil }.map(\.reading.cell)
        var index = 0
        while index < pieces.count {
            let a = pieces[index]
            guard a.parsed.hanzi == nil, a.parsed.pinyin != nil, a.parsed.english == nil else { index += 1; continue }
            let next = pieces.indices.filter { $0 != index }.compactMap { j -> (Int, CGFloat)? in
                let b = pieces[j]
                guard b.parsed.hanzi == nil, b.parsed.english == nil, b.parsed.pinyin != nil || b.parsed.ambiguousLatin != nil else { return nil }
                let ab = a.reading.cell.bounds, bb = b.reading.cell.bounds
                let overlap = min(ab.maxY, bb.maxY) - max(ab.minY, bb.minY)
                let gap = bb.minX - ab.maxX
                let reach = 3.5 * max(a.reading.cell.scale, b.reading.cell.scale, 12)
                guard overlap > 0.4 * min(ab.height, bb.height), gap >= -1, gap <= reach,
                      !haveOwnHanzi([a.reading.cell, b.reading.cell], hanzi: hanzi) else { return nil }
                return (j, gap)
            }.min { $0.1 < $1.1 }
            guard let (j, _) = next else { index += 1; continue }
            let b = pieces[j]
            // `你 | nǐ | you`: the Pinyin is already whole, so the next word is English, however much it looks like a syllable.
            let own = FieldValidation.words(a.parsed.pinyin!)
            if let hanzi = hanziBefore(a, in: pieces),
               readingEnd(of: hanzi, in: own + FieldValidation.words(b.cellText), vocabulary: vocabulary) == own.count {
                pieces[j].parsed = Parsed(ambiguousLatin: b.cellText)
                index += 1
                continue
            }
            let cell = NoteLayout.CellCandidate(
                strokeIndices: (a.reading.cell.strokeIndices + b.reading.cell.strokeIndices).sorted(),
                bounds: a.reading.cell.bounds.union(b.reading.cell.bounds), column: a.reading.cell.column,
                scale: max(a.reading.cell.scale, b.reading.cell.scale), gapBefore: a.reading.cell.gapBefore)
            let text = a.cellText + " " + b.cellText
            pieces[index] = Piece(reading: .init(cell: cell, text: text), parsed: parse(text, vocabulary: vocabulary), cellText: text)
            pieces.remove(at: j)
            index = 0   // the joined piece may take the next syllable too
        }
        return pieces
    }

    private static func isHanziOnly(_ piece: Piece) -> Bool {
        piece.parsed.hanzi != nil && piece.parsed.pinyin == nil && piece.parsed.english == nil && piece.parsed.ambiguousLatin == nil
    }

    /// One word written with ordinary spacing can reach grouping as two cells (`农夫市 | 集`) when a character sits a
    /// little apart or is drawn smaller, which layout reads as a change of writing size. Hanzi-only neighbours on the same
    /// row, less than about a character apart with nothing between them, are one run of Hanzi.
    private static func joinHanziNeighbours(_ input: [Piece], vocabulary: StarterVocabulary) -> [Piece] {
        var pieces = input
        var joined = true
        while joined {
            joined = false
            search: for i in pieces.indices where isHanziOnly(pieces[i]) {
                for j in pieces.indices where j != i && isHanziOnly(pieces[j]) {
                    let a = pieces[i].reading.cell.bounds, b = pieces[j].reading.cell.bounds
                    let gap = b.minX - a.maxX
                    let overlap = min(a.maxY, b.maxY) - max(a.minY, b.minY)
                    guard gap >= -1, gap <= 0.8 * max(a.height, b.height), overlap > 0.5 * min(a.height, b.height) else { continue }
                    let between = pieces.indices.contains { k in
                        let c = pieces[k].reading.cell.bounds
                        return k != i && k != j && c.minX >= a.maxX - 1 && c.maxX <= b.minX + 1 && min(c.maxY, a.maxY) - max(c.minY, a.minY) > 0
                    }
                    guard !between else { continue }
                    let cell = NoteLayout.CellCandidate(
                        strokeIndices: (pieces[i].reading.cell.strokeIndices + pieces[j].reading.cell.strokeIndices).sorted(),
                        bounds: a.union(b), column: pieces[i].reading.cell.column,
                        scale: max(pieces[i].reading.cell.scale, pieces[j].reading.cell.scale), gapBefore: pieces[i].reading.cell.gapBefore)
                    let text = pieces[i].cellText + pieces[j].cellText
                    pieces[i] = Piece(reading: .init(cell: cell, text: text), parsed: parse(text, vocabulary: vocabulary), cellText: text)
                    pieces.remove(at: j)
                    joined = true
                    break search
                }
            }
        }
        return pieces
    }

    /// Layout cuts Latin writing at any gap, so `xue xi shi ji study fair` can arrive as `xue | xi shi ji study | fair`, and
    /// a cell may hold the end of the Pinyin and the start of the English. The cells beside one Hanzi word are one run of
    /// writing. Where one engine's reading of that run begins with the Hanzi's own reading, the run belongs to the note:
    /// those words are the Pinyin and the rest is English. Anything else is left as it was.
    private static func joinLatinRuns(_ input: [Piece], vocabulary: StarterVocabulary) -> [Piece] {
        var pieces = input
        for anchor in input where isHanziOnly(anchor) {
            guard let hanzi = anchor.parsed.hanzi else { continue }
            let a = anchor.reading.cell.bounds
            let right = pieces.filter { piece in
                let b = piece.reading.cell.bounds
                return b.minX >= a.maxX - 1 && min(a.maxY, b.maxY) - max(a.minY, b.minY) > 0.3 * min(a.height, b.height)
            }.sorted { $0.reading.cell.bounds.minX < $1.reading.cell.bounds.minX }
            var chain: [Piece] = []
            for piece in right {
                let cell = piece.reading.cell
                let gap = cell.bounds.minX - (chain.last?.reading.cell.bounds.maxX ?? a.maxX)
                let reach = chain.last.map { 3.5 * max($0.reading.cell.scale, cell.scale, 12) } ?? 2 * a.height
                guard piece.parsed.hanzi == nil, gap <= reach else { break }
                chain.append(piece)
            }
            guard chain.count >= 2 else { continue }

            let targets = ReadingCrossCheck.romanizations(of: hanzi)
                + vocabulary.entries.filter { $0.hanzi == hanzi }.map { $0.syllables.joined() }
            let names = Set(chain.flatMap { $0.reading.engines.keys }).sorted()
            let views = names.map { name in chain.map { FieldValidation.words($0.reading.engines[name] ?? $0.cellText) } }
                + [chain.map { FieldValidation.words($0.cellText) }]
            var best: (view: [[String]], count: Int, distance: Int)?
            for view in views {
                for target in targets {
                    guard let lead = StarterVocabulary.leadingRun(of: view.flatMap { $0 }, near: target),
                          best == nil || lead.distance < best!.distance else { continue }
                    best = (view, lead.count, lead.distance)
                }
            }
            if best == nil {
                // Only the start of a word is written in Hanzi (`好 | hao | xiang`): the run is its Pinyin when it spells, letter
                // for letter, a word that begins with that Hanzi. `他 | ta | he` spells none, so `he` stays English.
                let longer = Set(vocabulary.entries.filter { $0.hanzi.hasPrefix(hanzi) && $0.hanzi != hanzi }.map { $0.syllables.joined() }
                    + (Lexicon.ifLoaded?.rows(withHanziPrefix: hanzi).filter { $0.hanzi != hanzi && !$0.isReference }.map(\.letters) ?? []))
                for view in views {
                    let words = view.flatMap { $0 }
                    for count in stride(from: words.count, to: view[0].count, by: -1) where count > (best?.count ?? 0) {
                        if longer.contains(FieldValidation.letters(Array(words[..<count]))) { best = (view, count, 0) }
                    }
                }
            }
            guard let best else { continue }

            func joined(_ range: Range<Int>, _ parsed: Parsed, _ text: String) -> Piece {
                let cells = chain[range].map(\.reading.cell)
                let cell = NoteLayout.CellCandidate(
                    strokeIndices: cells.flatMap(\.strokeIndices).sorted(), bounds: cells.reduce(CGRect.null) { $0.union($1.bounds) },
                    column: cells[0].column, scale: cells.map(\.scale).max() ?? 0, gapBefore: cells[0].gapBefore)
                return Piece(reading: .init(cell: cell, text: text), parsed: parsed, cellText: text)
            }
            let words = best.view.flatMap { $0 }
            let pinyin = words[..<best.count].joined(separator: " ")
            let english = words[best.count...].joined(separator: " ")
            var boundary: Int?
            var total = 0
            for (index, cellWords) in best.view.enumerated() {
                total += cellWords.count
                if total == best.count { boundary = index + 1; break }
            }
            var replacements: [Piece]
            if let boundary {
                // The Pinyin ends where a cell ends: two fields with their own strokes.
                if boundary == 1, chain.count == 2 { continue }   // already one cell each
                replacements = [joined(0..<boundary, Parsed(pinyin: pinyin), pinyin)]
                if boundary < chain.count, !english.isEmpty {
                    replacements.append(joined(boundary..<chain.count, Parsed(english: english), english))
                }
            } else {
                replacements = [joined(0..<chain.count, Parsed(pinyin: pinyin, english: english.isEmpty ? nil : english), words.joined(separator: " "))]
            }
            let taken = Set(chain.map(\.reading.cell.strokeIndices))
            let at = pieces.firstIndex { taken.contains($0.reading.cell.strokeIndices) } ?? pieces.count
            // Removed before the joined pieces go in: a joined piece made of one cell has that cell's own strokes.
            pieces.removeAll { taken.contains($0.reading.cell.strokeIndices) }
            pieces.insert(contentsOf: replacements, at: min(at, pieces.count))
        }
        return pieces
    }

    static func entries(from readings: [Reading], vocabulary: StarterVocabulary = .standard) -> [Entry] {
        let read = readings.compactMap { reading -> Piece? in
            guard let text = reading.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            return Piece(reading: reading, parsed: parse(text, vocabulary: vocabulary), cellText: text)
        }
        let runs = joinLatinRuns(joinHanziNeighbours(read, vocabulary: vocabulary), vocabulary: vocabulary)
        let pieces = joinLatinNeighbours(splitEnglishFromPinyin(
            reclassifyMisreadPinyin(runs, vocabulary: vocabulary), vocabulary: vocabulary), vocabulary: vocabulary)

        func field(_ text: String, _ piece: Piece) -> Field {
            Field(text: text, cellText: piece.cellText, strokeIndices: piece.reading.cell.strokeIndices, bounds: piece.reading.cell.bounds)
        }

        // Anchors: pieces that carry Hanzi. Each starts an entry, keeping anything written in the same cell.
        var entries: [Entry] = []
        var anchorPieces: [Int] = []
        for (index, piece) in pieces.enumerated() where piece.parsed.hanzi != nil {
            var entry = Entry(hanzi: field(piece.parsed.hanzi!, piece), arrangement: .single, uncertainty: piece.parsed.notes)
            if let pinyin = piece.parsed.pinyin ?? piece.parsed.ambiguousLatin.map({ $0 }), piece.parsed.english == nil || piece.parsed.pinyin != nil {
                entry.pinyin = field(pinyin, piece)
            }
            if let english = piece.parsed.english { entry.english = field(english, piece) }
            if entry.fields.count > 1 { entry.arrangement = .oneCell }
            entries.append(entry)
            anchorPieces.append(index)
        }

        // Candidate links: a loose Latin piece to an anchor, scored by layout and by compatibility.
        struct Link { var piece: Int; var anchor: Int; var score: Double; var asPinyin: Bool; var stacked: Bool; var note: String? }
        var links: [Link] = []
        for (pieceIndex, piece) in pieces.enumerated() where piece.parsed.hanzi == nil {
            for (entryIndex, anchorIndex) in anchorPieces.enumerated() {
                let anchor = pieces[anchorIndex].reading.cell
                guard let relation = relation(of: piece.reading.cell, to: anchor, anchors: anchorPieces.map { pieces[$0].reading.cell }) else { continue }
                let hanzi = entries[entryIndex].hanzi!.text
                var score = relation.score
                var note: String?
                var asPinyin = piece.parsed.pinyin != nil
                if let latin = piece.parsed.ambiguousLatin {
                    if spells(hanzi, latin: latin) { asPinyin = true; score += 4 }
                }
                if piece.parsed.pinyin != nil {
                    let matches = spells(hanzi, latin: piece.parsed.pinyin!)
                        || vocabulary.entries.contains { $0.hanzi == hanzi && StarterVocabulary.latinTokens($0.pinyin) == StarterVocabulary.latinTokens(piece.parsed.pinyin!) }
                    if matches { score += 4 } else if spellsLongerWord(hanzi, latin: piece.parsed.pinyin!, vocabulary: vocabulary) {
                        score += 3
                    } else if PinyinContextHint.romanizedLetters(of: hanzi) != nil {
                        score -= 1.5
                        note = "Pinyin “\(piece.parsed.pinyin!)” doesn't match the romanization of \(hanzi)"
                    }
                }
                if !asPinyin, let english = piece.parsed.english ?? piece.parsed.ambiguousLatin,
                   let proposal = vocabulary.proposal(forRecognizedText: hanzi + " " + english),
                   proposal.candidates.first?.hanzi == hanzi { score += 2 }
                else if !asPinyin, let english = piece.parsed.english ?? piece.parsed.ambiguousLatin,
                        FieldResolver.isMeaning(english, of: hanzi, vocabulary: vocabulary) { score += 2 }
                links.append(Link(piece: pieceIndex, anchor: entryIndex, score: score, asPinyin: asPinyin, stacked: relation.stacked, note: note))
            }
        }

        var used = Set<Int>()
        for (entry, piece) in stackedEnglish(pieces, anchors: anchorPieces, vocabulary: vocabulary) {
            guard entries[entry].english == nil, let text = pieces[piece].parsed.english ?? pieces[piece].parsed.ambiguousLatin else { continue }
            entries[entry].english = field(text, pieces[piece])
            used.insert(piece)
        }
        for link in links.sorted(by: { $0.score > $1.score }) where !used.contains(link.piece) && link.score > 0 {
            let piece = pieces[link.piece]
            var entry = entries[link.anchor]
            let text = link.asPinyin ? (piece.parsed.pinyin ?? piece.parsed.ambiguousLatin ?? "") : (piece.parsed.english ?? piece.parsed.ambiguousLatin ?? "")
            let kind: FieldKind = link.asPinyin ? .pinyin : .english
            guard !text.isEmpty, entry.field(kind) == nil else { continue }
            let value = field(text, piece)
            if kind == .pinyin { entry.pinyin = value } else { entry.english = value }
            if let rest = link.asPinyin ? piece.parsed.english : nil, entry.english == nil { entry.english = field(rest, piece) }
            if entry.arrangement == .single || entry.arrangement == .oneCell { entry.arrangement = link.stacked ? .stacked : .sideBySide }
            if let note = link.note { entry.uncertainty.append(note) }
            entries[link.anchor] = entry
            used.insert(link.piece)
        }

        // Three rows, `给 / gěi / give`: the English is too far from the Hanzi to be linked to it, but it is right under the
        // Pinyin that is. Taken only when it is a meaning the dictionary has, since a line below may be a note of its own.
        // And the name again beside its Pinyin (`北京 Běijīng Beijing`): the same letters twice, so the second is English.
        for index in pieces.indices where pieces[index].parsed.hanzi == nil && pieces[index].parsed.pinyin == nil && !used.contains(index) {
            let piece = pieces[index], cell = piece.reading.cell
            guard let text = piece.parsed.english ?? piece.parsed.ambiguousLatin else { continue }
            let near = entries.indices.filter { e in
                guard let hanzi = entries[e].hanzi?.text, let pinyin = entries[e].pinyin, entries[e].english == nil,
                      pinyin.strokeIndices != entries[e].hanzi?.strokeIndices else { return false }
                let b = pinyin.bounds, c = cell.bounds
                let under = c.minY >= b.maxY - 1 && c.minY - b.maxY <= max(80, 2 * c.height) && min(b.maxX, c.maxX) - max(b.minX, c.minX) > 0.3 * min(b.width, c.width)
                let beside = c.minX >= b.maxX - 1 && min(b.maxY, c.maxY) - max(b.minY, c.minY) > 0.3 * min(b.height, c.height)
                if under { return FieldResolver.isMeaning(text, of: hanzi, vocabulary: vocabulary) }
                return beside && FieldResolver.isName(text, of: hanzi, vocabulary: vocabulary)
            }
            guard let e = near.min(by: { abs(entries[$0].pinyin!.bounds.midY - cell.bounds.midY) < abs(entries[$1].pinyin!.bounds.midY - cell.bounds.midY) }) else { continue }
            entries[e].english = field(text, piece)
            used.insert(index)
        }

        // Leftover Latin pieces: a loose Pinyin and a loose English next to each other form a Hanzi-less entry.
        var leftovers = pieces.indices.filter { pieces[$0].parsed.hanzi == nil && !used.contains($0) }
        var orphans: [Entry] = []
        while let first = leftovers.first {
            leftovers.removeFirst()
            let piece = pieces[first]
            var entry = Entry(arrangement: .single, uncertainty: ["No Hanzi found for this entry"] + piece.parsed.notes)
            if let pinyin = piece.parsed.pinyin { entry.pinyin = field(pinyin, piece) }
            if let english = piece.parsed.english ?? (piece.parsed.pinyin == nil ? piece.parsed.ambiguousLatin : nil) { entry.english = field(english, piece) }
            if entry.pinyin == nil, entry.english == nil, let latin = piece.parsed.ambiguousLatin {
                entry.uncertainty.append("“\(latin)” could be Pinyin or English")
                entry.english = field(latin, piece)
            }
            if entry.pinyin != nil, entry.english == nil,
               let partner = leftovers.first(where: { other in
                   guard pieces[other].parsed.pinyin == nil,
                         let place = relation(of: pieces[other].reading.cell, to: piece.reading.cell, anchors: [piece.reading.cell])
                   else { return false }
                   // A lone syllable on the line below (`ha` under `mā má mǎ mà`) is a note of its own, not this one's English;
                   // only writing that reads as English is taken from another line.
                   return !place.stacked || pieces[other].parsed.english != nil
               }) {
                leftovers.removeAll { $0 == partner }
                let other = pieces[partner]
                if let english = other.parsed.english ?? other.parsed.ambiguousLatin {
                    entry.english = field(english, other)
                    entry.arrangement = relation(of: other.reading.cell, to: piece.reading.cell, anchors: [piece.reading.cell])?.stacked == true ? .stacked : .sideBySide
                }
            }
            orphans.append(entry)
        }

        var all = entries + orphans
        for index in all.indices {
            let hanzi = all[index].hanzi?.text
            if let hanzi, let pinyin = all[index].pinyin?.text,
               PinyinContextHint.romanizedLetters(of: hanzi) != nil,
               !spells(hanzi, latin: pinyin),
               !vocabulary.entries.contains(where: { $0.hanzi == hanzi && StarterVocabulary.latinTokens($0.pinyin) == StarterVocabulary.latinTokens(pinyin) }) {
                let note = "Pinyin “\(pinyin)” doesn't match the romanization of \(hanzi)"
                if !all[index].uncertainty.contains(note) { all[index].uncertainty.append(note) }
            }
            if let pinyin = all[index].pinyin?.text, !pinyin.contains(where: toneMarked.contains) {
                all[index].uncertainty.append("Pinyin has no tone marks")
            }
        }
        return all.sorted {
            let a = $0.bounds, b = $1.bounds
            return abs(a.minY - b.minY) > min(a.height, b.height) / 2 ? a.minY < b.minY : a.minX < b.minX
        }
    }

    /// Notes written one under another as Hanzi, Pinyin, English: each English lies between its own note and the next note's
    /// Hanzi, and nearer to those Hanzi than to its own. Returns which English belongs to which anchor (by its place in
    /// `anchors`) where the page settles it: the dictionary's meaning, then the gaps, then the arrangement repeating down the
    /// column. A line under a single note is left to the other rules.
    private static func stackedEnglish(_ pieces: [Piece], anchors: [Int], vocabulary: StarterVocabulary) -> [(entry: Int, piece: Int)] {
        func bounds(_ i: Int) -> CGRect { pieces[i].reading.cell.bounds }
        /// The first piece under `i` in its column, when it is close enough to belong with it.
        func under(_ i: Int) -> Int? {
            let a = bounds(i)
            let next = pieces.indices.filter { j in
                let b = bounds(j)
                return j != i && b.minY >= a.maxY - 1 && isInColumn(a, b)
            }.min { bounds($0).minY < bounds($1).minY }
            return next.flatMap { bounds($0).minY - a.maxY <= max(100, 2 * min(a.height, bounds($0).height)) ? $0 : nil }
        }
        func pinyin(under i: Int) -> Int? {
            guard let hanzi = pieces[i].parsed.hanzi, isHanziOnly(pieces[i]), let p = under(i), pieces[p].parsed.hanzi == nil, pieces[p].parsed.english == nil,
                  let latin = pieces[p].parsed.pinyin ?? pieces[p].parsed.ambiguousLatin,
                  spells(hanzi, latin: latin) || spellsLongerWord(hanzi, latin: latin, vocabulary: vocabulary) else { return nil }
            return p
        }
        func isEnglish(_ i: Int) -> Bool { pieces[i].parsed.hanzi == nil && pieces[i].parsed.pinyin == nil }
        var found: [(entry: Int, piece: Int)] = []
        var waiting: [(entry: Int, piece: Int)] = []
        for (entry, anchor) in anchors.enumerated().sorted(by: { bounds($0.element).minY < bounds($1.element).minY }) {
            guard let p = pinyin(under: anchor), let e = under(p), isEnglish(e), let text = pieces[e].parsed.english ?? pieces[e].parsed.ambiguousLatin,
                  let own = pieces[anchor].parsed.hanzi else { continue }
            guard let next = under(e), let other = pieces[next].parsed.hanzi else {
                waiting.append((entry, e))
                continue
            }
            let mine = FieldResolver.isMeaning(text, of: own, vocabulary: vocabulary), theirs = FieldResolver.isMeaning(text, of: other, vocabulary: vocabulary)
            let above = bounds(e).minY - bounds(p).maxY, below = bounds(next).minY - bounds(e).maxY
            // Written English first (`contribution / 贡献 / gòng xiàn`), the column has English over this note's Hanzi too.
            let englishFirst = pieces.indices.contains { i in isEnglish(i) && under(i) == anchor && !found.contains { $0.piece == i } }
            let belongs = mine != theirs ? mine
                : above < 0.5 * below ? true : below < 0.35 * above ? false
                : !englishFirst && pinyin(under: next) != nil
            if belongs { found.append((entry, e)) }
        }
        // With nothing close under it (the last of a column, or notes set well apart), another note in the column that is
        // arranged the same way shows that the third line is the English.
        let settled = found + waiting
        return found + waiting.filter { one in
            settled.contains { other in
                let a = bounds(anchors[other.entry]), b = bounds(anchors[one.entry])
                return other.entry != one.entry && min(a.maxX, b.maxX) - max(a.minX, b.minX) > 0.3 * min(a.width, b.width)
            }
        }
    }

    /// Whether one piece of writing is over or under the other. A short word drifts sideways when written by hand (`ní` a little
    /// left of 泥), so a small gap still counts.
    static func isInColumn(_ a: CGRect, _ b: CGRect) -> Bool {
        let overlap = min(a.maxX, b.maxX) - max(a.minX, b.minX)
        return overlap > 0.3 * min(a.width, b.width) || overlap >= -0.4 * max(a.height, b.height)
    }

    /// How a loose cell sits relative to an anchor, or nil when it can't belong to it: to the right on the same
    /// row, or in the same column directly below or above, with no other anchor in between.
    static func relation(of cell: NoteLayout.CellCandidate, to anchor: NoteLayout.CellCandidate,
                         anchors: [NoteLayout.CellCandidate]) -> (score: Double, stacked: Bool)? {
        let a = anchor.bounds, c = cell.bounds
        let verticalOverlap = min(a.maxY, c.maxY) - max(a.minY, c.minY)
        let others = anchors.filter { $0 != anchor }

        if c.minX >= a.maxX - 1, verticalOverlap > 0.3 * min(a.height, c.height) {
            let gap = c.minX - a.maxX
            let blocked = others.contains { $0.bounds.minX >= a.maxX - 1 && $0.bounds.maxX <= c.minX + 1
                && min($0.bounds.maxY, c.maxY) - max($0.bounds.minY, c.minY) > 0 }
            return blocked ? nil : (3 - Double(gap) / 400, false)
        }
        if isInColumn(a, c) {
            let below = c.minY >= a.maxY - 1, above = c.maxY <= a.minY + 1
            guard below || above else { return nil }
            let gap = below ? c.minY - a.maxY : a.minY - c.maxY
            let blocked = others.contains { other in
                let o = other.bounds
                let between = below ? (o.minY >= a.maxY - 1 && o.maxY <= c.minY + 1) : (o.maxY <= a.minY + 1 && o.minY >= c.maxY - 1)
                return between && min(o.maxX, c.maxX) - max(o.minX, c.minX) > 0
            }
            // Stacked fields belong to the nearest note. A field further away than about two lines of the anchor's own
            // writing is a different note, and the nearer note wins by distance, not by the small "above" bonus.
            if Double(gap) > max(60, 2 * Double(max(a.height, c.height))) { return nil }
            return blocked ? nil : ((below ? 2 : 2.5) - Double(gap) / 80, true)
        }
        return nil
    }
}
