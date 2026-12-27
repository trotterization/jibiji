# Overnight changelog (2026-12-27)

Branch `claude/sharp-newton-9n1lcu`, from main `923ba14`. Newest last. "Linux tests" are the logic tests in
`scripts/linux-tests`: real app code, stand-in PencilKit. Nothing here has run on a Simulator or an iPad unless it says so.

## Setup

- **Combined the open fix PRs** #33, #34, #37, #40, #45, #46, #47 and docs PR #42 on this branch, to test them together.
  Three merges conflicted, only in test files where both sides added tests; both sides were kept. The teammates' branches
  and PRs are untouched.
- **Linux logic tests** (`scripts/linux-tests`). Combined branch: 305 tests passed, 1 skipped by name (the stand-in glyph tracer).
- **Simulator CI** (`.github/workflows/ios.yml`): builds and tests on an iPad Air Simulator with Xcode 27.2. Not run yet.

## Suggestions and cards on correct notes (backlog 2, 3, 4, 5, 12)

- **Suggest no longer "repairs" a finished note.** 苹果 píngguǒ apple used to get "Pinyin couldn't be read reliably". It now says
  the word already has Hanzi, Pinyin and a meaning. The "isn't in the starter vocabulary" message now says "dictionary".
- **děi, zhèi and the joined r (nǎr, wánr, yìdiǎnr) are accepted as Pinyin.** Without a tone mark a final r stays English
  (`her`, `bar`) unless the Hanzi has 儿.
- **Words whose reading differs from the usual one of a character** (银行 yínháng) are matched with the dictionary's reading.
- **Card English keeps its punctuation**: "to know; to recognize", "hot, spicy (food)", "to prepare?". Stray marks at the ends are
  still dropped.
- **"Needs review" now means something.** A card is not flagged when the student wrote the dictionary's Hanzi, full Pinyin and
  one of its meanings. It is flagged when anything was filled in, corrected, unclear, or unknown to the dictionary. New: a
  misread English word respelled from the dictionary is flagged too.
- **píng'ān keeps its apostrophe** and is not treated as a dictionary fill.
- Checked: 10 new tests in `CardAccuracyTests`; Linux tests 314 + 38 passed. Not yet on Simulator or iPad.

## Notebook safety (backlog A, 6, 8, 10, 11, 16, 20, 24)

- **New: pages can be deleted.** Page menu, Delete Page, then confirm. Nothing is erased: the page's ink, cards and notes move to
  `Trash/` in the notebook folder. Customize, Recently Deleted puts it back in its place with its name, color and folder. A page
  whose latest writing can't be saved is not deleted. Deleted pages are never cleared automatically.
- **A damaged page list no longer locks the notebook.** Rebuild Page List finds every page again and keeps what it can of the order.
- **Damaged names, cards or accepted suggestions say so and can be started over.** The damaged file is always kept beside the new one
  (`….unreadable-….json`). A file written by a newer version of the app is never replaced.
- **A failed save is said once and tried again by itself**, after 5 seconds and then less often, up to once a minute.
- **The page stops growing when you pull past its end.** Side effect of open PR #47, on this branch only, not on main.
- **If New Page fails you stay where you are**, instead of the previous page being filed and opened.
- **The app remembers the page that was open** (shown as Continue on Home).
- Deleting a folder asks first. Renaming the folder you are looking at keeps you in it.

## Cards (backlog 1, 9, 14, 17, 18, 19, 22, 23, 25)

- **Writing elsewhere on a page no longer un-approves its cards.** Each card now follows the ink of its own note. Changing that ink
  still asks for approval again. Cards saved before this keep the old rule until the page is generated again.
- **Removing an accepted note flags its draft card**, also when it was the last note on the page.
- **Approve all with nothing to check**, in one tap, when there are two or more.
- Every discarded card can be restored. Save is off while a side of a card is blank.
- **Export** says when it fails, names the file after the page, and leaves out repeated rows. The debug coordinates are gone from cards.
- Cards that differ only in punctuation count as the same card, so older cards don't come back as duplicates.
- The page is hashed when cards are looked at, not on every stroke.

## Study (backlog 21, new)

- Previous, Again and Got It, a count at the end, and another pass with only the missed cards. Options: English first, shuffle,
  start over. Nothing is saved between study sessions.

## Reading (backlog 7)

- A reading during which Vision failed is not remembered, so asking again can do better.

## Project (backlog 28, B)

- **Code scanning**: main fails because Semgrep can't parse four pieces of Swift and the check is strict. Those lines are written
  another way, with the same behaviour, and the check stays strict. A strict local scan of `JIBIJI` with Semgrep 1.186.0 and a test
  rule went from exit code 3 to 0. The real rule set (`p/swift`) can't be downloaded here, so CI has to confirm it.
- README says what the app does today and what is still a plan. Recognition docs mention the bundled dictionary.
- **New check**: `scripts/linux-tests/check-screens.sh` type-checks six SwiftUI files without a Mac.
- Checked: 27 new tests (`NotebookSafetyTests`, `CardLifeTests`); Linux tests 341 + 38 passed; screens type-check. The scrolling
  test in `CanvasTests` has not been compiled or run. No Simulator or iPad run.
