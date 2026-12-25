set -uo pipefail
. .github/tmp-check/xcode.sh
BASE=$(git merge-base HEAD origin/codex/build17-followups-20261225)
T="$(uname -m)-apple-ios${MAJOR}.0-simulator"; M=/tmp/mods; mkdir -p $M
F="-sdk $SDK -target $T -swift-version 6 -I $M -module-cache-path /tmp/mc -plugin-path $DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins -plugin-path $DEVELOPER_DIR/Platforms/iPhoneSimulator.platform/Developer/usr/lib/swift/host/plugins"
emit() { n=$1; shift; find "$@" -name '*.swift' > /tmp/$n.l; echo 'import Foundation
extension Bundle { static var module: Bundle { .main } }' > /tmp/$n-b.swift
  xcrun swiftc -emit-module -parse-as-library $F -module-name $n -emit-module-path $M/$n.swiftmodule /tmp/$n-b.swift @/tmp/$n.l > /tmp/$n.out 2>&1; echo "module $n $? $(ls $M/$n.swiftmodule 2>/dev/null)"; grep -m3 'error:' /tmp/$n.out; }
emit OtzariaActionCore Source/Otzaria/Actions/Sources
emit OtzariaUIRouting Source/Otzaria/UIRouting/Sources
emit ChavrusaUIRoutingHost Source/ChavrusaText/UIRoutingHost/Sources
emit MaktabahBackgroundCore Source/ChavrusaText/SystemIntegration/Background/Core
emit CommandPalette Source/ChavrusaText/Dependencies/CommandPalette/Sources
SYS=" Foundation SwiftUI UIKit OSLog Observation Synchronization Combine CryptoKit AppKit Cocoa UniformTypeIdentifiers AppIntents CloudKit Darwin CoreGraphics Dispatch CoreSpotlight FoundationNetworking Glibc Network ObjectiveC CoreText Accessibility os WidgetKit Security SQLite3 notify "
echo > /tmp/empty.swift
for m in $(xargs grep -hoE '^ *(@[a-zA-Z]+(\([a-z]+\))? )*(public |internal )?import (struct |class |enum |func )?[A-Za-z_0-9]+' < .github/tmp-check/files.txt 2>/dev/null | awk '{print $NF}' | sort -u); do
  case "$SYS" in *" $m "*) continue;; esac
  [ -e $M/$m.swiftmodule ] || xcrun swiftc -emit-module $F -module-name $m -emit-module-path $M/$m.swiftmodule /tmp/empty.swift
done
mkdir -p /tmp/sym; for x in $(find Source -name '*.xcstrings'); do xcrun xcstringstool generate-symbols --output-directory /tmp/sym --language swift "$x" 2>&1 | tail -2; done; ls /tmp/sym
grep -rhoE '\.ios[A-Z][A-Za-z]*' Source --include=*.swift | sort | uniq -c | sort -rn | head -5
echo 'import SwiftUI
import UIKit
extension ShapeStyle where Self == Color { static var iosTint: Color { .blue } }
extension ColorResource { static let iosTint = ColorResource(name: "iosTint", bundle: .main) }' > /tmp/sym/Colours.swift
CH=$(git diff --name-only $BASE HEAD -- Source | grep -v Dependencies/)
check() { # name dir
  ( cd $2; P=""; for f in $CH; do P="$P -primary-file $f"; done
    grep -vxFf <(echo "$CH") .github/tmp-check/files.txt | sed "s/.*/\"&\"/" > /tmp/$1.l
    ls /tmp/sym/*.swift >> /tmp/$1.l
    xcrun swiftc -frontend -typecheck $P @/tmp/$1.l $F -module-name Maktabah -parse-as-library -D DEBUG \
      -enable-upcoming-feature MemberImportVisibility -enable-upcoming-feature InferIsolatedConformances -enable-upcoming-feature NonisolatedNonsendingByDefault -enable-upcoming-feature DisableOutwardActorInference -enable-upcoming-feature GlobalActorIsolatedTypesUsability -enable-upcoming-feature InferSendableFromCaptures \
      -cxx-interoperability-mode=default > /tmp/$1.out 2>&1; echo "$1 exit $?"
    grep -E 'error:|warning:' /tmp/$1.out | sed "s#^$2/##" > /tmp/$1.e
    echo "all errors: $(grep -c error: /tmp/$1.e)"
    for f in $CH; do echo "  $f: $(grep "^$f" /tmp/$1.e | grep -c error:)"; done ) }
git worktree add -q /tmp/base $BASE; mkdir -p /tmp/base/.github/tmp-check; cp .github/tmp-check/files.txt /tmp/base/.github/tmp-check/
check new $PWD & check base /tmp/base & wait
norm() { grep -E "$(echo $CH | tr ' ' '|')" $1 | sed -E 's/:[0-9]+:[0-9]+:/:/' | sort | uniq -c; }
echo "=== DIFF base/new in changed files"; diff <(norm /tmp/base.e) <(norm /tmp/new.e)
echo "=== all remaining errors in changed files (new)"; grep -E "$(echo $CH | tr ' ' '|')" /tmp/new.e | grep error: | grep -v "Scene3D\|Board" | head -60
echo "=== tail"; tail -5 /tmp/new.out
