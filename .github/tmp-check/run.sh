set -muo pipefail
say() { echo "[$(date +%T)] $*"; }
. .github/tmp-check/xcode.sh
OUT=$PWD/out; mkdir -p $OUT; A=/tmp/Opening.app; mkdir -p $A; ARCH=$(uname -m)
xcrun swiftc -sdk $SDK -target $ARCH-apple-ios${MAJOR}.0-simulator -swift-version 6 -parse-as-library -o $A/Opening .github/tmp-check/app/App.swift Source/ChavrusaText/Support/MaayanotOpening.swift 2>&1 | grep -E 'error|warning' ; ls $A/Opening || exit 1
cp .github/tmp-check/app/Info.plist $A/
xcrun ibtool --compile $A/LaunchScreen.storyboardc --sdk $SDK --target-device iphone --target-device ipad --minimum-deployment-target ${MAJOR}.0 Source/UI/iOS/Views/LaunchScreen.storyboard
swiftc_mac() { SDKROOT=$(xcrun --sdk macosx --show-sdk-path) xcrun swiftc -swift-version 5 -o /tmp/sheet .github/tmp-check/sheet.swift; }; swiftc_mac 2>&1 | grep error; ls /tmp/sheet
codesign -s - -f $A
xcrun simctl list runtimes; RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["identifier"]][-1])')
types=$(xcrun simctl list devicetypes)
ipad=$(echo "$types" | grep -oE 'com.apple.CoreSimulator.SimDeviceType.iPad-Pro-11[^)]*' | tail -1); phone=$(echo "$types" | grep -oE 'com.apple.CoreSimulator.SimDeviceType.iPhone-17$|com.apple.CoreSimulator.SimDeviceType.iPhone-17[^-e)]*' | head -1)
B=check.opening
case $DEV in ipad) set -- ipad $ipad;; *) set -- phone $phone;; esac; n=$1; say "$n $2 $RT"; {
  U=$(xcrun simctl create $n $2 $RT); xcrun simctl boot $U; xcrun simctl bootstatus $U -b >/dev/null; xcrun simctl install $U $A
  xcrun simctl spawn $U defaults write com.apple.keyboard.preferences x 1; sleep 20
  xcrun simctl launch $U $B >/dev/null; sleep 8; xcrun simctl terminate $U $B; sleep 2
  shot() { name=$n-$1; shift
    xcrun simctl io $U recordVideo --codec h264 -f $OUT/$name.mp4 & R=$!; sleep 4
    ( xcrun simctl launch --console-pty $U $B "$@" > $OUT/$name.log 2>&1 & ) ; sleep 9; kill -INT $R; for i in 1 2 3 4 5 6 7 8 9 10; do kill -0 $R 2>/dev/null || break; sleep 1; done; kill -9 $R 2>/dev/null; xcrun simctl terminate $U $B; sleep 2; say "== $name"; grep OPENING $OUT/$name.log; /tmp/sheet $OUT/$name.mp4 $name; }
  say booted
  shot fast -MaayanotOpening -block 150 -async 100
  shot blocked -MaayanotOpening -block 900 -async 300
  shot slow -MaayanotOpening -block 400 -async 2500
  shot direct -MaayanotOpening -direct YES -block 300 -async 300
  xcrun simctl spawn $U launchctl setenv X 1
  xcrun simctl spawn $U defaults write com.apple.Accessibility ReduceMotionEnabled -bool true
  shot reduced -MaayanotOpening -block 300 -async 300
}
