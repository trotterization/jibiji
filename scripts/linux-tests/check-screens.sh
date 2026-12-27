#!/bin/bash
# Type-checks the app's SwiftUI screens on Linux against declarations in Screens/. Run run.sh first: it builds the modules used
# here. This catches misspelled names, missing arguments and wrong types; only Xcode shows that a screen builds and works.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; repo="$(cd "$here/../.." && pwd)"
build="${JIBIJI_LINUX_BUILD:-$here/.build}"; out="$build/screens"; swift="${SWIFT:-swift}"; swiftc="${swift%swift}swiftc"
mods="$("$swift" build --show-bin-path --package-path "$build/package" --scratch-path "$build/out")"
[ -d "$mods/PencilKit.swiftmodule" ] || { echo "Run scripts/linux-tests/run.sh first." >&2; exit 1; }
rm -rf "$out"; mkdir -p "$out"
"$swiftc" -swift-version 6 -emit-module -module-name UniformTypeIdentifiers -o "$out/UniformTypeIdentifiers.swiftmodule" "$here"/Screens/UniformTypeIdentifiers/*.swift
"$swiftc" -swift-version 6 -suppress-warnings -emit-module -module-name SwiftUI -I "$mods" -I "$out" -o "$out/SwiftUI.swiftmodule" "$here"/Screens/SwiftUI/*.swift
screens=(App/JIBIJIApp App/Theme Notes/HomeView Notes/NotePageView Notes/FlashcardsView Notes/Suggestions/SuggestionOverlay Notes/PencilCanvasView Notes/InkTools Notes/InkToolBar)
files=(); for s in "${screens[@]}"; do files+=("$repo/JIBIJI/$s.swift"); done
"$swiftc" -swift-version 6 -emit-module -enable-testing -module-name JIBIJI -D DEBUG -D JIBIJI_SCREEN_CHECK -I "$mods" -I "$out" -o "$out/JIBIJI.swiftmodule" \
  "$here"/Screens/Shims/*.swift "$build"/package/Sources/JIBIJI/*.swift "${files[@]}" 2>&1
echo "Screens type-check: ${#screens[@]} files"
# The canvas tests need a real PencilKit canvas to run, so here they are only type-checked, against the module made above.
"$swiftc" -swift-version 6 -typecheck -module-name CanvasTests -I "$out" -I "$mods" "$repo/JIBIJITests/CanvasTests.swift" "$repo/JIBIJITests/SyntheticInk.swift" 2>&1
echo "Canvas tests type-check"
