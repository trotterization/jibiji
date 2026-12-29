# Overnight progress report (2026-12-27)

Final report, 11:30 am Pacific. Details of each change: [CHANGELOG.md](CHANGELOG.md). What was planned: [BACKLOG.md](BACKLOG.md).

## Where it stands

- All work is on branch `claude/sharp-newton-9n1lcu`, on top of main `923ba14`. Main and the teammates' branches are untouched.
- **On GitHub** as branch `claude/sharp-newton-9n1lcu`. No pull request is open; none should be opened or merged to main
  without the team's say.
- **Built in Xcode** on 2026-12-28 (Xcode 27.3, iOS 27.2 Simulator, iPadOS 27.2.1 iPad). It built with no compile errors.
  Results below, Simulator and iPad separately.

## Checked on 2026-12-28 (Xcode)

### Simulator (iPad Air 11-inch (M4), iOS 27.2)

- **Logic and canvas tests (JIBIJITests):** 447 + 38 pass, none known to fail. The run before today's fixes had 439 passed and 1 "known issue"; see the
  fixes below. Four tests are skipped by design: they replay private iPad pages or dump the dictionary, and run only when
  asked for.
- **UI tests (JIBIJIUITests):** 10 tests. In the final full run, 9 passed and 1 was skipped by design (it runs only on an iPad).
  - The Paddle reader test passes once the reading models are installed (`scripts/setup-paddle-models.sh`). Without them
    it now skips with that message instead of failing.
  - **Still flaky:** `NotePageUITests.testInkIsSavedAndReopenedAfterRelaunch`. Strokes drawn with a finger are saved, but
    sometimes they are not drawn on screen. With the committed code it failed 1 run in 5. With the dotted paper turned off it
    failed 3 in 5, so the paper is not the cause. Main (`923ba14`, before the overnight work) failed 3 in 5 the same way, so this branch didn't cause it. When it fails, only
    the end of the last stroke shows: the Simulator's PencilKit didn't draw the finished strokes. Ink shows normally on
    the iPad. Not fixed. Next step: try it on another Simulator runtime, and see whether a scroll redraws the ink.
- **Fixed today:**
  - The Simulator lists no Chinese for Apple's handwriting reader. This is an Apple limit, and the app does not depend
    on it, since Chinese is read by Vision and Paddle. It was recorded as a "known issue" on every run. It is now an
    expectation per platform: the Simulator must list none and the iPad must list Chinese.
  - An ink search test failed about 2 runs in 3, because the search could run before the reader had read the ink. The search
    now waits for the reading.
  - The Paddle UI test checked for missing models only after scrolling, so it failed instead of skipping.

### iPad (iPad Air 11-inch (M4), iPadOS 27.2.1)

- Installed from Xcode and used by the student.
- **Zoom:** a pinch now leaves the page where the fingers put it. Before, zoomed out, it slid back to the top-left
  corner. Confirmed by the student. The iPad's trace shows the view unchanged after every pinch.
- **`hao xiang`** (written without 好): Suggest offered 好像 hǎoxiàng "to seem like; to look like", and Replace wrote it
  correctly. The card was not made yet, so the first objective is still open. It is item 48 on the new test page.
- Items 3 to 7 of the list below have not been checked on the iPad yet.
- **Found by the test page's answers, and fixed in the Simulator:** a meaning the student did not write was filled in from
  the dictionary's first sense, which is often not the one a learner means. For example, 年 nián was "grain", 给 gěi "to; for",
  and 太 tài "highest; greatest". Places such as 西安 got no meaning at all.
  - A reviewed list (`LearnerMeanings.swift`) now gives the learner's meaning for 43 common words. Each meaning is built
    from that word's own dictionary senses, and a test checks this.
  - A place that only points to another entry (西安 → 西安市) gets that entry's meaning.
  - The dictionary dump of common words changes in 95 lines: these 43 and about 50 places. The words were reviewed from
    the 450 most common single characters. Not yet seen on the iPad.
- **New:** a one-page test list (`docs/testing/test-page.md`, 86 items) replaces the five-page sheet. Once it is written, it
  is pulled once and replayed on the Mac after each change. Each item can also be replayed with a part left out. Its answers
  are checked against the app's dictionary (`TestPageTests`).

## What is different in the app

| Area | Before | Now |
| --- | --- | --- |
| Suggest | "Repaired" notes that were already right; refused děi, zhèi and nǎr | Says the note is complete; reads them |
| English | 你 nǐ *you* lost its English; 茶 chá *tea* made no card | Kept as written, never swapped for a dictionary word one letter off |
| Stacked notes | Hanzi / Pinyin / English down a column: each English went to the note below | Each note keeps its own, in one column or two |
| `好 hǎo xiang` | Two suggestions when the Pinyin was under 好 | One, 像, wherever the Pinyin is |
| Same ink, same answer | When readers all disagreed, the result could change from one launch to the next | Always the same |
| Cards | Nearly all said Needs review; English lost its punctuation | Flagged only when something was filled in, changed, unclear or unknown |
| Approved cards | One stroke anywhere on the page un-approved all of them | Only a change to the card's own note does |
| Pages | Could not be deleted | Delete, and put back from Recently Deleted (new) |
| Damaged files | A damaged page list locked the notebook | Rebuild or start over; the damaged file is always kept |
| Saving | A failed save was easy to miss and waited for the next stroke | Said once, then tried again by itself |
| Writing on | One more stroke cancelled Suggest and Generate | They finish; only the note you wrote on is dropped |
| Study | Flip and next | Previous, Again / Got It, missed cards again, shuffle, English first (new) |
| Export | Failed silently, named `page-1-quizlet` | Says so, named after the page, no repeated rows |
| Opening | Always the first page | The page that was open |
| Naming | Only from Home | Also from the Pages menu while writing |

Also on the branch: the open fix PRs #33, #34, #37, #40, #42, #45, #46 and #47, merged together so they could be tested as one.

## New features, against the freeze

CLAUDE.md freezes features. You asked for gaps and quality of life to be built, so these went in and the team should know:
deleting and putting back pages, the study options, approving all ready cards at once, keeping an out-of-date card, renaming a
page from the Pages menu, and opening on the last page.

## To check in Xcode and on the iPad

1. ~~Build, then run both test targets.~~ Done 2026-12-28: no compile errors; results above.
2. Write `好 hǎo xiang`, ask for a suggestion, accept 像, make the card. This is still the first objective, and still not done.
3. Pull a page past its end several times: it must not get longer.
4. Delete a page, put it back, force-quit, reopen.
5. Ask for a suggestion and keep writing elsewhere: the suggestion must still arrive, and writing must stay smooth.
6. Approve a card, force-quit, reopen: it is still approved. This depends on PencilKit keeping strokes exactly as they were.
7. Approve a card, write elsewhere on the page: it stays approved. Change its own ink: it asks again.

## How it was checked

- 378 + 38 logic tests pass on Linux (305 when the night began). One is skipped by name there and runs in Xcode.
- Four reviews: one for gaps, one for gaps and mistakes, two for mistakes only. The last three found 15 mistakes in tonight's own
  changes, and two in the merged fix PRs; each was fixed. That is a reason to read the cards code (`PageFlashcards.swift`) with care before merging.
- 3,600 correct notes, read perfectly, went through the real code: 2 come out wrong, both flagged, against 249 on main.
  On full pages (lists, stacked notes, one column or two, a little uneven), 0 to 3 notes in each set of 300 to 1,200 are missed.
  On main, nearly every note stacked as Hanzi, Pinyin, English is.
  With three simulated readers making random mistakes, 60 of 2,500 are wrong or missing, against 229 before; every wrong one is flagged.
  Handwriting recognition itself was not measured.
- Code scanning: a strict local scan with a test rule passes now and failed before. The real rules can only run on GitHub.
- The canvas (`PencilCanvasView.swift`) and its tests are type-checked against stand-in declarations. Its tests have not run since
  tonight's change to it; they need the Simulator.

## Still open

- Needs Xcode: loading Home previews off the main thread, keyboard shortcuts, larger text sizes, Reduce Motion and contrast.
- One stacked note alone (Hanzi / Pinyin / English) keeps its English only when the dictionary has that meaning (backlog U13).
- Main's code scanning keeps failing until this branch, or its rewording of four lines, is merged.

## Decisions for you

- Spoken tone changes (bú shì, yí ge) are marked as wrong tones, because the dictionary writes bù shì and yī ge. Accept both?
- Deleted pages are kept forever. Should they be cleared after some time?
- Open a draft pull request from this branch? None was opened.
- PR #34 (the dotted paper) is on this branch. Its paper is not what hides finger-drawn ink in the Simulator UI test (see above).
