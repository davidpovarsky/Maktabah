#!/usr/bin/env bash
# Run in a Swift Linux environment with SQLite and Zstd development headers.
set -eu
cd "$(dirname "$0")/../../../.."
f="$PWD/Tests/HQ/updates"
b="$f/.build"
mkdir -p "$b/modules"
if [[ ${1:-} != --prepared ]]; then
    python3 -B tools/hq-updates-extract-fixtures.py "$b/ProductionCatalog.swift"
    python3 -B "$f/storage/extract.py"
fi
if [[ ${1:-} == --prepare-only ]]; then exit 0; fi
cat > "$b/modules/module.modulemap" <<MAP
module SQLite3 [system] { header "${INCLUDE_DIR:-/usr/include}/sqlite3.h" export * }
module CZstd [system] { header "${INCLUDE_DIR:-/usr/include}/zstd.h" export * }
MAP
swiftc -j 1 -swift-version 6 -parse-as-library -I "$b/modules" -module-cache-path "$b/cache" \
    Source/ChavrusaText/BookUpdates/MaayanotBookUpdateSafety.swift \
    Source/Core/Database/ArchiveDatabaseTools.swift Source/Features/Library/Database/ArchiveWriteCoordinator.swift \
    "$b"/{Engine,ProductionBackendID}.swift "$f"/ProductionShims.swift "$f"/storage/*.swift \
    -Xlinker -l:libsqlite3.so.0 -Xlinker -l:libzstd.so.1 -o "$b/storage"
TMPDIR="$b" "$b/storage"
