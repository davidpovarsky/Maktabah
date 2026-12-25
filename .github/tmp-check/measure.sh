set -uo pipefail
. .github/tmp-check/xcode.sh
P=Source/ChavrusaText/Dependencies/CommandPalette
(cd $P && swift test 2>&1 | tail -15)
BASE=$(git merge-base HEAD origin/codex/build17-followups-20261225)
git worktree add -q /tmp/base $BASE
for v in base new; do
  D=$PWD; [ $v = base ] && D=/tmp/base
  mkdir -p /tmp/m-$v
  find $D/$P/Sources -name '*.swift' > /tmp/$v.l
  cp .github/tmp-check/measure.swift /tmp/m-$v/main.swift
  xcrun swiftc -O -swift-version 5 @/tmp/$v.l /tmp/m-$v/main.swift -o /tmp/m-$v/run 2>&1 | grep error:
  echo "== $v"; /tmp/m-$v/run
done
