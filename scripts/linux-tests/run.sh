#!/bin/bash
# Runs JIBIJI's logic tests on Linux (or any machine with a Swift 6 toolchain and no Xcode).
# Usage: scripts/linux-tests/run.sh [extra `swift test` arguments, e.g. --filter NoteStoreTests]
# SWIFT=/path/to/swift picks a toolchain; JIBIJI_WORDS=/path/to/words sets the English word list.
# This is not an iOS build: SwiftUI screens, PencilKit's own behaviour, Vision and OCR are not covered.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; repo="$(cd "$here/../.." && pwd)"
build="${JIBIJI_LINUX_BUILD:-$here/.build}"; pkg="$build/package"
export JIBIJI_WORDS="${JIBIJI_WORDS:-/usr/share/dict/words}"
[ -s "$JIBIJI_WORDS" ] || { echo "No English word list at $JIBIJI_WORDS (try: apt-get install wamerican)" >&2; exit 1; }

# Files that need UIKit views, SwiftUI, Vision or ONNX Runtime.
skip_app=" JIBIJIApp BuildStamp NotebookCoverView Theme FlashcardsView HomeView InkToolBar InkTools NotePageView PencilCanvasView SuggestionOverlay RecognitionCheckView PaddleTextPipeline PinyinOCR VisionInkReader RecognitionProbe ${JIBIJI_LINUX_SKIP_APP:-} "
skip_tests=" CanvasTests InkToolsTests PaddlePipelineTests PinyinContextRoutingTests RecognitionFallbackTests RecognitionProbeTests ${JIBIJI_LINUX_SKIP_TESTS:-} "

rm -rf "$pkg"; mkdir -p "$pkg/Sources/JIBIJI" "$pkg/Tests/JIBIJITests"
ln -s "$here/Package.swift" "$here/Stubs" "$pkg/"
ln -s "$here"/Shims/*.swift "$pkg/Sources/JIBIJI/"
while IFS= read -r f; do n="$(basename "$f" .swift)"; case "$skip_app" in *" $n "*) ;; *) ln -s "$f" "$pkg/Sources/JIBIJI/";; esac; done < <(find "$repo/JIBIJI" -name '*.swift')
for f in "$repo"/JIBIJITests/*.swift; do n="$(basename "$f" .swift)"; case "$skip_tests" in *" $n "*) ;; *) ln -s "$f" "$pkg/Tests/JIBIJITests/";; esac; done

swift="${SWIFT:-swift}"
"$swift" build --build-tests --package-path "$pkg" --scratch-path "$build/out"
# Bundle.main is the folder of the test binary.
bin="$("$swift" build --show-bin-path --package-path "$pkg" --scratch-path "$build/out")"
ln -sf "$repo/JIBIJI/Lexicon/CEDICT.tsv" "$repo/JIBIJI/Assets/Fonts/LXGWWenKaiTC-Regular.ttf" "$bin/"
# Skipped by name: the stand-in glyph tracer draws the i 0.4 pt shorter than that test needs. It runs in Xcode.
exec "$swift" test --skip-build --package-path "$pkg" --scratch-path "$build/out" --skip anIThatGetsAMarkLosesItsDot "$@"
