#!/usr/bin/env bash
# Builds the release folder on a build machine. Nothing is compiled or downloaded on the server except pinned images.
# Usage: release.sh <new folder>      Needs git, Node, pnpm and pip.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
meetings=$(cd "$here/../.." && pwd)
out=${1:?New folder required}
test ! -e "$out"
test -z "$(git -C "$meetings" status --porcelain -- .)" || { echo "Commit first: the release names its commit"; exit 1; }
mkdir -p "$out/app/guard/node_modules/@bufbuild"
out=$(cd "$out" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cd "$meetings"
test -e upstream/livekit-meet/LICENSE || git submodule update --init --depth 1 upstream/livekit-meet
# The build scripts call plain "pnpm", which a build machine may not have.
printf '#!/bin/sh\nexec npx --yes pnpm@10.18.2 "$@"\n' > "$work/pnpm"
chmod +x "$work/pnpm"
export PATH="$work:$PATH"
npx --yes pnpm@10.18.2 install --frozen-lockfile
NEXT_PUBLIC_MEETINGS_CLIENT=pnm NEXT_TELEMETRY_DISABLED=1 npx --yes pnpm@10.18.2 build
cp -r apps/meetings/.next/standalone "$out/app/web"
cp -r apps/meetings/.next/static "$out/app/web/apps/meetings/.next/static"
cp -r apps/meetings/public "$out/app/web/apps/meetings/public"
mkdir -p "$out/app/web/apps/meetings/.next/cache"  # the only place Next writes to

PNM_SECURITY_OVERLAY=1 bash adapters/pnm/build.sh "$work/client"
cp -r "$work/client/dist" "$out/app/pnm"
node deploy/pnm/pnm-upload-policy-check.cjs "$work/client"
node deploy/pnm/pnm-storage-check.cjs "$work/client"
cp deploy/pnm/pnm-upload-policy.cjs "$out/app/guard/"
cp -rL "$work/client/node_modules/@bufbuild/protobuf" "$out/app/guard/node_modules/@bufbuild/"
cp -rL "$work/client/node_modules/plugnmeet-protocol-js" "$out/app/guard/node_modules/"
echo '{"private":true}' > "$out/app/guard/package.json"

mkdir -p "$out/app/server" "$out/app/adapters/pnm"
cp server/*.py "$out/app/server/"
cp adapters/pnm/staging.nginx.conf "$out/app/adapters/pnm/"
python3 -m pip install --quiet --target "$out/app/python" --only-binary :all: --python-version 3.13 \
  --platform manylinux2014_x86_64 --platform manylinux_2_28_x86_64 --platform manylinux_2_34_x86_64 -r "$here/requirements.txt"
curl -fsSL -o "$out/app/install.sql" \
  https://raw.githubusercontent.com/mynaparrot/plugnmeet-server/f84dd8b0144c64543ed0735daf19b6b6ec10c9a8/sql_dump/install.sql

cp "$here"/{compose.yaml,nginx.conf,turn-tls.conf,converter.py,configure.py,keep.py,meetings,install-certificate,README.md} "$out/"
chmod 755 "$out/converter.py" "$out/meetings" "$out/install-certificate"
git rev-parse HEAD > "$out/VERSION"
chmod -R go+rX "$out"
cd "$out"
find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS
echo "Release $(cut -c1-9 VERSION) is ready in $out"
