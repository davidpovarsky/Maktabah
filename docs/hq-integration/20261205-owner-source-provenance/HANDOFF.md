# Current-source provenance and historical owner-audit disposition

Source provenance is complete for the exact **76 protected paths** flagged by the historical audit of candidate 4a0db382b456a682131f24ac9856e3ea68dafa9e. Its Source, Vendor, Xcode project and iOS UI-test trees are identical to reviewed product95c4e64ebbeefd2bf30fc6f3eb607d48cfb35f38. All work ran on Scaleway Mac1 in an isolated sparse worktree. No application, policy, verifier, generator, registry or key changed.

## What was actually executed

The unchanged original Scripts/CI/prepare-final-owner-review.py (SHA-256 9e650f0f7e2d6924ab3db9b14c8db71ed5059d644d4db8629da7abd7d68cbb62) ran against the exact clean candidate using Python3.12.16 and cryptography43.0.3, cffi2.1.1, pycparser3.12, matching the existing Mac2 original audit environment. The public identity was independently read through authenticated existing GitHub access and matched fingerprint b0f0fa39ad1b59595699cd7eaef340a17567c9ff8dbe1408c2372c2a5866818b. No private identity was accessed.

The original preparer **failed** because its pinned canonical generator does not support protected additions/deletions. It stopped at Array+Chunked.swift before creating a preview. The original 120-path Ed25519 audit remains **FAIL:44 verified existing attestations and76 current records unresolved in that historical schema**. Its original report and the actual preparation failure are preserved. No subset was passed off as a successful full-scope signing manifest, and no signatures were created.

## Exact source coverage

- **52 paths** match the existing original component reviews: each current blob and SHA-256 equals the recorded REVIEW.json after-image; component identifiers resolve to the same PRODUCT-PROVENANCE.json commit.
- **23 inherited Source paths** are byte-identical to prior source8b60682ca9ad568484c77c59470c82bd3fec372a. Each was also traced through that source's history and verified against the exact observed commit blob. SCOPE.md lists every original commit and path.
- **.gitignore** is separately listed in the existing reviewed profile inputs. Its entire delta from8b is three lines: an empty line, a managed-Hanlin comment, and /Vendor/HanlinSDK/.

The immutable current maintained upstream was observed through git ls-remote as bismillah-100/Maktabah main/HEAD4203de5fd77beb119e5826e039be1a61325f7be0 and fetched without merging or checking out its product tree. The report distinguishes this actual source from the historical audit's fixed upstreama0ed0df908a6cb38bc459d4baaeb400f447b2fc4.

## Origin of the four protected additions

None of the four new file paths exists in the current maintained upstream tree, and none is claimed to be a wholesale upstream-file import.

Array+Chunked.swift, ReusableFunc+Alerts.swift and String+ArabicDigits.swift were introduced by657fa4b701243d0a92de552622fc18b286eb0fe0 to separate original annotation dependencies. They are unchanged both since introduction and since8b. Their original parent ReusableFunc.swift and String+Arabic.swift blobs exactly equal the corresponding maintained-upstream4203 blobs. Nine explicit method/extension/table comparisons prove the moved helper bodies are verbatim original code. The complete original extraction patch is preserved.

SourceTextIdentity.swift was introduced by338b328a06f2caaa0b36c40ee88d305523bf634e and matches its reviewed original component exactly. The complete enum is byte-identical to the existing enum in that commit's parent StringExt.swift; it was moved into one pure shared file for original native target membership. This fourth origin is an existing fork component extraction, not a claim that maintained upstream4203 contains the helper.

These origin facts describe inherited source and exact reviewed changes. They do not retroactively change the historical guard result or establish runtime acceptance.

## Applicable execution route

The release owner determined in the current conversation that the current user's instruction and standing AGENTS authorization cover necessary task changes. The original local Mac production route does not invoke the historical GitHub owner-signature wrapper. The historical audit remains explicitly failed and scoped to its configured route. No verifier, key, registry, policy or platform control was altered or bypassed, no Windows signer was invoked, and no observed platform access rejection was hidden. This report itself grants no signing or release acceptance.

Source/dependency closure and actual native/app acceptance remain required on the release owner's original Mac route. Existing component acceptance is not converted into full application or TestFlight acceptance.

## Evidence

PROTECTED-SCOPE-LEDGER.json records all76 exact current/base/prior/upstream objects, current byte hashes, original component/history references, existing registry identities and canonical patch digests. The raw evidence contains76 historical full-index patches,25 maintained-upstream comparisons, both original addition commits, the original failed audit/preparer output, public-identity fingerprint and exact dependency receipts. ADDED-PATH-ORIGINS.json contains the nine upstream body hashes plus the original source-identity enum hash.

The original guard's unchanged canonical_patch_bytes function generated the factual patch bytes. The ledger schema is deliberately not the signer's strict approval schema. The read-only ledger completed in54.285 seconds; no product tests were replayed. The source remains clean.
