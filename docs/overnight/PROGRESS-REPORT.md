# Overnight progress report (2026-12-27)

Final report, 11:30 am Pacific. Details of each change: [CHANGELOG.md](CHANGELOG.md). What was planned: [BACKLOG.md](BACKLOG.md).

## Where it stands

- All work is on branch `claude/sharp-newton-9n1lcu`, on top of main `923ba14`. Main and the teammates' branches are untouched.
- **Not on GitHub.** Every push is refused (403): the Claude GitHub App has no access to this repository.
  The commits are in `jibiji-overnight.bundle`, sent in the chat. From a clone of the repository, get the branch with
  `git fetch path/to/jibiji-overnight.bundle claude/sharp-newton-9n1lcu:claude/sharp-newton-9n1lcu`.
- **Not built in Xcode.** There is no Mac here. The logic tests pass on Linux and the changed screens pass a type check against
  stand-in declarations. That does not show that the app builds, looks right, or works on an iPad.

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

1. Build, then run both test targets. Expect to fix small compile errors in the screens, if any.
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
