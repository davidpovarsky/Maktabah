set -muo pipefail
say() { echo "[$(date +%T)] $*"; }
. .github/tmp-check/xcode.sh
OUT=$PWD/out; mkdir -p $OUT; A=/tmp/Opening.app; mkdir -p $A; ARCH=$(uname -m)
T=.github/tmp-check/app; cp $T/SampleA.swift.txt /tmp/SampleA.swift; cp $T/SampleB.swift.txt /tmp/SampleB.swift; F="$T/App.swift $T/AppOpening.swift $T/art/*.swift"; G="$F /tmp/SampleA.swift /tmp/SampleB.swift"
C="xcrun swiftc -sdk $SDK -target $ARCH-apple-ios17.0-simulator -parse-as-library"
:
$C -swift-version 6 -o $A/Opening $F 2>&1 | grep error: ; ls $A/Opening || exit 1
cp $T/Info.plist $A/
swiftc_mac() { SDKROOT=$(xcrun --sdk macosx --show-sdk-path) xcrun swiftc -swift-version 5 -o /tmp/sheet .github/tmp-check/sheet.swift; }; swiftc_mac 2>&1 | grep error; ls /tmp/sheet
S=/tmp/SwiftUICheck.app; mkdir -p $S; cp $T/SwiftUIApp.swift.txt /tmp/SwiftUIApp.swift
$C -swift-version 6 -o $S/Opening /tmp/SwiftUIApp.swift $T/AppOpening.swift $T/art/*.swift 2>&1 | grep error:
sed 's/check.opening/check.swiftui/' $T/Info.plist > $S/Info.plist; codesign -s - -f $A $S
K=/tmp/UIKitCheck.app; mkdir -p $K; cp $T/UIKitApp.swift.txt /tmp/UIKitApp.swift
$C -module-name Opening -swift-version 6 -o $K/Opening /tmp/UIKitApp.swift $T/AppOpening.swift $T/art/*.swift 2>&1 | grep error:
sed 's/check.opening/check.uikit/; s#<key>UIApplicationSupportsMultipleScenes</key><true/>#&<key>UISceneConfigurations</key><dict><key>UIWindowSceneSessionRoleApplication</key><array><dict><key>UISceneConfigurationName</key><string>Default</string><key>UISceneDelegateClassName</key><string>Opening.SceneDelegate</string></dict></array></dict>#' $T/Info.plist > $K/Info.plist; plutil -p $K/Info.plist | grep -A8 Scene; codesign -s - -f $K
xcrun simctl list runtimes; RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["identifier"]][-1])')
types=$(xcrun simctl list devicetypes)
ipad=$(echo "$types" | grep -oE 'com.apple.CoreSimulator.SimDeviceType.iPad-Pro-11[^)]*' | tail -1); phone=$(echo "$types" | grep -oE 'com.apple.CoreSimulator.SimDeviceType.iPhone-17$|com.apple.CoreSimulator.SimDeviceType.iPhone-17[^-e)]*' | head -1)
B=check.opening
case $DEV in ipad) set -- ipad $ipad;; *) set -- phone $phone;; esac; n=$1; say "$n $2 $RT"; {
  U=$(xcrun simctl create $n $2 $RT); xcrun simctl boot $U; xcrun simctl bootstatus $U -b >/dev/null; xcrun simctl install $U $A; xcrun simctl install $U $S; xcrun simctl install $U $K
  xcrun simctl spawn $U defaults write com.apple.keyboard.preferences x 1; sleep 20
  xcrun simctl launch $U $B >/dev/null; sleep 8; xcrun simctl terminate $U $B; sleep 2
  shot() { name=$n-$1; shift
    xcrun simctl io $U recordVideo --codec h264 -f $OUT/$name.mp4 & R=$!; sleep 4
    ( xcrun simctl launch --console-pty $U $B "$@" > $OUT/$name.log 2>&1 & ) ; sleep 9; kill -INT $R; for i in 1 2 3 4 5 6 7 8 9 10; do kill -0 $R 2>/dev/null || break; sleep 1; done; kill -9 $R 2>/dev/null; xcrun simctl terminate $U $B; sleep 2; say "== $name"; grep OPENING $OUT/$name.log; /tmp/sheet $OUT/$name.mp4 $name; }
  say booted
  still() { xcrun simctl launch $U $B -page $1 -x $2; sleep 14; xcrun simctl io $U screenshot /tmp/s.png; xcrun simctl terminate $U $B; sips -s format jpeg -s formatOptions 70 -Z 2000 /tmp/s.png --out /tmp/s.jpg >/dev/null; echo "B64BEGIN page$1-$2"; base64 -b 76 -i /tmp/s.jpg; echo; echo "B64END"; }
  run() { D=$1; shift; say "== $*"; ( xcrun simctl launch --console-pty $U "$@" > /tmp/c.log 2>&1 & ); sleep $D; xcrun simctl io $U screenshot /tmp/s$N.png; xcrun simctl terminate $U $1; cat /tmp/c.log; sips -s format jpeg -Z 700 /tmp/s$N.png --out /tmp/s$N.jpg >/dev/null; echo "B64BEGIN shot-$N"; base64 -b 76 -i /tmp/s$N.jpg; echo; echo "B64END"; N=$((N+1)); sleep 3; }
  N=1
  run 22 check.uikit; run 14 check.uikit
  run 22 check.swiftui -old YES; run 14 check.swiftui -old YES; run 14 check.swiftui -AppOpening; run 14 check.swiftui -AppOpening
  xcrun simctl launch $U com.apple.mobilesafari; sleep 8; run 14 check.swiftui -AppOpening
  xcrun simctl spawn $U defaults write com.apple.Accessibility ReduceMotionEnabled -bool true; xcrun simctl shutdown $U; xcrun simctl boot $U; xcrun simctl bootstatus $U -b >/dev/null; sleep 10
  run 12 check.opening
  for x in notebook navon asufot oneBusAway pinkha; do ( xcrun simctl launch $U check.opening -AppOpening -live $x -slow YES & ); sleep 3; for k in 1 2 3 4; do xcrun simctl io $U screenshot /tmp/r$k.png; done; for k in 1 2 3 4; do sips -s format jpeg -Z 500 /tmp/r$k.png --out /tmp/r.jpg >/dev/null; echo "B64BEGIN reduced-$x-$k"; base64 -b 76 -i /tmp/r.jpg; echo; echo "B64END"; done; sleep 5; xcrun simctl terminate $U check.opening; done
}
