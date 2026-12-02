# Original public identity witness policy — OTZ-PRO-01

## Source scope

This carrier follows published `da50fcaf4f42e9006e70b810b24b4b594a34e730`, retaining the cumulative 52 selected runtime cases and the original eight R6 selectors.

The original native witness source `52361194eba4f048caf695105501af08cd8e7376` is adopted exactly as `2429ff4106d0e0b0c92270b883fba56619728a3b`. Its sole file is `Maktabah-iOSNativeTests/SystemIntegrationRuntimeInputTests.swift`, SHA256 `7f14b1783b4a709a8bbcbb76ac0f2883a061694aa7758e085491ff76c2d63188`. The original preimage was byte-identical to this carrier's da50 native source; no merge adaptation was needed. The independent witness controls and original SQLite evidence live on branch `otz/pro01-original-public-witness-20261202`, delivery `300976d514c886681fdb4ee405b0058c0e5ade47`.

Root policy source commit `2a5b0c6eb4b08dd21e7d37a0debae1e79c5d71cf` changes exactly two existing files:

- `Tests/HQ/system-integration/runtime/runtime_policy.py`
- `Tests/HQ/system-integration/runtime/test_runtime_policy.py`

Final policy SHA256: `0f67a130e661f7c0c20631c8fab79b01fbbb99da13abf8ddf38fcd9e128db964`.
The existing producer and final runtime gate already call this predicate. Their selectors, process observation, source/image binding, language, real-host and zero-skip requirements remain unchanged.

## Problem and identity contract

The original catalog retains private canonical work keys, commonly file paths. The original Otzaria text mapper and public Action resolver use `book:<actual positive DB id>`. Treating these two keys as identical either rejects genuine original records or exposes private keys through a public boundary.

The revised predicate preserves all raw catalog, contents, normalized-reference, relationship, section and navigation records. It validates the independent original owner's join to the already-defined numeric public identity. No candidate Action facade, Spotlight projection or menu output manufactures expected records.

For Otzaria, `raw.identityProofs` contains at most six distinct, consumed supplied-key proofs. Each proof has exactly eleven fields: supplied key; zero expected-ID argument; actual book ID; private canonical key/root; canonical round-trip ID/root; public key/root; numeric round-trip ID/root. All three actual IDs agree. Both round-trip roots retain the actual private canonical root. Numeric public keys derive only from the positive original ID.

The original resolver's numeric interpretation applies to both supplied and canonical keys: Foundation whitespace/newline trim, optional `book:` prefix, then signed Int64 parsing. A leading slash is removed only by the original SQL path comparison. Overflow and nonnumeric strings remain private path candidates. The retained Foundation probe demonstrates why Python's default `strip()` is unsuitable: Foundation includes U+200B; Python additionally removes U+001C–U+001F. The predicate uses the observed original Foundation character set explicitly.

Raw selected catalog records must remain their private canonical roots. Raw normalized references, relationships and section records retain the original numeric Otzaria identity. Public records must match the proven numeric identities, without duplicate or conflicting proofs.

The original requested and resolved locators and any navigation records are retained. Otzaria work-root reads use the original provider's actual first-unit locator, including a genuine line zero, and do not invent navigation items. Other engines use the original first non-root navigation item. Section identity, unique segment identities, adjacency, selected text, rendered text and projected text remain strict.

## Actual validation and retained failures

All evidence in this folder is portable source-policy evidence. Synthetic records are explicitly marked as fixtures. There were zero Apple, hosted XCTest, App, Safari, Notes or provider-account executions in this root policy work.

| Retained execution | Actual outcome | Scope |
|---|---|---|
| baseline-01 | Two methods failed: one failure and one error | Original policy rejects valid public/private provenance and accepts the retained legacy private-public fixture |
| candidate-01 | 19/19 passed | First complete numeric/private predicate, exact source b28d54c7 |
| canonical-alias-red-01 | Eight contradictory canonical-alias subcases failed | Independent review demonstrated impossible original-owner proofs |
| canonical-alias-green-01 | 6/6 passed | Both-key original Int parsing, including overflow/private-path positives |
| foundation-whitespace-01 | Original Foundation character set observed | Existing Google Swift runtime; explicitly no Apple execution |
| foundation-trim-red-01 | One failure and four errors | U+200B false acceptance and U+001C–U+001F false rejections demonstrated |
| foundation-trim-green-01 | 4/4 passed | Final policy, exact original whitespace semantics and canonical aliases |
| consumer-01 | Eight setup errors; export join rejected | Missing sparse original Localizable source and the independent sample wrapper's mismatched catalog digest; no policy acceptance |
| consumer-02 | Root wrapper timed out after 50 seconds | No test result retained; no success claim |
| consumer-03 | Seven methods passed; one method failed only on two expected-error text assertions | Actual stricter section guard correctly rejected duplicate segments before the older compact-text guard; original portable export join passed |
| consumer-04 | The affected method passed 1/1 | Only its precise expected-error assertion changed; production predicate unchanged |
| exporter-join-final-01 | Original portable export accepted; corrupted round-trip root rejected | Final policy and six independent supplied-key proofs; zero unittest methods by design in join-only mode |

Earlier setup, wrapper and fixture failures remain in the evidence directory. The first attempted Foundation-policy edit also had a Python wrapper syntax error before execution (Sentinel job `job_2425e55e819446c09c22bf7c6b466d85`); unchanged input hashes were asserted before the corrected attempt.

The corrected original portable export is retained byte-for-byte as `fixtures/original-portable-export.json`, SHA256 `4a231a236fa0cdd135a11775f35eef82c599ed586acd1a8dba1507a9be0cffc1`. Its producer's original 33/33 run and the single affected export rerun are separate evidence in the witness carrier. The earlier mismatched sample is preserved as `fixtures/original-portable-export-before-wrapper-fix.json`; its top-level wrapper encoded the catalog twice. The actual production exporter already computed and reused one digest; that product source was unchanged.

Review was independent: intents_extensions found the canonical numeric contradiction and whitespace mismatch; root retained the actual failures and corrected only the policy. No original Core resolver, route privacy codec, strict section window, shared storage, editor or Reader implementation changed in this carrier.

## Reproduction

From this repository root, using Python 3:

```sh
python3 Tests/HQ/system-integration/original-public-witness-policy-20261202/run_controls.py --policy Tests/HQ/system-integration/runtime/runtime_policy.py --output /tmp/otz-public-policy-fresh
python3 Tests/HQ/system-integration/original-public-witness-policy-20261202/run_consumer_controls.py --mode all --witness Tests/HQ/system-integration/original-public-witness-policy-20261202/fixtures/original-portable-export.json --output /tmp/otz-public-consumers-fresh
```

Use fresh output directories. Both runners refuse to overwrite a retained execution. The focused `--select` option preserves the exact executed selector list and avoids replaying unrelated cases. The consumer runner streams its raw log while running. These commands execute policy fixtures only.

## Integration and remaining acceptance

Adopt the native witness source and this policy together, preserving the existing R2/R3 delta adaptations in the final combined source. The full branch is based on da50; it is not a replacement for a peer's whole RuntimeSupport or Swift source file.

The separate app facade/live public-identity repair remains a required product dependency. The actual shorter focused section exposed an independent original ActionExecutor truncation-contract defect; its narrow repair has its own owner/worktree. Menu and Spotlight consumers also require the original composition owner's invocation/source predicate at the final native mutation after mounting. These are not hidden by this policy carrier.

No SYS task is complete. Genuine cumulative native execution, closed-main-app behavior, Safari/Notes host journeys, iPad/iPhone and accessibility coverage, App Group distribution signing, existing-note owner APIs and the original SDK/native gates remain separate requirements. OTZ-PRO-03 retains the next combined App producer allocation; Unified Documents PRO03 remains the coordinated final publisher.
