# Overnight backlog (2026-12-27)

From the reviewer's report. Numbers are the reviewer's. P0 data loss, P1 wrong behaviour, P2 quality of life, P3 polish.
States: done, doing, todo, needs Xcode, owner decides.

| # | Pri | Item | State |
| --- | --- | --- | --- |
| A | P1 | Page can scroll without end after #47 (overscroll grows the page) | done |
| 2 | P1 | Suggest "repairs" notes that are already complete and correct | done |
| 3 | P1 | děi, zhèi and erhua Pinyin rejected as malformed | done |
| 4 | P1 | English on cards loses its punctuation | done |
| 5 | P1 | Nearly every card says Needs review | done |
| 6 | P1 | A failed New Page moves the wrong page into a folder | done |
| 7 | P1 | A failed reading is cached until the ink changes | done |
| 1 | P1 | One new stroke un-approves every card on the page | done |
| 9 | P1 | Removing an accepted note leaves its draft card looking approved | done |
| 8 | P1 | A damaged page list locks the whole notebook | done |
| 10 | P2 | Damaged library, card and note files stay read-only without saying so | done |
| 11 | P2 | Save failures are barely visible and not retried | done |
| 12 | P2 | Apostrophes in Pinyin treated as something filled in | done |
| 17 | P2 | A discarded out-of-date card can't be brought back | done |
| 18 | P2 | Saving a blank card edit silently does nothing | done |
| 19 | P2 | Approve all cards that need no review | done |
| 20 | P2 | Reopen on the page last written | done |
| 21 | P2 | Study: previous, shuffle, English first, again / got it | done |
| 22 | P2 | Export: show failures, name the file after the page | done |
| 23 | P2 | Export can contain the same row twice | done |
| 16 | P2 | Pages can't be deleted | done |
| 24 | P3 | Folder delete unconfirmed; rename drops the filter | done |
| 25 | P3 | Card source shows debug text | done |
| 28 | P3 | README and docs out of date | done |
| 14 | P2 | Whole-page hashing on the main thread per stroke | done |
| 15 | P2 | Home previews load on the main thread | needs Xcode |
| 26 | P3 | Keyboard shortcuts | needs Xcode |
| 27 | P3 | Accessibility: text sizes, Reduce Motion, contrast | needs Xcode |
| 13 | P2 | Spoken tone changes (bú shì, yí ge) marked wrong | owner decides |
| B | P2 | Code scanning fails on main (Semgrep exit code 3) | done |

## Second review (11:20 UTC)

A second reviewer checked tonight's changes and walked through a class session again.

| # | Pri | Item | State |
| --- | --- | --- | --- |
| R1 | P0 | A crash while deleting or restoring a page could leave it in no list (new tonight) | done |
| R2 | P1 | Finishing a note later made a second card for the same word (new tonight) | done |
| R3 | P1 | A small mark on the next line made the card above out of date (new tonight) | done |
| R4 | P1 | One more stroke anywhere threw away suggestions and a running Generate | done |
| R5 | P1 | The Paddle UI test can't pass in CI, where its models are missing | done |
| R6 | P2 | An out-of-date card could only be discarded | done |
| R7 | P2 | A card never took a corrected reading | done |
| R8 | P2 | English First showed the Pinyin | done |
| R9 | P2 | Start Over after a missed pass had only the missed cards | done |
| R10 | P2 | A swipe on Edit Card lost the typing | done |
| R11 | P2 | A failed card or note save was not tried again | done |
| R12 | P2 | Notes accepted while their file was damaged vanished after Start Over (new tonight) | done |
| R13 | P2 | Cards and notes from a newer version were offered Start Over (new tonight) | done |
| R14 | P2 | Recently Deleted could list "Page 2" twice (new tonight) | done |
| R15 | P2 | "Couldn't be saved" appeared under the title "Page kept safe" | done |
| R16 | P3 | A page couldn't be named from the page itself | done |
| R17 | P3 | The damaged-cards message appeared twice | done |

## Third review (11:33 UTC, mistakes only)

| # | Pri | Item | State |
| --- | --- | --- | --- |
| T1 | P1 | Another word written in the same place overwrote an approved card (new tonight) | done |
| T2 | P1 | A small note inside a big one took over its card (new tonight) | done |
| T3 | P1 | A new word written twice made two cards (new tonight) | done |
| T4 | P2 | Keep did not last for a card from an accepted note (new tonight) | done |
| T5 | P2 | Accepting, or redoing a Replace, while cards are read | done |
| T6 | P3 | English First showed the Pinyin of idiom cards | done |

## Fourth review (13:46 UTC, mistakes only: the last card fixes, and recognition)

| # | Pri | Item | State |
| --- | --- | --- | --- |
| U1 | P1 | "rice bowl" became "bowl" on the card, unflagged (from a merged fix) | done |
| U2 | P1 | Right English was respelled: disk to dish, students to student (from a merged fix) | done |
| U3 | P1 | English that looks like Pinyin (you, he, can, tea) was swallowed into the Pinyin (also on main) | done |
| U4 | P1 | Right Pinyin called wrong: 喝 hē, 妻子 qīzi (also on main) | done |
| U5 | P1 | English First showed the Pinyin of 吗 ma, 他 ta (new tonight) | done |
| U6 | P2 | A kept, approved card lost its approval (new tonight) | done |
| U7 | P2 | A kept card not yet approved again was replaced by another word (new tonight) | done |
| U8 | P2 | `lv` and `nv` were filed as English (also on main) | done |
| U9 | P2 | Tone digits leaked into the meaning: "2 to study" (also on main) | done |
| U10 | P2 | 长 cháng long became 长龙 without a warning (from tonight's accuracy work) | done |
| U11 | P2 | An approved 长 cháng card was overwritten by 长 zhǎng (new tonight, found while fixing) | done |
| U12 | P3 | English spelled like the Pinyin itself (北京 Běijīng Beijing) was left as a line of its own | done |
| U13 | P2 | English two rows under the Hanzi, with the Pinyin between (茶 / chá / tea), was dropped (also on main) | done when the dictionary has that meaning; other wording stays a line of its own |
| U14 | P3 | 说 shuō he says: "he" was taken as the start of 说合 | done |

## Misreading check (15:20 UTC)

| # | Pri | Item | State |
| --- | --- | --- | --- |
| V1 | P1 | Right Pinyin with no English got another reading's meaning: 故事 gùshi "old practice" (also on main) | done |
| V2 | P2 | `old variant of` rows hid the real word of the same reading (饮 yǐn) (also on main) | done |
| V3 | P3 | "empt" from two readers was kept over "empty" from the third (from the U1 fix) | done |

## Full pages (16:20 UTC)

| # | Pri | Item | State |
| --- | --- | --- | --- |
| W1 | P1 | In notes stacked as Hanzi, Pinyin, English down a column, each English went to the note below it (also on main) | done |
| W2 | P1 | In two columns, `jí` under 集 and `zhào` under 照 were joined as one word's Pinyin (also on main) | done |
| W3 | P2 | When all readers differed, the English or Hanzi picked changed from one launch to the next | done |
| W4 | P2 | Short Pinyin that had drifted a little sideways was not seen as under its Hanzi (also on main) | done |
| W5 | P1 | `好` with `hǎo xiang` written under or over it, the first objective's example, gave two suggestions (also on main) | done |
