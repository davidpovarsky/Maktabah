#!/bin/bash
# TRIAL ONLY. Builds the small host with Xcode 27.0, the only compiler that accepts the package.
D=/Users/m1/builds/maayanot-anytype-trial-20261223; cd $D/host || exit 2
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
[ $(df -g /System/Volumes/Data | tail -1 | awk '{print $4}') -ge 15 ] || { echo "stop: low space"; exit 3; }
/opt/homebrew/bin/xcodegen --spec project.json --quiet || exit 4
xcodebuild build-for-testing -project AnytypeTrial.xcodeproj -scheme AnytypeTrial -configuration Debug -destination "generic/platform=iOS Simulator" -derivedDataPath $D/Derived -jobs 4 > $D/build.log 2>&1
r=$?; echo "build exit $r"; grep -E "error:" $D/build.log | sort -u | cut -c1-400 | head -15; exit $r
