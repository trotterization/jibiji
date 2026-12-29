import Foundation

/// An offline Mandarin–English dictionary: CC-CEDICT (CC BY-SA 4.0, see NOTICE.md), bundled as `Lexicon/CEDICT.tsv`.
///
/// It is a lookup table, not AI and not a recognizer. It never reads ink: given text that was already validated, it
/// supplies the Pinyin and English meanings that real dictionary entries have. No network, no cost, no upload.
final class Lexicon: @unchecked Sendable {
    struct Row: Sendable {
        var hanzi: String
        /// Dictionary spelling with tone digits, e.g. `hao3 xiang4`.
        var numbered: String
        var glosses: [String]
        /// Capitalised Pinyin: a name or place. Never offered from Pinyin alone.
        var isProperName: Bool
        /// A variant, old form or regional reading of another entry. Never offered from Pinyin alone.
        var isVariant: Bool
        /// How often the word occurs in a large corpus (jieba word list, MIT). 0 when the list does not have it.
        var frequency: Int = 0

        /// Toneless letters, joined: `haoxiang`.
        var letters: String { Lexicon.letters(of: numbered) }
        var tones: [Int] { numbered.split(separator: " ").map { Int($0.last.flatMap { String($0) } ?? "") ?? 5 } }
        var pinyin: String { Lexicon.toneMarked(numbered) }

        /// The meaning shown on a card: the first one or two real senses, trimmed.
        var gloss: String { Lexicon.shortGloss(glosses) }

        /// A name, a variant, a cross-reference (`used in 上聲`) or an entry with no usable meaning. Never the first offer
        /// when a real word with the same Hanzi or spelling exists.
        var isReference: Bool {
            if isProperName || isVariant || Lexicon.cleanSenses(glosses).isEmpty { return true }
            let first = glosses.first?.lowercased() ?? ""
            return first.hasPrefix("used in") || first.hasPrefix("abbr. for") || first.hasPrefix("see ")
        }

        /// An entry the existing suggestion matcher can use. Its glosses are the short gloss plus each sense.
        var entry: StarterVocabulary.Entry {
            let senses = Lexicon.cleanSenses(glosses)
            let glosses = ([gloss] + senses.prefix(8)).filter { !$0.isEmpty }
            // `Entry.candidate` reads the first gloss, so an entry always has one (empty when the dictionary gives no real sense).
            return .init(hanzi: hanzi, pinyin: pinyin, glosses: glosses.isEmpty ? [""] : glosses)
        }
    }

    private let rows: [Row]
    private let byHanzi: [String: [Int]]
    private let byFirst: [Character: [Int]]
    private let byLetters: [String: [Int]]
    private let byLength: [Int: [Int]]
    /// Toneless letters of each row, and how many of each letter a–z it has, so a spelling search can skip most rows cheaply.
    private let spelled: [[UInt8]]
    private let histogram: [[UInt8]]
    /// Names and variants, which a spelling-only search never offers. A flat array, so the search never copies a row to ask.
    private let excluded: [Bool]
    /// How common each reading of a character is in words: the corpus frequency of every longer word in which the
    /// character has that reading (`说` + `shuo1` counts 说话, 小说…). Keyed by character and lowercased numbered syllable.
    private let readingUse: [String: Int]

    var count: Int { rows.count }

    init(rows: [Row]) {
        self.rows = rows
        var hanzi: [String: [Int]] = [:], first: [Character: [Int]] = [:], letters: [String: [Int]] = [:], length: [Int: [Int]] = [:]
        for (index, row) in rows.enumerated() {
            hanzi[row.hanzi, default: []].append(index)
            if let c = row.hanzi.first { first[c, default: []].append(index) }
            let spelled = row.letters
            letters[spelled, default: []].append(index)
            length[spelled.count, default: []].append(index)
        }
        byHanzi = hanzi; byFirst = first; byLetters = letters; byLength = length
        var bytes: [[UInt8]] = [], counts: [[UInt8]] = []
        bytes.reserveCapacity(rows.count); counts.reserveCapacity(rows.count)
        for row in rows {
            let b = Array(row.letters.utf8)
            bytes.append(b); counts.append(Self.histogram(of: b))
        }
        spelled = bytes; histogram = counts
        excluded = rows.map { $0.isProperName || $0.isVariant }
        var use: [String: Int] = [:]
        for row in rows where row.hanzi.count > 1 && row.frequency > 0 {
            let syllables = row.numbered.lowercased().split(separator: " ")
            guard syllables.count == row.hanzi.count else { continue }
            for (character, syllable) in zip(row.hanzi, syllables) { use["\(character)\(syllable)", default: 0] += row.frequency }
        }
        readingUse = use
    }

    /// How everyday a reading is, among the readings of the same Hanzi: for one character, its share of the character's
    /// use in longer words, plus a little for each meaning the dictionary gives it. 说 shuō over shuì, 行 xíng over háng.
    private func everyday(_ row: Row, among rows: [Row]) -> Double {
        let senses = Double(Lexicon.cleanSenses(row.glosses).count) / 5
        guard row.hanzi.count == 1 else { return senses }
        let key = { (r: Row) in "\(r.hanzi)\(r.numbered.lowercased())" }
        let total = rows.filter { $0.hanzi == row.hanzi }.reduce(0) { $0 + (readingUse[key($1)] ?? 0) }
        return (total > 0 ? 2 * Double(readingUse[key(row)] ?? 0) / Double(total) : 0) + senses
    }

    /// Parses the tab-separated table (`simplified \t numbered pinyin \t gloss | gloss`).
    convenience init(tsv: String) {
        var rows: [Row] = []
        rows.reserveCapacity(130_000)
        for line in tsv.split(separator: "\n", omittingEmptySubsequences: true) {
            let fields = line.split(separator: "\t", maxSplits: 3, omittingEmptySubsequences: false)
            guard fields.count >= 3, Lexicon.isPinyin(fields[1]) else { continue }
            let glosses = fields[2].components(separatedBy: " | ")
            let proper = fields[1].first?.isUppercase == true
            let variant = glosses.allSatisfy { Lexicon.isVariantGloss($0) }
            rows.append(Row(hanzi: String(fields[0]), numbered: String(fields[1]), glosses: glosses, isProperName: proper, isVariant: variant,
                            frequency: fields.count > 3 ? Int(fields[3]) ?? 0 : 0))
        }
        self.init(rows: rows)
    }

    // MARK: - Shared instance

    private static let stateLock = NSLock()
    private static let loadLock = NSLock()
    /// Read and written only while holding `stateLock`.
    private final class State: @unchecked Sendable { var loaded: Lexicon?? }
    private static let state = State()

    private static func peek() -> Lexicon?? {
        stateLock.lock(); defer { stateLock.unlock() }
        return state.loaded
    }

    /// The bundled dictionary, or nil when the table is missing. Loads it (about a second) on first use and waits for it,
    /// so the app never calls this on the main thread: it reads `ifLoaded` and warms this up at launch.
    static var shared: Lexicon? {
        if let done = peek() { return done }
        loadLock.lock(); defer { loadLock.unlock() }
        if let done = peek() { return done }
        let loaded = Bundle.main.url(forResource: "CEDICT", withExtension: "tsv")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            .map { Lexicon(tsv: $0) }
        stateLock.lock(); state.loaded = .some(loaded); stateLock.unlock()
        return loaded
    }

    /// The dictionary if it has finished loading, else nil (never waits). Suggestions fall back to the curated list meanwhile.
    static var ifLoaded: Lexicon? {
        if let done = peek() { return done }
        warmUp()
        return nil
    }

    static func warmUp() { Task.detached(priority: .utility) { _ = Lexicon.shared } }

    // MARK: - Lookup

    func rows(forHanzi hanzi: String) -> [Row] { (byHanzi[hanzi] ?? []).map { rows[$0] } }

    /// Entries that begin with `prefix` (including an exact match).
    func rows(withHanziPrefix prefix: String) -> [Row] {
        guard let c = prefix.first else { return [] }
        return (byFirst[c] ?? []).map { rows[$0] }.filter { $0.hanzi.hasPrefix(prefix) }
    }

    func rows(forLetters letters: String) -> [Row] { (byLetters[letters] ?? []).map { rows[$0] } }

    /// Dictionary Pinyin for a Hanzi phrase, built word by word, so a phrase with no entry of its own still gets its
    /// tones (农夫市集 → 农夫 + 市集 → `nóngfū shìjí`). The phrase is split into dictionary words, longest first.
    /// With written Pinyin, the words' readings must spell the student's letters in order and agree with any tone marks
    /// the student wrote; a word whose matching readings differ only in tone (东西 dōngxī / dōngxi) keeps the letters
    /// untoned. With no written Pinyin, every word must have exactly one reading. Nil when some part is no dictionary
    /// word, the letters do not fit, or nothing would gain a tone.
    func pinyin(forPhrase hanzi: String, written: String?) -> String? { phraseReading(hanzi, written: written)?.pinyin }

    /// How a note's Pinyin compares with the dictionary's reading of its Hanzi.
    enum ReadingMatch: Equatable, Sendable {
        /// No Pinyin was written.
        case notWritten
        /// The right letters, with no tone mark that disagrees.
        case sameLetters
        /// The right letters with a tone mark that disagrees.
        case tonesDiffer
        /// A few letters off, or unreadable while the readers came that close.
        case misread
    }

    /// Whether `written` is the first whole syllables of `pinyin` with the rest left off (`dian` of `diànnǎo`), and no tone
    /// mark in it disagrees.
    static func isBeginning(_ written: String, of pinyin: String) -> Bool {
        let letters = foldedLetters(written), target = foldedLetters(pinyin)
        return letters.count >= 2 && letters.count < target.count && target.hasPrefix(letters)
            && PinyinValidator.analyze(words: FieldValidation.words(written)).isValid
            && NoteGrouping.isSyllable(String(target.dropFirst(letters.count)))
            && zip(markedLetters(written), markedLetters(pinyin)).allSatisfy { $0 == nil || $0 == $1 }
    }

    /// The tone mark on each letter, nil where there is none, so marks are compared where they stand and not just in order.
    private static func markedLetters(_ text: String) -> [Int?] {
        text.precomposedStringWithCanonicalMapping.flatMap { character -> [Int?] in
            let letters = foldedLetters(String(character)).count
            return letters == 0 ? [] : [writtenMarks(String(character)).first] + Array(repeating: nil, count: letters - 1)
        }
    }

    /// The dictionary's reading of a note's Hanzi, and how the note's Pinyin compares. Suggest and cards both use this, so
    /// they cannot disagree. Nil when the dictionary has no reading, or what was written is not close to it.
    /// `complete` is false when some word's tone could not be decided.
    func reading(of hanzi: String, in note: ResolvedNote) -> (pinyin: String, complete: Bool, match: ReadingMatch)? {
        let written = note.pinyin.isUsable ? note.pinyin.value : nil
        if let written, let toned = phraseReading(hanzi, written: written) { return (toned.pinyin, toned.complete, .sameLetters) }
        guard let known = phraseReading(hanzi, written: nil) else { return nil }
        let target = Lexicon.foldedLetters(known.pinyin)
        func close(_ text: String) -> Bool { StarterVocabulary.leadingRun(of: FieldValidation.words(text), near: target) != nil }
        if let written {
            if Lexicon.foldedLetters(written) == target { return (known.pinyin, known.complete, .tonesDiffer) }
            return close(written) || Lexicon.isBeginning(written, of: known.pinyin) ? (known.pinyin, known.complete, .misread) : nil
        }
        if note.pinyin.status == .absent { return (known.pinyin, known.complete, .notWritten) }
        return note.latinEvidence.contains(where: { close($0) || Lexicon.isBeginning($0, of: known.pinyin) }) ? (known.pinyin, known.complete, .misread) : nil
    }

    /// The dictionary's short meaning of a whole word with this reading; nil for names, variants and unlisted phrases.
    func gloss(of hanzi: String, pinyin: String) -> String? {
        gloss(of: hanzi, pinyin: pinyin, following: 1)
    }

    /// `following`: how many `see …` cross-references may still be followed (a place like 西安 has only "see 西安市").
    private func gloss(of hanzi: String, pinyin: String, following: Int) -> String? {
        let key = { (text: String) in text.precomposedStringWithCanonicalMapping.lowercased().filter { !$0.isWhitespace } }
        let all = rows(forHanzi: hanzi).filter { key($0.pinyin) == key(pinyin) }
        // The meaning a learner means, when the dictionary's first sense is not it (年 nián is "year", not "grain").
        if !all.isEmpty, let learner = LearnerMeanings.meaning(of: hanzi, pinyin: pinyin) { return learner }
        let matching = all.filter { !$0.gloss.isEmpty }
        if let real = matching.first(where: { !$0.isReference }) { return real.gloss }
        // Only for a name or place: a word's `see` points to a different word (大 dài → 大夫 dàifu, a doctor).
        if matching.isEmpty, following > 0,
           let target = all.lazy.filter(\.isProperName).compactMap({ Lexicon.reference(in: $0.glosses.first ?? "") }).first {
            return gloss(of: target.hanzi, pinyin: Lexicon.toneMarked(target.numbered), following: following - 1)
        }
        // The student wrote these Hanzi, so a name or place (中国), or a word whose only entry has a pronunciation note
        // (部分), still gets its meaning. Never a variant or a cross-reference.
        return matching.first { row in
            let first = row.glosses.first?.lowercased() ?? ""
            return !Lexicon.isVariantGloss(first) && !first.hasPrefix("used in")
        }?.gloss
    }

    /// Pinyin compared as spelling: case, spaces and the apostrophe between syllables (`píng'ān`, `píng ān`) say nothing
    /// about which word it is.
    static func spelling(_ pinyin: String) -> String {
        pinyin.precomposedStringWithCanonicalMapping.lowercased().filter { !$0.isWhitespace && !"'’".contains($0) }
    }

    /// Whether `english` is a meaning the dictionary gives this word with this reading: one of its senses, or several of
    /// them written together (`to know; to recognize`). A leading `to` or article and any note in brackets do not matter.
    /// Anything else, including the student's own paraphrase, is not: the dictionary cannot vouch for it.
    func confirms(_ english: String, as hanzi: String, pinyin: String) -> Bool {
        guard !english.contains("?"), !english.contains("？") else { return false }
        func key(_ text: String) -> String {
            var words = FieldValidation.words(text.replacingOccurrences(of: "\\([^)]*\\)", with: " ", options: .regularExpression).lowercased())
            if words.count > 1, ["to", "a", "an", "the"].contains(words[0]) { words.removeFirst() }
            return words.joined(separator: " ")
        }
        let rows = rows(forHanzi: hanzi).filter { Lexicon.spelling($0.pinyin) == Lexicon.spelling(pinyin) && !$0.isVariant }
        let senses = rows.flatMap { Lexicon.cleanSenses($0.glosses, readable: true) }
        let known = Set((senses + senses.flatMap { $0.components(separatedBy: ";") }).map(key)).subtracting([""])
        if known.contains(key(english)) { return true }
        let parts = english.components(separatedBy: CharacterSet(charactersIn: ";,；，")).map(key).filter { !$0.isEmpty }
        return parts.count > 1 && parts.allSatisfy(known.contains)
    }

    private func phraseReading(_ hanzi: String, written: String?) -> (pinyin: String, complete: Bool)? {
        let chars = Array(hanzi)
        guard !chars.isEmpty, chars.count <= 24,
              chars.allSatisfy({ $0.unicodeScalars.allSatisfy { (0x3400...0x9FFF).contains($0.value) } }) else { return nil }
        // The student's letters, folded as `foldedLetters` does, and the tone mark written on any of them.
        var target: [Character]?
        var markAt: [Int: Int] = [:]
        if let written {
            let toneOf: [UInt32: Int] = [0x0304: 1, 0x0301: 2, 0x030C: 3, 0x0300: 4]
            var letters: [Character] = []
            for ch in written.lowercased().replacingOccurrences(of: "×", with: "x").replacingOccurrences(of: "√", with: "v") {
                let scalars = String(ch).decomposedStringWithCanonicalMapping.unicodeScalars
                let base = scalars.filter { $0.isASCII && CharacterSet.letters.contains($0) }.map { Character($0) }
                guard !base.isEmpty else { continue }
                letters += base.map { $0 == "v" ? "u" : $0 }
                if let tone = scalars.compactMap({ toneOf[$0.value] }).first { markAt[letters.count - 1] = tone }
            }
            guard !letters.isEmpty else { return nil }
            target = letters
        }
        /// Whether a reading starting at letter `j` has the tone the student marked on each of its syllables.
        func agreesWithMarks(_ numbered: String, at j: Int) -> Bool {
            var position = j
            for syllable in numbered.split(separator: " ") {
                let count = Lexicon.letters(of: String(syllable)).count
                let tone = Int(syllable.last.map { String($0) } ?? "") ?? 5
                if (position..<(position + count)).contains(where: { markAt[$0].map { $0 != tone } ?? false }) { return false }
                position += count
            }
            return true
        }
        // Real words first; a name or variant reading only when the Hanzi has nothing else.
        func readings(_ word: String) -> [Row] {
            let all = rows(forHanzi: word)
            let real = all.filter { !$0.isReference }
            return real.isEmpty ? all : real
        }
        struct Piece { var text: String; var toned: Bool }
        var memo: [Int: [Piece]?] = [:]
        func solve(_ i: Int, _ j: Int) -> [Piece]? {
            if i == chars.count { return target == nil || j == target?.count ? [] : nil }
            let key = i * 10_000 + j
            if let known = memo[key] { return known }
            var found: [Piece]?
            for end in stride(from: min(chars.count, i + 8), to: i, by: -1) where found == nil {
                let rows = readings(String(chars[i..<end]))
                guard !rows.isEmpty else { continue }
                var spellings: [String: Set<String>] = [:]   // letters → the distinct tone readings with those letters
                for row in rows { spellings[row.letters, default: []].insert(row.numbered.lowercased()) }
                if let target {
                    for (letters, numbered) in spellings.sorted(by: { $0.key.count > $1.key.count }) where found == nil {
                        guard !letters.isEmpty, j + letters.count <= target.count,
                              String(target[j..<(j + letters.count)]) == letters else { continue }
                        // Readings that contradict a tone the student wrote are out; if none is left, so is this split.
                        let fitting = numbered.filter { agreesWithMarks($0, at: j) }
                        guard !fitting.isEmpty, let rest = solve(end, j + letters.count) else { continue }
                        let piece = fitting.count == 1 ? Piece(text: Lexicon.toneMarked(fitting.first!), toned: true)
                                                       : Piece(text: letters, toned: false)
                        found = [piece] + rest
                    }
                } else if spellings.count == 1, let numbered = spellings.first?.value, numbered.count == 1,
                          let rest = solve(end, 0) {
                    found = [Piece(text: Lexicon.toneMarked(numbered.first!), toned: true)] + rest
                }
            }
            memo[key] = .some(found)
            return found
        }
        guard let pieces = solve(0, 0), pieces.contains(where: \.toned) else { return nil }
        return (pieces.map(\.text).joined(separator: " "), pieces.allSatisfy(\.toned))
    }

    // MARK: - Candidate selection for the suggestion matcher

    /// The few dictionary entries worth trying for a note's validated text, best first. The suggestion matcher then
    /// decides whether any of them really fits (tones, written English, contradictions).
    ///
    /// - One Hanzi run: its own entries (every reading), plus longer words that begin with it when the written Pinyin
    ///   spells that word.
    /// - Pinyin only: entries that spell exactly the written syllables, if the Pinyin carries tone marks or is at least
    ///   two syllables. A single toneless syllable (`me`, `he`) is too likely to be English to look up.
    /// `latinIsPinyin`: whether the Latin text is known to be the note's Pinyin (true), known not to be (false: no
    /// Pinyin-only lookup at all), or unknown (nil: only tone-marked or multi-syllable Pinyin is looked up).
    func candidates(forText text: String, latinIsPinyin: Bool? = nil) -> [Row] {
        let runs = StarterVocabulary.hanziRuns(in: text)
        let pairs = StarterVocabulary.latinTokenPairs(text)
        let tokens = pairs.map(\.folded)
        let writtenLetters = tokens.joined()

        if runs.count > 1 { return [] }
        if let run = runs.first {
            var out = rows(forHanzi: run)
            if !writtenLetters.isEmpty {
                for row in rows(withHanziPrefix: run) where row.hanzi != run && !row.isProperName && writtenLetters.contains(row.letters) {
                    out.append(row)
                }
            }
            return Array(ranked(out, written: pairs).prefix(6))
        }

        guard !tokens.isEmpty, latinIsPinyin != false else { return [] }
        let toned = pairs.contains { $0.raw != $0.folded }
        var found: [Row] = []
        // Any contiguous run of the written words may be the Pinyin (the rest is English).
        for start in tokens.indices {
            var letters = ""
            for end in start..<min(tokens.count, start + 6) {
                letters += tokens[end]
                let words = end - start + 1
                // A single plain word (`like`, `long`) is English until the note says it is Pinyin.
                guard toned || words >= 2 || latinIsPinyin == true else { continue }
                found += rows(forLetters: letters).filter { !$0.isReference && $0.hanzi.count >= 1 }
            }
        }
        return Array(ranked(found, written: Array(pairs)).prefix(6))
    }

    /// Dictionary words that begin with the written Hanzi and whose spelling is close to what the recognizers produced.
    ///
    /// Handwritten Pinyin is often read as scraps (`xú`, `xve`) with the right answer only among the lower-ranked guesses
    /// (`xúe xi`). The readings are not text here; they only score words the dictionary already has. A word qualifies
    /// when some reading is within one letter of its spelling (two for long words). Best score first.
    func repairCandidates(hanziPrefix run: String, readings: [String]) -> [Row] {
        let normalized = readings.map(Self.foldedLetters).filter { $0.count >= 3 }
        guard !run.isEmpty, !normalized.isEmpty else { return [] }
        var best: [String: (row: Row, score: Int, index: Int)] = [:]
        let marksWritten = readings.map(Self.writtenMarks)
        for (index, row) in rows(withHanziPrefix: run).enumerated() where !row.isReference {
            // Tone marks the readers saw must fit the word, in order.
            if !marksWritten.isEmpty, !marksWritten.contains(where: { $0.isEmpty || Self.isSubsequence($0, of: row.tones) }) { continue }
            let letters = row.letters
            guard letters.count >= 3 else { continue }
            let allowed = letters.count > 7 ? 2 : 1
            let score = normalized.map { StarterVocabulary.editDistance($0, letters) }.min() ?? Int.max
            guard score <= allowed else { continue }
            if let existing = best[row.hanzi], existing.score <= score { continue }
            best[row.hanzi] = (row, score, index)
        }
        let sorted = best.values.sorted {
            if $0.score != $1.score { return $0.score < $1.score }
            if $0.row.isReference != $1.row.isReference { return !$0.row.isReference }
            if $0.row.frequency != $1.row.frequency { return $0.row.frequency > $1.row.frequency }
            if $0.row.hanzi.count != $1.row.hanzi.count { return $0.row.hanzi.count < $1.row.hanzi.count }
            return $0.index < $1.index
        }
        // Only words as close as the best one: a word one letter further off is a different word, not an alternative.
        guard let top = sorted.first?.score else { return [] }
        return sorted.filter { $0.score == top }.prefix(5).map(\.row)
    }

    /// Dictionary words whose spelling is close to what the recognizers produced for Pinyin written with no Hanzi.
    ///
    /// Stricter than the Hanzi repair because nothing anchors the word: at least four letters; within one letter of some
    /// reading (two for long words); and the tone marks the student wrote must agree with the word's tones. Names and
    /// variants are skipped. Best score first, and only words as good as the best are returned.
    @_optimize(speed)
    func repairCandidates(forPinyinReadings readings: [String]) -> [Row] {
        var seen = Set<String>()
        let usable = readings.compactMap { reading -> (letters: String, tones: [Int])? in
            let letters = Self.foldedLetters(reading)
            let marks = Self.writtenMarks(reading)
            guard letters.count >= 4, seen.insert(letters + "|" + marks.map(String.init).joined()).inserted else { return nil }
            return (letters, marks)
        }.prefix(8)
        guard !usable.isEmpty else { return [] }
        // The marks one reader saw hold for every reading of the same ink: another reader missing them (`mama mama` for
        // `mā má mǎ mà`) does not free the word from them.
        let marked = usable.map(\.tones).max { $0.count < $1.count } ?? []
        var best: [Int: (score: Int, tone: Int)] = [:]
        for reading in usable {
            let allowed = reading.letters.count > 7 ? 2 : 1
            let readingBytes = Array(reading.letters.utf8)
            let readingCounts = Self.histogram(of: readingBytes)
            for length in max(4, reading.letters.count - allowed)...(reading.letters.count + allowed) {
                for index in byLength[length] ?? [] {
                    if excluded[index] { continue }
                    // A reading is rarely wrong at both ends at once, so a word must share the first or last letter with it.
                    let candidate = spelled[index]
                    guard candidate.first == readingBytes.first || candidate.last == readingBytes.last else { continue }
                    // One edit changes the letter counts by at most two, so a larger difference cannot be within range.
                    guard Self.histogramGap(readingCounts, histogram[index]) <= 2 * allowed else { continue }
                    let distance = Self.boundedDistance(readingBytes, spelled[index], limit: allowed)
                    guard distance <= allowed else { continue }
                    // The tone marks the readers saw, in order, must fit the word's tones (xuèxǐ is 血洗, never 学习).
                    guard Self.isSubsequence(reading.tones, of: rows[index].tones), Self.isSubsequence(marked, of: rows[index].tones) else { continue }
                    if let existing = best[index], existing.score <= distance { continue }
                    best[index] = (distance, 0)
                }
            }
        }
        guard let top = best.values.map(\.score).min() else { return [] }
        var seenHanzi = Set<String>()
        return best.filter { $0.value.score == top }.sorted { a, b in
            let ra = rows[a.key], rb = rows[b.key]
            if ra.frequency != rb.frequency { return ra.frequency > rb.frequency }
            if ra.hanzi.count != rb.hanzi.count { return ra.hanzi.count < rb.hanzi.count }
            return a.key < b.key
        }.compactMap { seenHanzi.insert(rows[$0.key].hanzi).inserted ? rows[$0.key] : nil }.prefix(5).map { $0 }
    }

    @_optimize(speed)
    private static func histogram(of bytes: [UInt8]) -> [UInt8] {
        var counts = [UInt8](repeating: 0, count: 26)
        for b in bytes where b >= 97 && b <= 122 { counts[Int(b - 97)] &+= 1 }
        return counts
    }

    @_optimize(speed)
    private static func histogramGap(_ a: [UInt8], _ b: [UInt8]) -> Int {
        var gap = 0
        for i in 0..<26 { gap += abs(Int(a[i]) - Int(b[i])) }
        return gap
    }

    /// Edit distance between two ASCII strings, or `limit + 1` as soon as it must exceed `limit`.
    @_optimize(speed)
    private static func boundedDistance(_ a: [UInt8], _ b: [UInt8], limit: Int) -> Int {
        if abs(a.count - b.count) > limit { return limit + 1 }
        var previous = Array(0...b.count)
        var row = previous
        for i in 1...max(a.count, 1) where !a.isEmpty {
            row[0] = i
            var smallest = row[0]
            for j in 1...max(b.count, 1) where !b.isEmpty {
                row[j] = min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                smallest = min(smallest, row[j])
            }
            if smallest > limit { return limit + 1 }
            swap(&previous, &row)
        }
        return b.isEmpty ? a.count : previous[b.count]
    }

    /// Every tone mark written, in order (`shíjiàn` → 2, 4). Words need not be split into syllables for this.
    static func writtenMarks(_ text: String) -> [Int] {
        let marks: [UInt32: Int] = [0x0304: 1, 0x0301: 2, 0x030C: 3, 0x0300: 4]
        return text.decomposedStringWithCanonicalMapping.unicodeScalars.compactMap { marks[$0.value] }
    }

    /// Whether `marks` appear in `tones` in the same order (unmarked syllables in between are fine).
    static func isSubsequence(_ marks: [Int], of tones: [Int]) -> Bool {
        var i = 0
        for tone in tones where i < marks.count && tone == marks[i] { i += 1 }
        return i == marks.count
    }

    /// Lowercase ASCII letters only, with look-alike marks recognizers produce folded in (`×`→x, `√`→v, v→u, ü→u).
    static func foldedLetters(_ text: String) -> String {
        let mapped = text.lowercased().replacingOccurrences(of: "×", with: "x").replacingOccurrences(of: "√", with: "v")
        let flat = mapped.folding(options: .diacriticInsensitive, locale: nil)
        return String(flat.filter { $0.isASCII && $0.isLetter }).replacingOccurrences(of: "v", with: "u")
    }

    /// Entries whose tones agree, in order, with the tone marks the student wrote come first; names, variants and
    /// cross-references are dropped when a real word is available; then the spelling that explains more of the Pinyin,
    /// then the more common word.
    private func ranked(_ rows: [Row], written: [(raw: String, folded: String)]) -> [Row] {
        let marks = Self.writtenMarks(written.map(\.raw).joined(separator: " "))
        var seen = Set<String>()
        // References first out, so `old variant of 飲` (yǐn) does not stand in for 饮 yǐn, to drink.
        let real = rows.contains { !$0.isReference } ? rows.filter { !$0.isReference } : rows
        let unique = real.filter { seen.insert($0.hanzi + "|" + $0.numbered).inserted }
        let good = unique.filter { marks.isEmpty || Self.isSubsequence(marks, of: $0.tones) }
        let pool = good.isEmpty ? unique : good
        let explained = Set(written.map(\.folded)).isEmpty ? 0 : written.map(\.folded).joined().count
        return pool.enumerated().sorted { a, b in
            // With Pinyin written, the word whose spelling accounts for more of it comes first (学习 xuexi over 学 xue).
            if explained > 0 {
                let la = a.element.letters.count <= explained ? a.element.letters.count : 0
                let lb = b.element.letters.count <= explained ? b.element.letters.count : 0
                if la != lb { return la > lb }
            }
            // A common word before a rare one that is spelled the same (是 before 氏).
            if a.element.frequency != b.element.frequency { return a.element.frequency > b.element.frequency }
            // Readings of the same Hanzi: the everyday one first, so a Hanzi written alone offers 好 hǎo before hào.
            if a.element.hanzi == b.element.hanzi {
                let ea = everyday(a.element, among: pool), eb = everyday(b.element, among: pool)
                if ea != eb { return ea > eb }
            }
            if a.element.hanzi.count != b.element.hanzi.count { return a.element.hanzi.count < b.element.hanzi.count }
            return a.offset < b.offset
        }.map(\.element)
    }

    // MARK: - Pinyin spelling

    static func isPinyin(_ field: Substring) -> Bool {
        guard !field.isEmpty else { return false }
        for syllable in field.split(separator: " ") {
            guard let digit = syllable.last, ("1"..."5").contains(digit) else { return false }
            let letters = syllable.dropLast()
            guard !letters.isEmpty, letters.allSatisfy({ $0.isASCII && ($0.isLetter || $0 == ":") }) else { return false }
        }
        return true
    }

    /// `hao3 xiang4` → `haoxiang`; `nu:3` → `nu`.
    static func letters(of numbered: String) -> String {
        String(numbered.lowercased().filter { $0.isASCII && $0.isLetter })
    }

    /// `hao3 xiang4` → `hǎoxiàng`. The mark goes on `a` or `e`, on the `o` of `ou`, else on the last vowel.
    /// The entry a `see 西安市[Xi1 an1 Shi4]` gloss points to (simplified form, when both are given as `繁|简`).
    static func reference(in gloss: String) -> (hanzi: String, numbered: String)? {
        guard gloss.hasPrefix("see "), let open = gloss.firstIndex(of: "["), let close = gloss.firstIndex(of: "]"), open < close else { return nil }
        let forms = gloss[gloss.index(gloss.startIndex, offsetBy: 4)..<open].split(separator: "|")
        guard let hanzi = forms.last.map(String.init), !hanzi.isEmpty else { return nil }
        return (hanzi, String(gloss[gloss.index(after: open)..<close]))
    }

    static func toneMarked(_ numbered: String) -> String {
        numbered.split(separator: " ").map { markSyllable(String($0)) }.joined()
    }

    private static let marks: [Character: [Character]] = [
        "a": ["ā", "á", "ǎ", "à"], "e": ["ē", "é", "ě", "è"], "i": ["ī", "í", "ǐ", "ì"],
        "o": ["ō", "ó", "ǒ", "ò"], "u": ["ū", "ú", "ǔ", "ù"], "ü": ["ǖ", "ǘ", "ǚ", "ǜ"],
    ]

    private static func markSyllable(_ syllable: String) -> String {
        guard let digit = syllable.last, let tone = Int(String(digit)) else { return syllable }
        var letters = Array(syllable.dropLast().lowercased().replacingOccurrences(of: "u:", with: "ü").replacingOccurrences(of: "v", with: "ü"))
        guard (1...4).contains(tone) else { return String(letters) }
        let vowels = letters.indices.filter { "aeiouü".contains(letters[$0]) }
        guard !vowels.isEmpty else { return String(letters) }
        var target = vowels.last!
        if let a = letters.firstIndex(where: { $0 == "a" || $0 == "e" }) {
            target = a
        } else if let o = letters.firstIndex(of: "o"), letters.indices.contains(o + 1), letters[o + 1] == "u" {
            target = o
        }
        if let marked = marks[letters[target]]?[tone - 1] { letters[target] = marked }
        return String(letters)
    }

    // MARK: - Glosses

    static func isVariantGloss(_ gloss: String) -> Bool {
        let g = gloss.lowercased()
        return ["variant of", "old variant of", "also written", "erhua variant", "archaic variant", "same as", "see ", "abbr. for",
                "japanese variant", "taiwan pr."].contains { g.hasPrefix($0) }
    }

    private static let pronunciationNote = try! NSRegularExpression(pattern: "\\s*\\((?:Taiwan|also|Tw) pr\\.[^)]*\\)")
    /// A classifier note inside a sense (`cat (CL:隻|只[zhi1])`): the note goes, the sense stays.
    private static let classifierNote = try! NSRegularExpression(pattern: "\\s*\\(CL:[^)]*\\)")

    /// A note in brackets that quotes Hanzi or dictionary Pinyin (`although (often used with 可是[ke3 shi4])`).
    private static let quotingNote = try! NSRegularExpression(pattern: "\\s*\\([^()]*[\\[|\\x{3400}-\\x{9FFF}][^()]*\\)")
    /// A cross-reference closing a phrase (`one of the Eight Trigrams 八卦[ba1 gua4], symbolizing earth`).
    private static let closingReference = try! NSRegularExpression(
        pattern: "\\s*[\\x{3400}-\\x{9FFF}]+(?:\\|[\\x{3400}-\\x{9FFF}]+)?\\[[^\\]]*\\](?=\\s*(?:[,;)]|$))")
    /// Words a sense cannot end on once a reference is taken out of it (`euphemistic variant of`).
    private static let danglingWords: Set<String> = ["of", "for", "to", "as", "in", "with", "by", "and", "or", "the", "a", "an", "from",
                                                     "see", "like", "than", "at", "on", "e.g.", "i.e.", "cf.", "is", "are"]

    /// Real senses only, as plain English: no classifier lists (`CL:个`), cross-references, pronunciation notes
    /// (`(Taiwan pr. [han4])`), or senses that quote Hanzi or dictionary Pinyin (`used in 上聲|上声[shang3 sheng1]`),
    /// which would otherwise be written into the student's notes.
    ///
    /// `readable` is for the meaning shown on a card: there a note that quotes Hanzi is taken out and the sense kept
    /// (`although; even though (often used with 可是[ke3 shi4])` → `although; even though`), unless what is left no
    /// longer reads as a meaning. Without it a sense that quotes Hanzi anywhere is dropped, which is what decides whether
    /// an entry is a real word.
    static func cleanSenses(_ glosses: [String], readable: Bool = false) -> [String] {
        glosses.compactMap { raw in
            var g = raw
            for note in [pronunciationNote, classifierNote] {
                g = note.stringByReplacingMatches(in: g, range: NSRange(g.startIndex..., in: g), withTemplate: "")
            }
            g = g.trimmingCharacters(in: .whitespaces)
            let skipped = ["cl:", "see ", "also pr.", "taiwan pr.", "(old)", "used in", "abbr. for"]
            guard !skipped.contains(where: { g.lowercased().hasPrefix($0) }) else { return nil }
            if readable {
                let before = g
                for note in [quotingNote, closingReference] {
                    g = note.stringByReplacingMatches(in: g, range: NSRange(g.startIndex..., in: g), withTemplate: "")
                }
                g = g.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                if g != before {
                    // Each clause must still read as a meaning: `whose name ends in 院[yuan4]; chair of a board` keeps only the chair.
                    g = g.components(separatedBy: ";").compactMap { clause -> String? in
                        var c = clause.trimmingCharacters(in: .whitespaces)
                        while let last = c.last, ",:".contains(last) { c.removeLast() }
                        guard let word = c.split(separator: " ").last, !danglingWords.contains(word.lowercased()) else { return nil }
                        return c
                    }.joined(separator: "; ")
                }
            }
            guard !g.isEmpty, !skipped.contains(where: { g.lowercased().hasPrefix($0) }),
                  !g.contains("["), !g.contains("|"),
                  !g.unicodeScalars.contains(where: { (0x3400...0x9FFF).contains($0.value) }) else { return nil }
            return g
        }
    }

    static func shortGloss(_ glosses: [String]) -> String {
        let senses = cleanSenses(glosses, readable: true)
        guard let first = senses.first else { return "" }
        // A second sense only when the dictionary gives it plainly, so a short meaning is not padded with a stripped note.
        let plain = Set(cleanSenses(glosses))
        if let second = senses.dropFirst().first(where: plain.contains), first.count + second.count < 48, !first.contains(";") {
            return first + "; " + second
        }
        return first
    }
}
