#!/usr/bin/env bash
# Check search package manifests with the app's own Swift validators (macOS).
# Arguments are passed to Vendor/OtzariaSearchEngine/Tests/PublishedArtifactPolicy/main.swift.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK:?}"' EXIT

# Everything before the storage layer: the manifest model and its validator.
MARKER='struct ZayitPreparedCorpusIndex'
grep -q "^$MARKER" "$ROOT/Source/ZayitSearch/ZayitSearchDistribution.swift"
sed "/^$MARKER/,\$d" "$ROOT/Source/ZayitSearch/ZayitSearchDistribution.swift" > "$WORK/ZayitValidation.swift"

SOURCES="$ROOT/Source/Otzaria"
xcrun swiftc \
  "$SOURCES/DataProfiles/OtzariaDataProfile.swift" \
  "$SOURCES/DataProfiles/OtzariaDataProfileRegistry.swift" \
  "$SOURCES/Bootstrap/OtzariaDatabaseDownloadModels.swift" \
  "$SOURCES/Search/OtzariaSearchMode.swift" \
  "$SOURCES/Search/OtzariaSearchModels.swift" \
  "$SOURCES/Search/OtzariaIndexFileLogger.swift" \
  "$SOURCES/Search/Distribution/OtzariaSearchArtifactManifest.swift" \
  "$SOURCES/Search/Distribution/OtzariaSearchArtifactPolicy.swift" \
  "$SOURCES/Search/Distribution/OtzariaSearchArtifactReleaseClient.swift" \
  "$WORK/ZayitValidation.swift" \
  "$ROOT/Vendor/OtzariaSearchEngine/Tests/PublishedArtifactPolicy/main.swift" \
  -o "$WORK/check"
"$WORK/check" "$@"
