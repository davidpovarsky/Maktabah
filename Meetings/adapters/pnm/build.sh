#!/usr/bin/env bash
set -euo pipefail
adapter=$(cd "$(dirname "$0")" && pwd)
target=${1:?New empty checkout path required}
test ! -e "$target"
git clone --depth=1 --branch v2.5.6 https://github.com/mynaparrot/plugNmeet-client "$target"
cd "$target"
test "$(git rev-parse HEAD)" = 3f56d49936eebe2a49605878000cdb480c028f96
echo "613ca60eea8d0a3e557fcc261abb11d0a1a8e0040a2406b6ce98d8a2b878baaf  pnpm-lock.yaml" | sha256sum -c -
if [[ "${PNM_SECURITY_OVERLAY:-0}" = 1 ]]; then
  git apply --check "$adapter/security.patch"
  git apply "$adapter/security.patch"
fi
git apply --check "$adapter/transport.patch"
git apply "$adapter/transport.patch"
python3 "$adapter/prepare.py"
git diff --exit-code -- '*.tsx' '*.css' '*.html'
npx --yes pnpm@10.30.3 install --ignore-scripts --frozen-lockfile
node_modules/.bin/tsc --noEmit
node_modules/.bin/oxlint --config=./.oxlintrc.json src
node --test "$adapter/test.mjs"
npx --yes pnpm@10.30.3 run build
cp "$adapter/config.js" dist/assets/config.js
mkdir -p dist/assets/itorah
cp "$adapter/logo-light.svg" "$adapter/logo-dark.svg" dist/assets/itorah/
cp LICENSE dist/LICENSE
# The original sound is tagged as a ringtone from another product.
cp "$adapter/notification.mp3" dist/assets/audio/
node "$adapter/../../scripts/third-party-notices.mjs" . dist/assets/licenses.txt
