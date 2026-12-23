#!/bin/bash
# TRIAL ONLY. Runs the journey on two simulators created here, samples the app's sockets, removes the simulators.
D=/Users/m1/builds/maayanot-anytype-trial-20261223; export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; mkdir -p $D/out2
XR=$(ls $D/Derived/Build/Products/*.xctestrun | head -1); RT=com.apple.CoreSimulator.SimRuntime.iOS-27-0
for k in ipad iphone; do
  [ $k = ipad ] && T=com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-12GB || T=$(xcrun simctl list devicetypes | grep -E "iPhone 1[678] Pro \(" | tail -1 | sed -E 's/.*\((com[^)]*)\)/\1/')
  U=$(xcrun simctl create "AnytypeTrial-1223-$k" $T $RT) || { echo "$k create failed"; continue; }
  echo $U >> $D/my-sims.txt; xcrun simctl boot $U; xcrun simctl bootstatus $U > /dev/null
  rm -rf $D/out2/$k.xcresult
  # -c matches the trial host's process name only; -r 1 lists its internet sockets every second
  lsof -nP -a -i -c AnytypeTrial -r "1m== %T" > $D/out2/$k-sockets.raw 2>/dev/null & L=$!
  xcodebuild test-without-building -xctestrun $XR -destination "id=$U" -resultBundlePath $D/out2/$k.xcresult > $D/out2/$k-test.log 2>&1; echo "$k test exit $?"
  kill $L
  C=$(xcrun simctl get_app_container $U com.davidpovarsky.chavrusatext data 2>/dev/null); cp "$C/Documents/trial.log" $D/out2/$k-trial.log; du -sm "$C" | cut -f1 | sed 's/^/data MB /' >> $D/out2/$k-trial.log
  xcrun simctl spawn $U log show --last 15m --predicate 'process == "AnytypeTrial" AND (messageType == fault OR messageType == error)' --style compact 2>/dev/null | cut -c1-260 | tail -60 > $D/out2/$k-errors.txt
  xcrun xcresulttool export attachments --path $D/out2/$k.xcresult --output-path $D/out2/$k-shots > /dev/null 2>&1
  xcrun simctl shutdown $U; xcrun simctl delete $U
done; echo "run done"
