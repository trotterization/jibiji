# JIBIJI product decisions and plans

The product owner's decisions and ideas, recorded on 2026-12-07. The current objective (stabilize what exists, see
CLAUDE.md) still comes first. Items under **Later** are not tasks until a team-approved issue makes them one.

## Decisions (these change the original mission)

1. **Corrections edit the ink.** Replace fixes what you wrote in place (adds a missing tone mark, swaps a wrong one,
   fills in a missing syllable), and Undo puts your original back. This replaces the original goal of keeping accepted
   annotations separate from the ink. Later, small sure fixes (a wrong tone) may be applied automatically, still with Undo.
2. **Automatic suggestions after a writing pause can wait.** Suggest on request is enough for now.
3. **Export is done.** In-app flashcards plus Quizlet text export are all the export the app needs.

## Later

### 1. How notes are read (needs research first)

The app currently assumes one note per line: Hanzi, Pinyin and meaning side by side. Real notes don't look like that.
A definition written that way becomes one very long line, and squeezing it onto one line by hand isn't a good fix
either. The product owner will study how people actually take Chinese notes. The way the app finds and analyzes notes
is then reworked from what that shows, iteratively.

### 2. Linked notes

This is how notes are really written in class:

- Underline or circle a word, or one character in a word.
- Draw a line or arrow from it to a new note nearby.
- In that note, write what it equals or comes from, and mark it. For example: `与 = 和` marked `古汉语` (its Classical
  Chinese meaning), or a character linked to the more common word it comes from, so it's easier to remember.

The app should follow the drawn link, keep it, and make the card from both ends. Today it only understands an arrow
typed inside one line (`预 → 豫`), not a drawn line or arrow between notes.

### 3. Stroke-order practice

When the app fills in a character you didn't write, presumably because you don't know it yet, it doesn't write the
character for you. Instead it shows a character practice grid (田字格) in the same place and at the same size, with the
stroke order animated. You trace it, learning the character and its stroke order. Until you've written it, the
character stays tentative. Once you have, the grid goes away.

### 4. Study sets

The aim is to study what your class emphasizes. One class stresses idioms, another sentence structures. Notes of each
kind should be easy to study on their own.

- **Sort into sets you make.** You create and name categories, such as "Review: already know", "Idioms" or "Sentence
  structures", and put notes into them. One possible interface: swipe each note into a box when you're done with a page.
- **All notes.** A built-in set that holds every note and updates by itself.
- **All words.** A list of every word in the app.
- **Sets built from other sets.** Copy a set, and exclude another set or a list of words from it. The result keeps
  updating. Example:
  - *Known*: common words you already know.
  - *Semester 1* = All notes − Known, updating as you write.
  - At the end of the semester, freeze *Semester 1* so it stops updating.
  - *Semester 2* = All notes − Semester 1 − Known.
- **Study one set at a time.** For example, study "Review" only when you want to keep old words fresh.
- **Later still:** a built-in suggested way to sort, with guidance on the best way to take notes with the app.

### 5. Interface closer to GoodNotes

Make the notebook feel more like GoodNotes, starting with its eraser: a round eraser you move over the page that erases
whole strokes it touches (stroke erase with a circle cursor), rather than PencilKit's default.

Added 2026-12-28:

- **Two kinds of page.** An endless page that keeps going as you write, and a page of fixed length, like a sheet of
  paper. You choose when you make the page.
- **Zoom and pan freely.** The page stays wherever you leave it after a pinch, at any zoom. Zoomed out, it must not
  slide back to the top-left corner. (This one is a fix to today's zoom and is being done now.)
- **Paper that looks like paper.** Plain, calm paper close to GoodNotes' look, in the app's own artwork.
- **Choose the lines.** Blank, dotted, lined or squared, set per page.
- **Dark theme.** Later.

## Testing

- The test sheet is `docs/testing/test-sheet.md`.
  - Every page is scored automatically: the word found, its Pinyin, its meaning, and any extra cards.
  - Page 4 also covers the note styles above and the card types (idiom, grammar, Classical Chinese, components, links),
    checked by reading the cards the page produces. Page 5 holds the cases most likely to break.
- Speed is read from the iPad trace: time per line for Suggest and for Generate.
- **One dense test page, written once** (added 2026-12-28). Words chosen to cover what breaks, not easy basics, written on
  one long page. Pulled off the iPad once, it is replayed on the Mac after every change, with the iPad's own readings
  recorded at the time, so most work can be checked without the iPad. The iPad is still needed for how writing feels,
  screen changes, and new kinds of writing.
  - **Each item is many tests** (the user, 2026-12-28). Every item is written in full, and any part can be left out of a
    replay: the meaning (the app fills it in), the Pinyin, or the Hanzi. So 妈妈 mà ma mom is also tested as 妈妈 mà ma, and
    a Hanzi-and-meaning item also tests filling in the Pinyin. The strokes of each part are found once, and the answers for
    every part are kept for every item.
  - **Wrong notes from right ink** (the user, 2026-12-28). The same strokes are recombined into mistakes: tone marks moved
    to the wrong syllable, removed or added; Pinyin or a meaning taken from another item; a Hanzi swapped for a lookalike
    from another item (己 for 已, 末 for 未, 大 for 太). Each tests how the app reacts to a wrong note, in real handwriting,
    with nothing more to write. The page is meant to be the last one written for testing.
