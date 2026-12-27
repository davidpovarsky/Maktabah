set -o pipefail
A=$1; SC=AI_HLY; [ $A = miniapps ] && { A=navon; SC=HanlinMiniApps; }; T=$PWD/.github/tmp-check
X=$(ls -d /Applications/Xcode_27*.app | grep -E '/Xcode_27([._][0-9]+)*\.app$' | sort -V | tail -1); [ -n "$X" ] || X=$(ls -d /Applications/Xcode_26*.app | sort -V | tail -1); ls -d /Applications/Xcode*; export DEVELOPER_DIR="$X/Contents/Developer"; xcodebuild -version
case $A in cherri) R=cherri;; pureline) R=htrail;; onebusaway) R=onebusaway-ios;; niv) R=iikb;; machberet) R=notebook-hebrew;; navon) R=hanlin-ai;; esac
W=$RUNNER_TEMP/app; BR=claude/$A-opening-20261225; [ $A = navon ] && BR=claude/navon-opening-next-20261227; git clone -q --depth 1 -b $BR https://github.com/davidpovarsky/$R.git $W && cd $W && git log -1 --format='BUILDING %H %s' || exit 1
export GITHUB_WORKSPACE=$W; L=$RUNNER_TEMP/build.log
prep() { echo "[$(date +%T)] $*"; "$@" > $RUNNER_TEMP/step.log 2>&1 || { echo "STEP FAILED: $*"; tail -40 $RUNNER_TEMP/step.log; return 1; }; }
xb() { xcodebuild "$@" -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath $RUNNER_TEMP/dd -skipPackagePluginValidation -skipMacroValidation ONLY_ACTIVE_ARCH=YES ARCHS=$(uname -m) CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO -IDEBuildingContinueBuildingAfterErrors=YES build > $L 2>&1; }
command -v xcodegen >/dev/null || brew install -q xcodegen >/dev/null 2>&1
case $A in
pureline) unset GITHUB_REPOSITORY # as in a local build: the release of the pinned repository
  prep git submodule update --init --recursive --depth 1; V=1.26.5; prep go install golang.org/dl/go$V@latest; prep $(go env GOPATH)/bin/go$V download; mkdir -p $HOME/toolchains; ln -s $HOME/sdk/go$V $HOME/toolchains/go$V
  command -v python3.11 >/dev/null || brew install -q python@3.11 >/dev/null 2>&1; python3.11 -m venv $RUNNER_TEMP/venv; export PATH=$RUNNER_TEMP/venv/bin:$PATH
  prep bash scripts/prepare_image_filter_models.sh; cd iosapp; prep xcodegen generate; ls; xb -project $(ls -d *.xcodeproj | head -1) -scheme HTTrailiOS PURELINE_SVG_SOURCE_PACKAGES_DIR=$RUNNER_TEMP/dd/SourcePackages;;
cherri) prep python3 ios/scripts/build_documentation_index.py --docs $RUNNER_TEMP/docs --fetch; mkdir -p ios/.build; cp $RUNNER_TEMP/step.log ios/.build/documentation-receipt.json
  export CHERRI_NATIVE_PRESENTATION_PYTHON=$(python3 -I -B -c 'import sys; print(sys.executable)')
  ( cd ios/WebPreview && prep npm install --no-audit --no-fund && prep npm run build )
  prep python3 -I -B ios/scripts/build_native_shortcut_presentation.py prepare; prep bash ios/scripts/build_cherri_core.sh; cd ios; prep xcodegen generate
  prep xcodebuild -project Cherri.xcodeproj -scheme Cherri -resolvePackageDependencies -clonedSourcePackagesDirPath .build/SourcePackages
  mkdir -p .build; prep python3 scripts/prepare_editor_dependency.py --receipt .build/e.json; prep python3 scripts/prepare_shortcuts_dependency.py --receipt .build/s.json
  xb -project Cherri.xcodeproj -scheme Cherri -clonedSourcePackagesDirPath .build/SourcePackages -disableAutomaticPackageResolution;;
onebusaway) prep scripts/generate_project OneBusAway --no-watch; xb -project OBAKit.xcodeproj -scheme App;;
niv) prep xcodegen generate; xb -project iikb.xcodeproj -scheme iikb;;
machberet) prep python3 -B Tools/Hanlin/prepare-app.py; xb -project Notebook.xcodeproj -scheme Notebook;;
navon) printf 'HANLIN_API_KEY =\nHANLIN_OPEN_API_KEY =\nSWIFT_ENABLE_EXPLICIT_MODULES = NO\n' > Config.xcconfig
  prep node Scripts/MiniApps/resolve-upstreams.mjs --apply --cache=$RUNNER_TEMP/up
  prep node Scripts/MiniApps/install-tooling.mjs --engine=nativescript --ignore-scripts; prep npm run prepare:ios-dependencies --prefix Scripts/NativeScript; prep node Scripts/NativeScript/prepare-fixture.mjs
  prep node Scripts/MiniApps/install-tooling.mjs --engine=expo; prep node Scripts/Expo/prepare-ios-dependencies.mjs; prep node Scripts/Expo/prepare-types.mjs; prep node Scripts/Expo/build-probe.mjs
  prep bash Scripts/Runtime/prepare-runtime-core.sh; prep npm ci --ignore-scripts --no-audit --no-fund --prefix Scripts/ScriptingCompiler
  prep npm ci --ignore-scripts --no-audit --no-fund --prefix AI_HLY/Downstream/RuntimeCore/Node/Host; prep npm run test:production --prefix Scripts/ScriptingCompiler; rm -rf AI_HLY/Downstream/RuntimeCore/Node/Host/node_modules
  prep bash Scripts/Runtime/prepare-runtime-host.sh; cp build/runtime-host/RuntimeHostResources.zip AI_HLY/RuntimeHostResources.zip
  xcodebuild -list -project AI_HLY.xcodeproj | tail -20; xb -project AI_HLY.xcodeproj -scheme $SC;;
esac
s=$?; echo "[$(date +%T)] RESULT $A exit $s"; grep -E '\*\* BUILD' $L
grep -E 'error:|fatal error|Undefined symbol|ld: ' $L | sort -u | cut -c1-300 | head -50
echo "OPENING FILES"; grep -E 'AppOpening' $L | grep -E 'warning:|error:' | sort -u | cut -c1-260 | head; grep -cE 'AppOpening' $L
[ $s = 0 ] || tail -25 $L | cut -c1-300
P=$(find $RUNNER_TEMP/dd/Build/Products -maxdepth 2 -name '*.app' | head -3); echo "$P"
[ $s = 0 ] && for p in $P; do plutil -p $p/Info.plist | grep -A4 'UILaunch\|UISceneDelegate\|UISceneConfigurationName'; done
exit $s
