import Foundation

/// One pass through a deck: which card is showing, in what order, and which ones to go over again. Nothing is saved: study
/// never changes a card.
struct StudySession: Equatable {
    private(set) var cards: [PageFlashcard]
    /// Where the student is; `cards.count` once every card has been answered.
    private(set) var index = 0
    /// The other side of the card is showing.
    private(set) var isFlipped = false
    /// English (and Pinyin) first, Hanzi as the answer.
    private(set) var startsWithBack = false
    private var again = Set<UUID>()

    init(cards: [PageFlashcard]) { self.cards = cards }

    var current: PageFlashcard? { cards.indices.contains(index) ? cards[index] : nil }
    var isFinished: Bool { !cards.isEmpty && index >= cards.count }
    var canGoBack: Bool { index > 0 }
    /// The cards answered "again", in the order they came up.
    var missed: [PageFlashcard] { cards.filter { again.contains($0.id) } }

    /// The side to answer from, and the answer.
    var question: String { (startsWithBack ? current?.back : current?.front) ?? "" }
    var answer: String { (startsWithBack ? current?.front : current?.back) ?? "" }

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

    /// From the start with the same cards in a new order.
    mutating func shuffle(using generator: inout some RandomNumberGenerator) {
        cards.shuffle(using: &generator)
        restart()
    }

    mutating func shuffle() {
        var generator = SystemRandomNumberGenerator()
        shuffle(using: &generator)
    }

    mutating func restart() {
        index = 0
        isFlipped = false
        again = []
    }

    /// Another pass with only the cards that were missed.
    mutating func studyMissed() {
        let missed = missed
        guard !missed.isEmpty else { return }
        cards = missed
        restart()
    }
}
