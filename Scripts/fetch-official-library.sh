#!/usr/bin/env bash
# Download, authenticate and expand one official SeforimLibrary database.
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "usage: $0 RELEASE_TAG DATABASE_DIRECTORY LOG_DIRECTORY" >&2
  exit 64
fi
TAG="$1"
DATABASE_DIRECTORY="$2"
LOGS="$3"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

mkdir -p "$DATABASE_DIRECTORY" "$LOGS"
gh api "repos/Otzaria/SeforimLibrary/releases/tags/$TAG" > "$LOGS/source-release.json"
python3 "$ROOT/Scripts/resolve-official-library-asset.py" \
  --release-json "$LOGS/source-release.json" \
  --download-dir "$DATABASE_DIRECTORY" --format shell > "$LOGS/source-asset.env"
# shellcheck disable=SC1091
source "$LOGS/source-asset.env"
test "$RELEASE_TAG" = "$TAG"
zstd -d --long=31 --no-progress --rm -f "$DATABASE_DIRECTORY/$ASSET_NAME" -o "$DATABASE_DIRECTORY/seforim.db"
{
  echo "DATABASE_BYTES=$(stat -c %s "$DATABASE_DIRECTORY/seforim.db")"
  echo "DATABASE_SHA256=$(sha256sum "$DATABASE_DIRECTORY/seforim.db" | cut -d' ' -f1)"
} >> "$LOGS/source-asset.env"
cat "$LOGS/source-asset.env"
