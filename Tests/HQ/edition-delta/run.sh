set -euo pipefail
cd "$(dirname "$0")/../../.."
out=$(mktemp -d)
trap 'rm -f "$out/Host.swift" "$out/check" "$out/PrivateEditionAdmissions.json"; rmdir "$out"' EXIT
file=Source/LibraryBackend/BackendComposition.swift
{
    echo 'import Foundation'
    sed -n '/^import CryptoKit$/,/^private struct EditionLiteralSearch/{ /^private struct EditionLiteralSearch/!p; }' "$file"
    sed -n '/^struct EditionDelta:/,$ { /^#endif/!p; }' "$file"
} > "$out/Host.swift"
swiftc -swift-version 6 "$@" "$out/Host.swift" Tests/HQ/edition-delta/*.swift -o "$out/check"
touch "$out/PrivateEditionAdmissions.json"
"$out/check"
