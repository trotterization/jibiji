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
