#!/bin/bash
# TRIAL ONLY: typecheck the app repo's own API probes against the unpacked package.
# usage: probe.sh <Xcode app name> <configuration note>
T=/Users/m1/builds/maayanot-anytype-trial-20261223; S=$T/sdk; X=$1
export DEVELOPER_DIR=/Applications/$X.app/Contents/Developer
SDKP=$(xcrun --sdk iphonesimulator --show-sdk-path)
F=(); while IFS= read -r m; do F+=(-Xcc "-fmodule-map-file=$m"); done < <(find $S/Clang $S/Include -name "*.modulemap" 2>/dev/null)
while IFS= read -r h; do F+=(-Xcc "-I$S/$h"); done < $T/scripts/headers.txt
for p in Distribution MiniApps LocalAnnotation Production; do
  xcrun swiftc -typecheck -swift-version 5 -target arm64-apple-ios27.0-simulator -sdk "$SDKP" -module-cache-path $T/mc-$X \
    -F $S/Frameworks -I $S/Modules "${F[@]}" $T/scripts/OriginalEditor${p}APICheck.swift > $T/scripts/probe-$X-$p.log 2>&1
  echo "$X $p exit $? errors $(grep -c 'error:' $T/scripts/probe-$X-$p.log)"; grep -m3 'error:' $T/scripts/probe-$X-$p.log | cut -c1-400
done
