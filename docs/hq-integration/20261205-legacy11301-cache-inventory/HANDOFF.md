# Legacy11301 cache inventory: retained, no deletion

Root withdrew further retirement after SDK reported 104,188,395,520 free bytes at 21:07 UTC. This inventory is complete read-only work. No legacy file, cache, pin, process, simulator, source or artifact was changed, and no bytes are claimed freed.

| Scoped path under /Users/m1/builds/otz-release-20261203 | Allocated bytes, duplicate inodes excluded | Result |
| --- | ---: | --- |
| source/Vendor/OtzariaSearchEngine/ios_bridge/target |2,962,198,528|Retained. Original tree/busy/pin guards pass; UID501; no symlinks; idle over 48h. |
| source/Vendor/ZayitSearchPort/Rust/target |1,190,309,888|Retained. Same original guards pass; idle over 48h. |
| source/build/SourcePackages |236,232,704|HOLD: original directory-symlink guard and less than 24h since latest change. |
| source/Pods |239,931,392|HOLD: original directory-symlink guard. Preserve historical Crashlytics uploader pending its unresolved symbol-upload diagnosis. |
| source/Vendor/SefariaMobile/Upstream/node_modules |764,731,392|Retained. Original tree/busy/pin guards pass; package-lock preserved. Parent node_modules paths are aliases, not independent space. |
| cargo/registry |295,190,528|Retained to keep the original locked crate sources/cache available. |
| cargo/git |4,915,200|HOLD: less than 24h since latest change. |
| rustup/toolchains |913,117,184|Retained original release-specific toolchain for reconstruction. |

Scoped lsof returned no open handles for all eight candidate roots; the original actual process/open-file/lease snapshot found no use or relevant lease, and no ownership pin. This assessment did not inspect active Hanlin workspaces. The original policy bytes remain 612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9.

The two Rust targets total 4,152,508,416 allocated bytes. This is not a promised free-space gain: APFS sharing and concurrent storage changes require a fresh before/after measurement if retirement is ever separately authorized. Original tree_info reports 1,830,912 more bytes for Otzaria because it counts two internal pairs of hardlinks twice; all those hardlink aliases were proven to remain entirely inside that one target.

## Reconstruction evidence retained

All 32 inspected Rust source/manifest/lock/build-script/provenance inputs match their saved Git blob IDs in the original tree.txt. The release source is an exported snapshot without its own .git; this inventory does not manufacture a Git worktree or a clean-status receipt. The actual retained Otzaria upstream checkout is clean at 265a14ea54f959a3e266d6e8acfa3a3b98101d68; its declared pin agrees. Zayit's saved original upstream pin is c53ea7b1a034c206f6c96c86188941c64b69ad2a.

Retained Cargo locks: Otzaria 2814bd2f77f565929baebd9a0ab2e6662d2bd96916cb3f3558fbd1e581ca532a; Zayit c33122307109c6d8db89eeb3043d8bb76eb61c8caa9b89655d334bc037709388. Original framework builders, upstream source, include files, Cargo home and rustup home remain. The original rust.log records rustc 1.100.1 (20ddd0171 2026-11-25). Original otz.log/zayit2.log retain successful three-target builds. No reconstruction build was repeated.

The 11301 Archive, IPA, dSYM and evidence remain outside the proposed targets. Existing verified encrypted archive receipts and custody checks were read, not replaced with a new restore claim. Original symbol-upload completion remains unproven. The previously held Intermediates path was not recursively inspected and its HOLD remains intact.

INVENTORY.json retains exact paths, sizes, UID/mtime, physical topology, source hashes and original guard observations. No current-source application, engine, signing or release acceptance is inferred from these legacy caches.
