# JIBIJI test sheet

Write these once on the iPad, each page on a new notebook page, with your normal handwriting. Every word has a known
answer, so after the pages are pulled off the iPad the local tests score them (`WrittenTestSheetTests` in
`JIBIJITests/TestSheetTests.swift`, which holds the same list with the answers). The score covers: was the word found,
is its Pinyin right, is its meaning right, and were any cards made for something that isn't a sheet word (a note split in
pieces, a crossed-out word, a scribble).

- Write each numbered item as its own note, top to bottom. Don't write the numbers.
- Do the odd things on purpose: missing tones, a wrong tone, a gap, a cut-short word. Those are the tests.
- The "How" column says where to put it or what to leave out. If it's blank, write it on one line: Hanzi, Pinyin, meaning.
- About 40 minutes in all. No need to tap Suggest or make cards, except the one timing check on page 5: the tests do the rest.

## Page 1: fields and tones

| # | Write | How |
| --- | --- | --- |
| 1 | 你好 nǐ hǎo hello | |
| 2 | 谢谢 xiè xie thank you | second syllable has no mark |
| 3 | 好 ⎵⎵⎵ hǎo xiàng | leave a gap after 好; no meaning |
| 4 | 学习 xue xi to study | no tone marks |
| 5 | 朋友 péng you | no meaning |
| 6 | 老师 lǎo shí teacher | the mark on shi is wrong on purpose |
| 7 | 中国 zhōng | stop after zhōng; no meaning |
| 8 | 喜欢 | Hanzi only |
| 9 | māma | Pinyin only |
| 10 | 女 nǚ woman | ü with its dots |
| 11 | 六 liù six | |
| 12 | 知道 zhīdào to know | Pinyin joined, no space |
| 13 | 等于 deng | no mark, second syllable left off |

## Page 2: where things are

| # | Write | How |
| --- | --- | --- |
| 14 | 电脑 diàn nǎo computer | Pinyin **above** the Hanzi, meaning to the right |
| 15 | 苹果 píng guǒ apple | meaning on the line **below** |
| 16 | 咖啡 kā fēi coffee | right at the right edge of the screen |
| 17 | 医生 yī shēng doctor | let the line slope upward |
| 18 | 大 dà big | very large |
| 19 | 小 xiǎo small | very small |
| 20 | 猫 māo cat | same line as 21, wide gap between |
| 21 | 狗 gǒu dog | same line as 20 |
| 22 | 茶 chá tea | draw a circle around 茶 |
| 23 | 睡觉 shuì jiào to sleep | draw an arrow pointing at it from the left |

## Page 3: kinds of words

| # | Write | How |
| --- | --- | --- |
| 24 | 虎头蛇尾 hǔ tóu shé wěi | idiom; no meaning |
| 25 | 虽然 suī rán although | |
| 26 | 但是 dàn shì but | |
| 27 | 已经 yǐ jīng already | 已, not 己 |
| 28 | 自己 zì jǐ oneself | 己, not 已 |
| 29 | 认真 rèn zhēn serious | |
| 30 | 伤 shāng injury | |
| 31 | 四 sì four | |
| 32 | 十 shí ten | |
| 33 | 中文 Zhōngwén Chinese | capital Z, joined |
| 34 | 北京 Běi jīng Beijing | capital B |
| 35 | 时间 shí jiān time | |
| 36 | 吃饭 chī fàn to eat | |

## Page 4: how notes are really written

Write these the way you would in class. The words are scored like the other pages; the card kinds and links are checked
by reading the cards it makes: one card per note, of the right kind, with the link kept.

| # | Write | How | Card it should make |
| --- | --- | --- | --- |
| 37 | 虎头蛇尾 hǔ tóu shé wěi | then on the line below: 做事不要虎头蛇尾 | idiom, with the sentence as its usage |
| 38 | 虽然…但是… | then on the line below: 虽然很累，但是很开心 | grammar, grounded in that sentence |
| 39 | 与 = 和 | write 古汉语 beside it | Classical Chinese: 与 means 和 |
| 40 | 预习 yù xí to prepare a lesson | underline 预, draw an arrow to a new note: 预 = 先 | the word, plus a link card 预 = 先 |
| 41 | 学习 xué xí to study | circle 习, draw a line to a new note: 习惯 xí guàn habit | the word, plus 习惯 linked to it |
| 42 | 休 | write beside it: 人 + 木 | component: 休 is 人 + 木 |
| 43 | 之 = 的 | write 古汉语 beside it | Classical Chinese: 之 means 的 |

## Page 5: the cases most likely to break

Bugs already seen, and the ones to expect next.

| # | Write | How |
| --- | --- | --- |
| 44 | 很 hen very | no mark (hen is also an English word) |
| 45 | 慢慢 man man slowly | no marks (man is also an English word) |
| 46 | hu tou she wei | Pinyin only, no marks, on one line |
| 47 | 好像 hao xiang to seem like | no marks; write the ang of xiang joined |
| 48 | 不是 bú shì | bú as it's said, not bù |
| 49 | 一个 yí ge | yí as it's said, not yī |
| 50 | 绿 lv green | v for ü, no mark |
| 51 | 平安 píng'ān safe | with the apostrophe |
| 52 | 负责 fùzé responsible for? | with the question mark |
| 53 | 一点儿 yì diǎnr a little | the r joined to dian |
| 54 | 银行 yín háng bank | |
| 55 | 长大 zhǎng dà to grow up | |
| 56 | 草莓 cǎo méi strawberry | first write 苹果, cross it out, then write this beside it |
| 57 | 认识 rèn shi to know; to recognize | let the meaning wrap onto a second line |
| 58 | 上 shàng up | almost no space between this line and the next |
| 59 | 下 xià down | right under 58 |
| 60 | 注意 zhù yì pay attention | small, in the left margin |

**Timing check (page 5 only):** when the page is done, tap Suggest once and wait for it to finish. Then open Cards, tap
Generate once, and wait. The iPad trace records how long each took.

## After writing

Tell Claude which pages they are. It pulls them (`scripts/pull-ipad-evidence.sh`) and runs:

```bash
TEST_RUNNER_JIBIJI_SHEET=1 TEST_RUNNER_JIBIJI_PAGES=page-20,page-21,page-22,page-23,page-24 xcodebuild test-without-building -only-testing:JIBIJITests/WrittenTestSheetTests ...
```

The score goes to `../jibiji-device-evidence-private/ipad/sheet-report.md`.
