# Closed original Otzaria compiler cache retirement

Status: scoped retirement completed on Scaleway Mac2 at 2026-12-05 20:02:41 UTC. Root explicitly assigned these paths after the new original macOS host library was built and retained on Mac1. This frees capacity for the actual original application run; it changes no application source or acceptance result.

Only four paths were retired:

- `/Users/m1/builds/otz-integration-otzaria-native-82e3b3e5/source/Vendor/OtzariaSearchEngine/ios_bridge/target/debug`
- `/Users/m1/builds/otz-integration-otzaria-native-82e3b3e5/cargo`
- `/Users/m1/builds/otz-integration-otzaria-native-82e3b3e5/rustup`
- `/Users/m1/builds/otz-integration-release-82e3b3e5/source/Vendor/OtzariaSearchEngine/ios_bridge/target/debug`

Both debug trees were cleaned by original Cargo 1.100.1 `clean --profile dev --frozen --target-dir <exact-target>`. The two unused owned toolchain/registry clones were removed using the unchanged original canonical/pin/lease/process/open-file/ownership/no-follow inventory guards and symlink-safe removal. Exclusive original workspace locks were held. No source, root Git state, Cargo.lock, current root toolchain, iOS/release target output, original framework, archive or user data was removed.

## Real protection failure retained and bounded correction

The first clean returned Cargo 101 before deleting anything because the never-built COW clone lacked `target/CACHEDIR.TAG`. That stop remains in the raw evidence. Under root's explicit bounded instruction, every debug cache entry was compared with its genuine donor: 8,336 entries, 6,356 files, 2,120,590,162 logical file bytes, all file hashes and symlink targets equal. The only other target file, `.rustc_info.json`, was byte-identical. There was no foreign target entry.

Only after that proof was the donor's actual 177-byte `CACHEDIR.TAG` copied byte-exact using `/bin/cp -c`. SHA256 `6d9d1d216e0f83abc5e5662ca62c92b4f23009466b54fa27321a69acdb778bb2`; origin and all bytes are retained in the JSON. This completed the genuine cache metadata copy. No marker text was fabricated, Cargo/storage policy was changed, force option was used or native acceptance was manufactured. Original Cargo then cleaned both exact dev caches successfully.

## Retained evidence and actual space

The original 22-test executable was hardlinked outside the cache before cleanup and remains at `/Users/m1/builds/otz-integration-release-82e3b3e5/otzaria-native/retained-host-tests/otzaria_search_engine_ios-084cc18ef8eed52c` (40,660,648 bytes, SHA256 `3f389610ac0aa3a8b2adffbc9e7a29f4266598ad0dbf89ba7c3951f433dc4701`). Its original 22 PASS log SHA256 is `d7d5f6250c51bc17b285806cccdd47d7ac015a132a65d37394713559cb7082fe` and remains unchanged. The original source 18, clone source/capacity-failure receipts, non-debug target outputs, all original framework slices and tar were verified unchanged after retirement. The tar SHA `70f6c6d17018d70549d3bcb0b2024f14a0651de273129eafa6c0245cd2739ab5` is already encrypted/readback-verified in the existing archive.

Measured whole-volume free changed 17,086,660,608→18,630,537,216 bytes: +1,543,876,608 bytes during concurrent fleet work. Logical COW sizes are not claimed as physical space reclaimed. Root's original Cargo/rustup remain. Full-v40 Otzaria index extraction was not started and no native/application result was backfilled.

Raw packet: `Otzaria-closed-compiler-retirement-evidence.tar.gz`, 305,292 bytes, SHA256 `055b094601704b0998787dace72005fe8948817c31b3bbe7b93899fcda4161a9`,27 members. It includes both attempts, exact original commands, immutable guard hashes, full clone-identity manifest, original failure and all final receipts. `RESULT-ATTEMPT02.json` SHA256 is `d51c7af5f36f392249b94f17615a0bf92e25e67abe7c20cd625cf146d8ba139a`.
