# Original Expo ownership across three SDK variants

The original input adapter keyed normalized framework comparison proof by
framework and platform only. Debug Simulator and Release Simulator therefore
collided even when they had separate genuine SDK admissions. The original
static Asset lookup correctly requires each admission's exact path and hash,
so accepting only one Simulator admission cannot satisfy the complete route.

The reviewed change adds the actual SDK configuration, admission path and
admission SHA256 to each framework comparison key. Duplicate
configuration/platform admissions are still refused. Debug Simulator, Release
Simulator and Release Device are the only supported variants. The proof is
still bound to the exact normalized and SDK framework paths and complete
file/symlink inventories.

The original SDK admit/require_unchanged calls, current source/catalog
verification, all nine framework checks per admission, actual static Asset
symbol extraction, exact admission lookup, and original JSI helper custody are
unchanged. Fifteen existing functions are byte-identical. Only prepare/verify
key plumbing and two pure key helpers were added. New output remains
restricted to a fresh owned .build directory; historical receipts are retained.

## Validation

Seven source-contract controls passed. They execute the actual changed
production expressions and blocks, with genuine committed Debug360b and
Deviceaa36 descriptor bytes. The platform-only baseline actually rejects the
three-variant case; the new guard accepts distinct variants. Wrong admission
path/hash, configuration, platform, framework, missing/duplicate proofs,
duplicate variants, owner paths and inventory changes are rejected.

The Release Simulator descriptor was still genuinely absent. Its control
identity is explicitly synthetic and unqualified. These are contract-level
tests with unit metadata, not SDK admission, native inventory, symbol, Pods or
application acceptance. No native build or already accepted suite was replayed.
The complete real three-variant admission remains a mandatory downstream step.

Source author: rn_expo_producer. Independent source review was completed by
product_native_backlog before root/RN transferred exclusive test/evidence/
publication ownership so the original author could resolve SDK postbuild.

REVIEW.json binds the exact diff, raw control outputs and limitations.
Candidate module SHA256:
facd8ff4aed33bfbb70f43d3e4dc624e6b08a9d2b81a2344ef8c1523c2f9aaf3.
Base e744 includes the original sparse JSI custody fix, which is preserved.
