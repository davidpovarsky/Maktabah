#!/bin/bash
# make.sh OUTDIR: writes the symbol sets of the three styles and the pictures that show them. Needs a Mac with Xcode.
# Drawings.swift holds the drawings; Make.swift turns them into symbol sets; Sheets.swift makes the pictures.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=$1; work=$(mktemp -d); mkdir -p "$out"
mkdir "$work/make" "$work/sheets" "$work/Assets.bundle"
cp "$here/Drawings.swift" "$work/make"; cp "$here/Make.swift" "$work/make/main.swift"
xcrun swiftc -O "$work"/make/*.swift -o "$work/m"; "$work/m" "$out"
printf '<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>icons</string></dict></plist>' > "$work/Assets.bundle/Info.plist"
xcrun actool "$out/MaayanotIconStyles.xcassets" --compile "$work/Assets.bundle" --platform macosx --minimum-deployment-target 26.0 > /dev/null
cp "$here/Drawings.swift" "$here/../../Source/ChavrusaText/Naming/MaayanotIcon.swift" "$work/sheets"; cp "$here/Sheets.swift" "$work/sheets/main.swift"
xcrun swiftc -swift-version 5 -target arm64-apple-macos26.0 "$work"/sheets/*.swift -o "$work/s"; "$work/s" "$work/Assets.bundle" "$out"
