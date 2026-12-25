ls -d /Applications/Xcode*.app
X=$(ls -d /Applications/Xcode_27*.app 2>/dev/null | sort -V | tail -1); [ -n "$X" ] || X=$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1)
export DEVELOPER_DIR="$X/Contents/Developer"
xcodebuild -version; SDK=$(xcrun --sdk iphonesimulator --show-sdk-path); VER=$(xcrun --sdk iphonesimulator --show-sdk-version); MAJOR=${VER%%.*}
echo "SDK $VER"
