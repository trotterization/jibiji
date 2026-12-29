# Overnight changelog (2026-12-27)

Branch `claude/sharp-newton-9n1lcu`, from main `923ba14`. Newest last. "Linux tests" are the logic tests in
`scripts/linux-tests`: real app code, stand-in PencilKit. Nothing here has run on a Simulator or an iPad unless it says so.

## Setup

- **Combined the open fix PRs** #33, #34, #37, #40, #45, #46, #47 and docs PR #42 on this branch, to test them together.
  Three merges conflicted, only in test files where both sides added tests; both sides were kept. The teammates' branches
  and PRs are untouched.
- **Linux logic tests** (`scripts/linux-tests`). Combined branch: 305 tests passed, 1 skipped by name (the stand-in glyph tracer).
- **Simulator CI** (`.github/workflows/ios.yml`) was left out of the branch. It is not there, and there is no Simulator CI yet.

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
- **A failed save of the ink is said once and tried again by itself**, after 5 seconds and then less often, up to once a minute.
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

## Second review (backlog R1 to R17)

Several of these fix mistakes in tonight's own changes above.

- **Deleting or restoring a page is safe if the app stops halfway.** The note saying where the page went is written first and
  removed last, so the page is always in the notebook or in Recently Deleted.
- **You can keep writing while the app reads.** New strokes no longer cancel Suggest or Generate, or clear suggestions for other
  notes. A suggestion still goes when you write on or beside its own note. Erase, undo, move and Replace drop everything, as before.
- **Finishing or correcting a note updates its card** instead of adding a second one. It needs approval again. A card you worded
  yourself keeps your words and is flagged. The same ink read differently doesn't change an approved or edited card.
- A tone mark or dot on the next line no longer makes the card above out of date.
- **Out-of-date cards have a Keep button**, also when their note was erased. An unchecked card takes the corrected reading.
- **Study**: English First shows only the meaning; Hanzi and Pinyin are the answer. Start Over always goes back to the whole deck.
- Cards and accepted notes that couldn't be saved are tried again by themselves, about every 10 seconds. Notes accepted while their file was damaged are
  saved when you start over. Files from a newer version, or that just can't be opened now, are never offered for starting over.
- Edit Card can't be swiped away with unsaved typing. A failed save is titled "Page not saved yet".
- **New: Rename Page in the Pages menu**, while you write.
- Recently Deleted shows when each page was deleted.
- UI test: the Paddle v6 comparison is skipped when its model files aren't installed, as they aren't in CI. It still runs where they are.
- Checked: 14 more tests; Linux tests 355 + 38 passed; screens type-check. No Simulator or iPad run.

## Third review: mistakes only (backlog T1 to T6)

The first three were mistakes in the section above, found by running probes that are now tests.

- **An approved or edited card is never overwritten by another word.** Erasing 你好 and writing 谢谢 in its place turned the approved
  你好 card into 谢谢. Now 你好 stays, out of date, and 谢谢 gets its own card. The same goes for a small note inside a bigger one.
- A new word written twice on a page makes one card, not two.
- A kept card stays kept when the accepted note it came from is gone.
- Accepting a suggestion while cards are being read keeps your wording and no longer adds a second card.
- Redoing a Replace while the page is read cancels the read, so no suggestion can stand on half a note.
- English First also hides the Pinyin of idiom cards, which have no dash.
- Checked: 11 more tests; Linux tests 366 + 38 passed; screens type-check. The reviewer read the changes against Apple's API from
  memory and found nothing it expects Xcode to refuse. No Simulator or iPad run.

## Type check covers the canvas (12:30 UTC)

- `check-screens.sh` now also type-checks the page canvas, the pen tools, the tool bar and the canvas tests: nine app files instead
  of six. No errors were found. A mistake planted in the canvas, and one in its tests, were both caught.
- The canvas tests still have not run; they need the Simulator.

## Fourth review: what the student wrote stays as written (backlog U1 to U11)

A reviewer ran 3,600 correct notes (Hanzi, Pinyin and a dictionary meaning, read perfectly) through the real code.
254 came out with wrong English or no card (249 on main). Now it is 10, and none of the wrong cards goes unflagged.

- **English that looks like Pinyin is kept as English**: 你 nǐ *you*, 他 tā *he*, 可以 kěyǐ *can*, 茶 chá *tea*. Once the Pinyin spells
  all the Hanzi, what follows is English, unless it goes on to spell a longer word (好 hǎo xiang is still 好像).
- **No word of the student's English is dropped or respelled on its own**: "rice bowl" stays "rice bowl", "disk" is not "dish",
  "women" is not "woman". A misread word is still corrected when the words around it match a meaning ("to seen like").
- **Any reading the dictionary has is accepted**: 喝 hē, 妻子 qīzi, 东西 dōngxi, 这 zhè. Right Pinyin is never answered with another reading or a
  longer word.
- `lv` and `nv` are read as lü and nü. Tone digits (`xue2 xi2`) stay with the Pinyin.
- Cards: a kept card is not taken over by another word and keeps its approval. 长 cháng and 长 zhǎng are two cards.
- English First hides Pinyin that has no tone marks (吗 ma).
- Checked: new `ClassNotesTests` (29 notes) and 3 card tests; Linux tests 372 + 38 passed; screens type-check. **These readings
  were perfect by design: this says nothing about how well handwriting is read.** No Simulator or iPad run.

## The rest of the fourth review (backlog U12 to U14, 14:40 UTC)

- **Notes written in three rows** (茶 / chá / tea) keep their English when it is right under the Pinyin and is a meaning the
  dictionary has. Anything else written below stays a line of its own, as before.
- 北京 Běijīng *Beijing*: the name again is its English. 说 shuō *he says* is no longer read as 说合.
- Checked: the 3,600 correct notes now give 2 wrong cards, both flagged, and none missing. A second random sample of 3,000 gives 2
  wrong, flagged, and 1 missing. 7 more test cases; Linux tests 373 + 38 passed; screens type-check. No Simulator or iPad run.

## Tried with misreadings (backlog V1 to V3, 15:30 UTC)

The checks above read every note perfectly. This one gave each of 2,500 correct notes to three simulated readers that each made random
mistakes: lost tone marks, swapped, dropped or doubled letters. "Before" is the branch at 9fd1de2.

| Card | Before | Now |
| --- | --- | --- |
| Right | 2,271 | 2,440 |
| Wrong, flagged | 163 | 51 |
| Wrong, not flagged | 1 | 0 |
| No card | 65 | 9 |

- **A note with right Pinyin and no English gets the meaning of the reading written**: 妻子 qīzi is "wife", 故事 gùshi is "story". Before,
  a reading that needed more tone marks could win. Of 1,561 such notes, 9 got a wrong suggestion before and none now.
- Checked: 3 more test cases; Linux tests 373 + 38 passed. The mistakes are made up, so this shows the logic holds when readers
  disagree, not how often real handwriting is misread.

## Full pages of notes (backlog W1, 17:00 UTC)

The checks above had one note on each page. This one wrote many correct notes on a page, read perfectly. "Before" is the branch at 9fd1de2.

| Page | Notes | Right before | Right now |
| --- | --- | --- | --- |
| Vocabulary list, one note a row | 1,200 | 1,130 | 1,199 |
| Stacked: Hanzi, Pinyin, English | 600 | 3 | 600 |
| Stacked: Pinyin, Hanzi, English | 600 | 595 | 597 |
| Stacked: English, Hanzi, Pinyin | 360 | 355 | 360 |

- **Stacked notes keep their own English.** 贡献 / gòng xiàn / contribution, written above 可以, gave "contribution" to 可以. The meaning, the
  gaps and the arrangement repeating down the column now decide. Tried at five spacings, tight to loose.
- Checked: 4 more test cases; Linux tests 374 + 38 passed. No Simulator or iPad run.

## Two columns, and the same answer every time (backlog W2 to W4, 18:20 UTC)

Two columns of correct notes on a page, read perfectly:

| Page | Notes | Right on main | Right now |
| --- | --- | --- | --- |
| Lists, one note a row | 480 | 450 | 479 |
| Stacked: Hanzi, Pinyin, English | 480 | 3 | 480 |
| Stacked: Pinyin, Hanzi, English | 468 | 467 | 467 |
| Stacked: English, Hanzi, Pinyin | 300 | 295 | 300 |

- **Notes in two columns stay apart.** Pinyin side by side is no longer joined into one word when each piece is directly under or over
  Hanzi of its own. A word written with wide gaps between its syllables still counts as one.
- **The same ink gives the same answer.** When every reader read the English differently, the winner was picked by chance and could change
  each time the app was started. Now real words win ("more" over "morc"), then the first reader. Three full runs gave identical results.
- **Pinyin that drifts sideways still belongs to its Hanzi** (backlog W4). With words up to 9 pt up or down, rows up to 18 pt left or right
  and sizes 20% off, 12 of 600 stacked notes were missed and now none are; with 14 pt and 28 pt, 3 are.
- Checked: 8 more test cases; Linux tests 377 + 38 passed. No Simulator or iPad run.

## The first objective's note in every layout (backlog W5, 19:30 UTC)

- `好 hǎo xiang` already gave 像 when written on one line. **With the Pinyin under or over 好** it became two notes and two suggestions,
  "good" and "to seem like". It is now one note with one suggestion, also in lists, stacked pages and two columns.
- Checked: 6 more test cases; Linux tests 378 + 38 passed; the page checks above are unchanged. No Simulator or iPad run.

## In Xcode (2026-12-28)

Built with Xcode 27.3 with no compile errors, then tested on an iOS 27.2 Simulator and on the iPad (iPadOS 27.2.1).

- **A pinch leaves the page where the fingers put it.** Zoomed out, the page used to slide back to the top-left corner when the
  fingers lifted. Room is now added around the page while zooming, so the view's place stays valid. Panning back toward the
  page takes the room away, and a pan alone never adds any. Checked: 2 new tests in `CanvasTests`; on the iPad, confirmed
  by the student and by the trace.
- **The Simulator's missing Chinese is an expectation, not a known issue.** Apple's handwriting reader lists no Chinese in
  the Simulator, and the app does not depend on it. The test now expects none in the Simulator and Chinese on the iPad.
- **Ink search waits for the reading.** A search straight after new ink could run before the reader had read it, and found
  nothing (about 2 runs in 3 in the Simulator).
- **The Paddle UI test skips when the models are missing**, instead of failing after scrolling.
- **One-page test list** (`docs/testing/test-page.md`, `JIBIJITests/TestPageTests.swift`): 86 items chosen to break things,
  each with the answer for every part, checked against the app's dictionary. `TEST_RUNNER_JIBIJI_SHEET=page` scores a pulled
  copy. Plans: the GoodNotes-style page ideas (`docs/product/plans.md`).
- **Still flaky in the Simulator:** finger-drawn ink sometimes isn't drawn on screen in `testInkIsSavedAndReopenedAfterRelaunch`,
  though it is saved. Main fails the same way (3 runs in 5), and the dotted paper is not the cause (see the progress report).
- **Filled-in meanings are the learner's.** When the student writes no meaning, a reviewed list gives 43 common words the
  sense a learner means: 年 nián "year" not "grain", 给 gěi "to give; for", 太 tài "too; very; extremely". The list is built
  only from each word's own dictionary senses, and a test checks this. Places that only point elsewhere in the dictionary
  (西安 → 西安市) now get a meaning. Checked: `LearnerMeaningsTests`, and a dictionary dump diff (95 lines change).
