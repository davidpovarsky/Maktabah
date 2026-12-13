# Inspector canonical identity and original content lifetime

Prepared by תהל for מיה, 2026-12-13. This packet is frozen for parent-owned acceptance. It has not been compiled or run by תהל.

## Source and ownership

The original source is `davidpovarsky/Maktabah@d6de9d1925533d11f1415f16d62af4cf42889778`. The Inspector file also matched PR 138 head `c02b16f3a19feb6ddb34e33805ccd6e5a871f026` when inspected. The baseline Inspector blob is `023ff5dcc028b22f5a647cad80af60f5182229cd`. The prepared product blob is `b331b0692fb59d63780dfbd29a9c203c5cae388b`, SHA-256 `514d957c98d7e6b9fb264d313ce02511e6a502ab4af5e353ac0b44e3facbc265`, 43,577 bytes.

Only `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneBindings.swift` changes product behavior. Root Maya owns publishing and all Apple execution; Eitan/Codex retain release. Hadar independently reviewed the source and all frozen acceptance inputs. No Reader UI, Reut LinkedSource, producer SDK, package pins or live checkout changed.

The original task is UI03, https://app.asana.com/0/0/1220542361203468/f. Tahel's actual agent is `agent-0e1534afdb2a4d8898212a35eb285804`, run `chat-1194f7333b5a4871b0edbfe159c2cc94`, parent conversation `conv-6302672b71f846e3b4fe23d66b29d1e9`; personal mailbox `1221443081016854` remains open.

## Behavior

The original loader resolves canonical file paths and legacy numeric keys, retaining the exact requested qualified locator on the resolved book. The adapter now compares the active tab's resolved book ID with the Reader's current book ID and requires the current book's backend/work key to equal the already-qualified section. The original selected-locator equality remains mandatory. A retained line anchor must name that same original book ID. No key normalization, guessed aliases, new database lookup or replacement Reader is introduced.

The NoteDraft anchor fallback uses the proven current book ID while retaining the original line index and exact range checks. Its renderer path and original Action selection validation remain unchanged.

The binding also retains the existing `ReaderInitialContentSourceObservation` and the selected text edition. Initialization requires a current observation without pending initial work; validation uses the same observation. The original Reader edition mutation already invalidates this coordinator. Edition A→B→A, same-work reload and original initial-content start/cancel therefore cannot revive an older Inspector. The original callback boundary revalidation is preserved. Debug diagnostics include both text edition and original content observation.

## Frozen inputs

`CANDIDATE-INPUTS.json` SHA-256 is `5f8aa45a14e6582b54fb6e3471e9bb2256d64bdeaa0bbceb7bdd08069f45de5d`. It enumerates 25 physical files totaling 695,164 bytes, with SHA-256, Git blob and original Git blob for every file. Exactly five paths differ from their original source: the product file, two existing fixtures and two existing runners. The other 20 files are byte-identical original source dependencies.

`ORIGINAL-INPUTS.json` records the upstream commit and all original blobs. The retained `baseline/` files preserve the original changed inputs; `candidate/` contains the complete 25-file acceptance cohort. Individual review diffs are beside this handoff. Do not confuse this bounded input cohort with a full application checkout.

Maya will create two honest isolated Git input-snapshot repositories, record their actual new commit IDs, and bind them to these upstream blob hashes. Neither snapshot claims the upstream HEAD. The original NoteDraft runner's Git requirement remains intact. Every input is physically present, so its sparse fallback is unnecessary.

## Acceptance to run under Maya's admitted resource envelope

Both snapshots use the same updated fixtures and runners. The RED snapshot uses the original Inspector blob `023ff5d`; the GREEN snapshot uses `b331b069`. All other input bytes are identical.

1. In each snapshot: `python3 tools/hq-native-inspector-ownership.py --artifacts-dir <new-empty-owned-directory>`.
2. In each snapshot: `python3 tools/hq-hanlin-note-draft-selection.py --source <that-snapshot-root> --artifacts-dir <new-empty-owned-directory> --expected-session-sha256 dd9d49a26d98ce2ad3c6d5747ae55891356807de410b9afcd5894b0777b9ec95`.

The Inspector group has 35 fixed selectors: all 17 original assertion bodies unchanged, plus 18 cases for canonical/numeric identity, Sefaria compatibility, qualified book mismatches, edition changes, A→B→A, same-work reload and pending/original initial-content transitions. It compiles the full original coordinator and initial-content request files, actual edition types and byte-exact original ReaderViewModel edition mutation bodies in the existing explicit Reader boundary. It does not compile the full ReaderViewModel.

The NoteDraft group has 45 fixed selectors: all 39 original assertion bodies unchanged, plus six cases covering canonical anchor fallback through the original complete capture/handoff/retain/apply path, canonical rendered selection without an anchor, and wrong anchor ID, line index, range and UTF-16 scalar boundary rejection. The original full NoteDraft, Inspector, ReaderToolSelection, scene methods, Action validation and identity slices remain in that original harness.

Both runners retain Swift 6 strict concurrency, a 120-second compile bound, a 30-second run bound, empty evidence-directory checks and actual input hashes. The fixed expected names must all execute in order. The GREEN requirement is 35/35 and 45/45, successful compiles and unchanged inputs. A RED result must demonstrate the newly tested defect while preserving the original controls; it is not a product PASS. The anticipated RED failures are a source-based expectation only until actual execution.

The render/range, Reader, manager, window and UI boundaries remain explicit fixtures. In particular, raw-range mismatch injection is a DTO control, not execution of the actual selectedSegmentRange getter. No fixture result attests a database, real UIKit visibility, native mapping authority, full app/SDK build, physical device or TestFlight.

## Review and remaining work

Hadar independently verified all 25 hashes, exactly five changed paths, preserved 17+39 assertion bodies, fixed 35/45 selectors, unchanged subprocess/wait/kill calls and original 120/30 limits. Result: CLEAR_SOURCE_ONLY; no blocking finding. Python AST parsing and source/hash checks were performed; no Swift compiler or runner was invoked by Tahel.

Actual RED/GREEN execution, subsequent full application intake, native acceptance and release remain open. Keep source tasks and mailboxes open. No autonomous polling, future execution or resource reservation is created by this packet.
