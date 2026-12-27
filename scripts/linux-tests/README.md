# Logic tests without a Mac

`run.sh` builds the app's non-UI sources, unchanged, against small stand-ins for PencilKit, CoreGraphics, CoreText,
UIKit, CryptoKit and OSLog, and runs the same test files Xcode runs. It is for cloud sessions and quick checks.

```bash
scripts/linux-tests/run.sh
```

It needs a Swift 6 toolchain (`SWIFT=/path/to/swift` picks one) and an English word list
(`apt-get install wamerican-large`, or `JIBIJI_WORDS=/path/to/words`).

Then check the types of the SwiftUI screens (`HomeView`, `NotePageView`, `FlashcardsView`, `SuggestionOverlay`, `Theme`,
`JIBIJIApp`), the canvas and tool bar, and `CanvasTests` against the declarations in `Screens/`:

```bash
scripts/linux-tests/check-screens.sh
```

That finds misspelled names, missing arguments and wrong types. It draws and runs nothing, and Xcode may still refuse a
screen that passes. If a screen starts using more of SwiftUI, add the declaration to
`Screens/SwiftUI/SwiftUI.swift`; for UIKit and PencilKit's canvas, to `Screens/Shims/Canvas.swift`.

**What a pass means:** saving, notebook, dictionary, Pinyin, note grouping, suggestions, cards, export and in-place
Replace logic behave as the tests expect. **What it does not cover:** SwiftUI screens, the canvas, PencilKit's own
behaviour, Vision and the OCR models. Those files and their tests are left out (see the lists in `run.sh`). A pass here is
never a Simulator or iPad result.
