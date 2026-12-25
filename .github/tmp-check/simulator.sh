set -uo pipefail
. .github/tmp-check/xcode.sh
A=/tmp/Check.app; mkdir -p $A
{ echo 'import SwiftUI
struct MaayanotReaderPinch {}'
  awk '/^\/\/\/ Where the cards on screen are/{p=1} /^\/\/\/ The open book stands above/{p=0} p' Source/ChavrusaText/Library/MaayanotLibraryHomeView.swift
  echo 'extension MaayanotReaderZoom { func ask(_ id: String) -> CGRect? { source = id; findSource(); return sourceFrame }; var kept: Int { frames.count } }'
  awk '/^\/\/\/ Whether the study-together window/{p=1} /^#if canImport\(iTorahCommunicationKit\)/{p=0} p' Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift
} > /tmp/extracted.swift
xcrun swiftc -swift-version 6 -parse-as-library -sdk $SDK -target $(uname -m)-apple-ios${MAJOR}.0-simulator /tmp/extracted.swift .github/tmp-check/app.swift -o $A/Check || exit 1
cat > $A/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>t.check</string><key>CFBundleExecutable</key><string>Check</string><key>CFBundleName</key><string>Check</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string><key>CFBundleShortVersionString</key><string>1</string><key>UILaunchScreen</key><dict/><key>MinimumOSVersion</key><string>${MAJOR}.0</string></dict></plist>
P
xcrun simctl list devices available | grep -A40 -- "-- iOS $MAJOR" | grep iPad | head -3
ID=$(xcrun simctl list devices available | awk "/-- iOS $MAJOR/{p=1;next} /^--/{p=0} p" | grep iPad | grep -oE '[0-9A-F-]{36}' | head -1)
xcrun simctl boot $ID; xcrun simctl bootstatus $ID -b | tail -1
codesign -s - -f $A; xcrun simctl install $ID $A
xcrun simctl launch --console --terminate-running-process $ID t.check > /tmp/out.txt 2>&1 & L=$!
for i in $(seq 60); do grep -q DONE /tmp/out.txt && break; sleep 2; done; kill $L; cat /tmp/out.txt; grep -q DONE /tmp/out.txt
