# Sefaria installation cancellation — next-wave handoff

## State

Product leaf `f6325a7b7e452c483a6a49324046a3a728bca1f0`, direct parent `c8142aea70ef9fe69a4230d97fb7cd7c2c9f8f58`. One product file: `Source/Sefaria/Downloads/SefariaPackageManager.swift` (+20/-3). The root native candidate and prepared consumer are unchanged.

**ACCEPTED COMPONENT REPAIR — separate next-wave branch.** Candidate `candidate02` executed all 14 controls / 114 assertions successfully on 7 December 2026 at 15:48:02 UTC. The same controls on the baseline yielded 5 PASS / 9 FAIL. Independent Reader source/evidence review is CLEAR, recorded as Asana comment `1221243241169342` on task `1220539630830553` at 15:51:36.978 UTC. This is installation cancellation/data-preservation acceptance; the broad task remains open.

## Provenance

The live original upstream `bismillah-100/Maktabah` main/HEAD was checked at `4203de5fd77beb119e5826e039be1a61325f7be0`. It has no `Source/Sefaria` tree. The manager is a downstream-owned file introduced by `158cd775c7c40b883a90da05877d42722544a05c`; this repair keeps its original provider contracts and changes only its existing lifecycle boundary. The historical merge-base query could not resolve a missing old Git parent `eac633bc469859573fdaaf7029d0a6ae68c21817`; no upstream synchronization or reconstructed ancestry is claimed. Root confirmed exclusive file ownership before the isolated branch was created.

## Demonstrated defect

The registered Sefaria offline provider serves `OfflineLibraryManagementViewModel` package/update calls and the original bulk-download work calls. All three entry points await their existing unstructured Task without forwarding caller cancellation. Package and work installation then await `updates.snapshot` and publish the downloaded archive plus installed-state record without a final cancellation check.

On the exact baseline, all three pre-cancelled callers and all three callers cancelled during the real loopback HTTP request completed successfully and changed committed data. For package and work installation, cancellation of the actual active child was independently observed while the original update actor was suspended after the HTTP response had been decoded; both operations still published after that actor resumed. The cancelled-owner/successor control also failed because the old operation committed.

## Repair and boundaries

Each original entry point checks cancellation before starting work and forwards subsequent caller cancellation to its existing Task through `withTaskCancellationHandler`. Existing `activeInstall` exclusion and the defer which clears the slot remain unchanged. Package and work installation check cancellation immediately after their last snapshot await. There is no new suspension, cancellation check or error translation between archive publication and state persistence. Cancellation after a completed publication preserves the committed result. No provider, schema, ZIP validator, storage policy, SDK, UI or alternate engine is introduced.

The full-file inverse restores the baseline exactly. Manager SHA256: baseline `4a38e9a674add3e9f56735cbe6d8477a801246a4fcf3faa22276ff7f0b0f74e5`; candidate `dc4639eb97820030e4d3ddb6779e0c8394bd2397c8c6432105f103e8520e92f6`.

## Actual baseline evidence

`baseline02`: compile PASS, runtime EXECUTED, 14 controls / 114 assertions, 5 PASS and 9 FAIL. All three normal original operations and both cancellation-after-publication controls passed. All three raw compiler logs are empty, with exit code zero. Installer and controls use Swift 6 strict concurrency with warnings as errors; the unmodified ZIPFoundation package uses its declared Swift 5 mode.

RESULT SHA256 `a6ddb94d544f73973edb34c02c4a0d994ab2744b4a39b328b78aa1fc39286c67`. SOURCE-BINDINGS `744c0e58febc8816398e61881a79dd9c1779c64d002af52559067a487ae1879b`. COMPILED-INPUTS `9e4ca978a61a618abf00952a48c81726da973d497ca44420ce1eec3739753d7b`. Actual original lease `94ddefd3acfb23a7bd459c5d` finished with reserve zero and no child.

`baseline01` and `candidate01` are admission refusals before any native work, caused by independently owned GSD xcodebuild processes. They are preserved, receive no test credit and do not justify changing the resource guard.

## Candidate, review and encrypted custody

Candidate RESULT SHA256 `6ba076f8906b3aca0e3435b7a10690023f2259cf5ed9a4254f71b1aa062db97b`; SOURCE-BINDINGS `eb40605d6ce8c1e8ba048fe1428577b8e99d46f4323a976fb00805786c3e0c18`; COMPILED-INPUTS `8d29097480176ec5ebf25902d7389b47a7811cad593eb3b638f6b8d3eecc2a14`. The same five harness files were used byte-for-byte. Only the complete manager source differs among the twelve compiled input files. All three candidate compiler logs are empty. Runtime elapsed 20.812 seconds; original lease `cb9a9366433c5b1cc7d04db3` is finished with reserve zero and no child.

| Control family | Baseline | Candidate |
|---|---:|---:|
| Normal package, work and update operations | 3 PASS | 3 PASS |
| Already-cancelled caller, all three entry points | 3 FAIL | 3 PASS |
| Caller cancelled during HTTP, all three entry points | 3 FAIL | 3 PASS |
| Actual child cancelled before final snapshot return, package and work | 2 FAIL | 2 PASS |
| Cancelled old owner, then successful successor and rejection of a concurrent replacement | 1 FAIL | 1 PASS |
| Cancellation after completed publication, package and work | 2 PASS | 2 PASS |
| **Total** | **5 PASS / 9 FAIL** | **14 PASS / 0 FAIL** |

The independent reviewer read the complete manager and update/bundle/HTTP sources, all five harness files, all 44 source bindings and 12 compiled inputs in each run, every command log and all 28 Swift case receipts. Hash mismatches: zero. The reviewer ran no tests and wrote no source. The actual Asana discussion is the review record; there is no invented standalone reviewer receipt.

`waiting-work` and the cancelled old operation in `successor-work` return the original `URLError.cancelled`. Other cancellation cases return `CancellationError`. Both outcomes preserve committed data in the controls. This leaf does not change provider error semantics or qualify the UI caller's presentation of a URL cancellation. That precise caller behavior remains a separately assigned next-wave audit.

The closed PAX archive is `sefaria-install-cancellation-f6325a7b-acceptance.tar.gz`: **1,518,748 bytes**, SHA256 `8e513f37b1e515016f8c2afe29adf093c8e2fc783fffb5a81e3139fdf2665617`. It contains **842 entries / 550 files / 5,700,915 uncompressed file bytes**. The source manifest is `MEMBERS.json`, SHA256 `c940bb7ac75b9bfb081c254ef8f641e1dd8ac3c112c9c17b90d64cce7ebd22f6`. Native executables, dylibs and Swift module products are included; only regenerable module caches are excluded. Nothing was deleted.

Encrypted destination:

`dev_archive_crypt:evidence/Maktabah-Otzaria/conv-9227dcfc3ed74da0baa2c7a3511287d1/core-storage/sefaria-install-cancellation-f6325a7b-acceptance.tar.gz`

The original `archive-object.py` helper reported VERIFIED_OFFLOAD_OK after remote SHA256 readback, then VERIFIED_RESTORE_OK to a new local destination. At 15:56:48 UTC, a separate extraction verified every entry's file hash, size, mode, UID/GID, nanosecond modification time, flags and extended-attribute value hashes. Original archive lease `e6b837e9f924ad6ddfcab54e` closed with no child and reserve zero. `archive/RESULT.json` and raw helper stdout/stderr retain the actual receipts. No automatic deletion followed.

The first metadata-packet attempt failed before archive creation because this Darwin Python does not expose `os.listxattr`. Its full failure and lease closure are included in the successful packet. The successor uses the actual macOS `xattr` reader and metadata-preserving `bsdtar`; it changed no product, fixture or control expectation and reran no native tests. Both admission refusals, the metadata failure, and all successful receipts remain intact.

## Fixture scope

The complete original installer, update manager, bundle service, HTTP client, offline paths, archive validator and file transaction are compiled. Original offline model/protocol/error declarations are selected verbatim and bound to complete source captures. ZIPFoundation is the product-pinned `22787ffb59de99e5dc1fbfe80b19c97a904ad48d`; original Git blobs are materialized read-only from the managed donor without changing its checkout. Original BackgroundSharedStorage is compiled as its module.

Each case uses an explicit private filesystem root, real Foundation URLSession over an owned loopback HTTP server, real ZIP files and the original ZIP validation/extraction/publication/state persistence. Existing archives and installed-state bytes plus physical inode identities are compared before and after cancellation. The HTTP fixture verifies the original route, schema query and request body.

The scheduling fixture has three explicit observations: a read-only getter appended to the manager exposes its existing Task; a bounded synchronous method appended to the original update actor holds that actor at its existing await; one nonthrowing event is inserted after successful original HTTP JSON decode. The event does not supply or replace the decoded value or any original error. The original manager and all publication statements remain unchanged in the baseline compiled copy.

The original default App Group entry points are deliberately unavailable in this fixture; calling them fails immediately. All cases pass the existing explicit-root initializer. App Group migration, production Sefaria endpoints, complete application build, UIKit/SwiftUI, actual devices and release acceptance are NOT_RUN. This proof must not be represented as those gates.

## Ownership and tracking

Agent `/root/core_search`, agent ID `agent-b29c2b753ef0482c98d6d982a51a0b32`, run `chat-5a0d81d1cb9b451da1f37a328f99dfcb`, conversation `conv-9227dcfc3ed74da0baa2c7a3511287d1`. Mac1 worktree `/Users/m1/builds/otz-sefaria-install-cancellation-9227dcfc/source`, branch `otz/sefaria-install-cancellation-9227dcfc`.

Existing regression/data-safety task [1220539630830553](https://app.asana.com/0/0/1220539630830553/f), baseline discussion [1221242543608504](https://app.asana.com/0/0/1220539630830553/f). This Sefaria defect is distinct from the existing Maktabah SQL Books Updates subtask. The broad regression task remains open. Independent Reader review and the exact component acceptance are complete. The main release cutoff remains unchanged; the parent integrates this isolated branch only in a separately chosen next wave.

The original source diff is also supplied losslessly in SOURCE-CHANGE.patch.gz; decompressed SHA256 is ebbc25c6dcb624d7036d9dd926fa9ccbb8d846f7f317811da97f38ab62c9692a. Compression preserves the raw diff context whitespace. The original uncompressed diff remains in the local evidence-packet directory.
