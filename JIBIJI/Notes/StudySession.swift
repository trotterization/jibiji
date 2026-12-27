import Foundation

/// One pass through a deck: which card is showing, in what order, and which ones to go over again. Nothing is saved: study
/// never changes a card.
struct StudySession: Equatable {
    private(set) var cards: [PageFlashcard]
    /// Every card, also while going over only the missed ones.
    private let deck: [PageFlashcard]
    /// Where the student is; `cards.count` once every card has been answered.
    private(set) var index = 0
    /// The other side of the card is showing.
    private(set) var isFlipped = false
    /// The meaning first; Hanzi and Pinyin are the answer.
    private(set) var startsWithBack = false
    private var again = Set<UUID>()

    init(cards: [PageFlashcard]) { self.cards = cards; deck = cards }

    var current: PageFlashcard? { cards.indices.contains(index) ? cards[index] : nil }
    var isFinished: Bool { !cards.isEmpty && index >= cards.count }
    var canGoBack: Bool { index > 0 }
    /// The cards answered "again", in the order they came up.
    var missed: [PageFlashcard] { cards.filter { again.contains($0.id) } }

    /// The side to answer from, and the answer.
    var question: String {
        guard let current else { return "" }
        return startsWithBack ? Self.split(current.back, front: current.front).meaning : current.front
    }
    var answer: String {
        guard let current else { return "" }
        guard startsWithBack else { return current.back }
        return [current.front, Self.split(current.back, front: current.front).pinyin].compactMap { $0 }.joined(separator: "\n")
    }

    /// `hǎo — good` is Pinyin and a meaning; an idiom's `hǔ tóu shé wěi a strong start` is too, without the dash. Showing the
    /// Pinyin with the meaning would give the answer away.
    private static func split(_ back: String, front: String) -> (pinyin: String?, meaning: String) {
        func kind(_ word: Substring) -> FieldValidation.WordKind { FieldValidation.kind(of: String(word), erhua: true) }
        if let dash = back.range(of: " — ") {
            let before = back[..<dash.lowerBound].split(separator: " ")
            let meaning = back[dash.upperBound...].trimmingCharacters(in: .whitespaces)
            // A dash of the student's own (`a long time — years`) has no Pinyin before it: nothing with tones, and nothing that
            // spells the Hanzi (`ma`, `le`).
            let spells = ReadingCrossCheck.romanizations(of: front).contains(FieldValidation.letters(before.map(String.init)))
            let toned = before.contains { kind($0) == .pinyinToned } && before.allSatisfy { kind($0) != .english }
            guard !meaning.isEmpty, spells || toned else { return (nil, back) }
            return (before.joined(separator: " "), meaning)
        }
        let words = back.split(separator: " ")
        // Only words with a tone mark: without one, `he` or `she` may be English.
        let pinyin = words.prefix { kind($0) == .pinyinToned }
        guard !pinyin.isEmpty, pinyin.count < words.count else { return (nil, back) }
        return (pinyin.joined(separator: " "), words[pinyin.count...].joined(separator: " "))
    }

    mutating func flip() { if current != nil { isFlipped.toggle() } }

    /// Records the answer for this card and goes on to the next.
    mutating func mark(known: Bool) {
        guard let card = current else { return }
        if known { again.remove(card.id) } else { again.insert(card.id) }
        index += 1
        isFlipped = false
    }

    /// Back to the card before, to look again or answer it differently.
    mutating func previous() {
        guard canGoBack else { return }
        index -= 1
        isFlipped = false
    }

    mutating func setStartsWithBack(_ value: Bool) {
        startsWithBack = value
        isFlipped = false
    }

    /// The cards of this pass from the start, in a new order.
    mutating func shuffle(using generator: inout some RandomNumberGenerator) {
        cards.shuffle(using: &generator)
        startPass()
    }

    mutating func shuffle() {
        var generator = SystemRandomNumberGenerator()
        shuffle(using: &generator)
    }

    /// The whole deck from the start, also after a pass with only the missed cards.
    mutating func restart() {
        cards = deck
        startPass()
    }

    private mutating func startPass() {
        index = 0
        isFlipped = false
        again = []
    }

    /// Another pass with only the cards that were missed.
    mutating func studyMissed() {
        let missed = missed
        guard !missed.isEmpty else { return }
        cards = missed
        startPass()
    }
}
