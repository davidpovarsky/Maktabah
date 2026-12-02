# Independent review of the three Action source paths

## Decision and scope

**No concrete blocking source defect was found in the proposed three-path intake.** The reviewed source is the original `adbdcd4e146ba498124e99ef75f0ed65847e3e3f` prerequisite followed by `c49aed1371dc906a8c690897dfc2b545be555b8f` for the facade and live bridge, plus the independent `1f0ef0e481aedf9581b362ad86fee00c4e25d880` correction to `ActionExecutor.swift`.

This is a read-only source, provenance and retained-evidence review by OTZ-PRO-03 SDK/Release verification. It permits the integration owner to consider those exact deltas in its separately owned future candidate. It is not a new combined test run, whole-App acceptance, SDK admission, native acceptance or release approval. The current H2 App source remains `c7d5cbcef9201c0dfed5d6399b09089d37bb503a` and was not modified. No control suite, compiler, App, Simulator or signing operation was invoked by this reviewer.

The separate BackgroundLibraryService/Spotlight consumer handoff, all52/R6 witness/exporter/runtime-policy intake, and any newer shared-package pin are excluded. Root remains the only integrator and App producer.

## Exact source and ownership

The sealed source map is `/mnt/development/projects/otzaria-portable-source-stage-20261201/handoff/OTZ-PRO01-Sealed-Identity-Intake-20261202`, with manifest SHA256 `c613b04b2fe9073d56a242d075c790affe7204464e5fd9960ebf14b9483cb77e`. All four declared members were independently checked. H2's three relevant blobs equal the map's current4e blobs.

| Logical component and actual source | Ownership and verified lineage | H2 preimage SHA256 | Exact candidate SHA256 |
|---|---|---|---|
| Otzaria Action data facade: `Source/Otzaria/Actions/Integration/ActionBackendCoordinatorFacade.swift`, actual type `ActionBackendCoordinatorFacade` | Downstream app-owned integration over the original coordinator and original Action ports. Reachable Git addition commit `4c929848f0063a8916b411643063f1343ee14c7a`. Current repair belongs to OTZ-PRO-01's security/acceptance owner. | `60f292db8a050705211c8d87c33b3ef3bb6022859437d68c5c904711a867dae0` | `5632d02534353de1ac81202b08964ab1fa57b50bc939274d4777d74a03baadca` |
| Live Otzaria Action bridge: `Source/Otzaria/Actions/Integration/ActionLiveBackendBridge.swift`, actual type `ActionLiveBackendBridge` and private `ActionLiveOtzariaWorkIdentity` | Downstream app-owned composition and original DB identity acquisition. Same reachable addition commit `4c929848f0063a8916b411643063f1343ee14c7a`; current identity repair has the same original OTZ-PRO-01 owner. | `b0ff33f02f65d5f0632b15a354cbe2f7dd41b548abea5d83fb20be39e7ca52c9` | `cce70009409b468d4bd65fa085f99d312fb87fddef3d745a02acbdd053b018ba` |
| `Source/Otzaria/Actions/Sources/OtzariaActionCore/Engine/ActionExecutor.swift` | Existing downstream ActionCore implementation. Reachable addition commit `7060be466425ad052faffeef21c309708ac0e506`. The correction belongs to OTZ-PRO-01's intents/extensions owner, with its original independent security review retained. | `68c395ff948c5734a3f5f3fc21030b86ecc6092be0841f3e0ef69b1cf9f3701a` | `68524bf1f9cc8d2326af32b29a9ed6f7d0d9681070b01b4be46c62b5df2a7be7` |

The current repository policy identifies original upstream as `bismillah-100/Maktabah` and the downstream fork as `davidpovarsky/Maktabah`. Its retained pinned upstream is `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`. That exact commit object was present, and an actual `ls-tree` read confirmed that none of the three paths exists there. This is classification against the supplied pinned upstream, not a claim that its remote tip was freshly queried. The current preimages and reachable downstream introduction commits are known; no unknown preimage is hidden behind a directory-name assumption.

`Source/Otzaria/Actions/Package.swift` is the existing dependency-free Swift 6 package with one `OtzariaActionCore` library product and its original tests/resources. There is no independent external ActionCore SDK version to substitute. The reviewed changes do not introduce a second action engine, DB, provider or public identity resolver.

### Required source order

H2 facade blob `162b71ad45adcc1b6728b45d30ca891f9b4d5d97` and bridge blob `193466880eeb3f3b29e645d3634acc1a70d306ec` are exactly the `adbd` preimages. `adbd` outputs `b9528f8c8a78e3b141cb782bd8d4f9369edec10d` and `64562506792fbf1fdf6923ef8d1e4d8b1912e663`, exactly the `c49` preimages. The final `c49` blobs are `930d6ce0bdf173c5cb45f7a2dc9181b65114d9b1` and `0092c05f88a275820a23c5ca2a4c0928dd1cf897`.

H2 Executor blob `562a08b03736e8c30b1bfbe1a34db705ef9e6f41` is exactly `1f0`'s preimage; its candidate blob is `16c7d2c3fc93e757e3633eaa439104a1367b3148`.

`c908ff2c24f0b78e2317949f293da373f472e2cd` carries prerequisite evidence only. Taking that commit without its genuine `adbd` source does not install the repair. Evidence head `40273e6e9ea3666349cc3d28b2db4820cd13d6bd` adds 208 evidence/control files after `c49`; `e82a38e9ed20ccf36fc9de1f09bcbb4edd7f5ecc` adds 15 after `1f0`. Neither evidence head changes existing production files.

## Source behavior reviewed

### Public numeric identity and private original source

The original public Action contract remains canonical `book:<positive original ID>`. Private file-path identities stay at the original provider boundary. The new invocation-local catalog join uses one original `fetchAllBooks` identity read, positive and unique IDs, unique canonical root locators, exact current source-catalog membership, numeric-alias validation and cross-book public-path collision checks. It does not create a persistent cache or replacement catalog authority.

The bulk numeric check follows the actual original `resolveBook` ordering: trim the key, parse the optional `book:` suffix or full key as `Int`, and screen slash-normalized path aliases separately. The original resolver still uses its existing SQL identity query and rejects ambiguity. The selected-work path calls that resolver with `expectedBookId: 0` for the supplied key, canonical key and numeric public key, and requires the same actual positive ID and canonical root in all three results. A positive expected-ID fallback is not used to force a match.

Public `sourceLocator` input is restricted to the canonical numeric spelling, admitted current catalog membership and supported revision semantics. Public output is projected from the admitted original identity. Public catalog record membership uses the original `LibraryWork` synthesized equality, including locator, title, categories, description and original searchPath; a changed display/search record is not admitted merely because its key matches.

TOC, navigation, search hits, references, supported relationships/commentary and every text section/segment/adjacent locator are mapped through the same proof. Foreign identities are refused before the requested text window can discard them. Original source/translation text, ordering, line positions, links, metadata and truncation survive. Search scope conversion retains original catalog-authored search paths and removes the legacy unbounded scope fallback. The existing public codec remains responsible for rejecting private paths on public routes.

### Source freshness, cancellation and error privacy

The live identity acquisition binds original DB selection, profile, database path and generation. It checks them before work, periodically through bulk rows, after original reads, and on both success and failure. The caller repeats the source check after awaiting the detached work; cancellation is forwarded to that work. The facade also rechecks the original backend/invocation snapshot. A late source change therefore does not become a valid not-found result from an old DB.

The existing Action invocation guard retains cancellation and deadline checks, including the empty-page fast path. The live helper's original errors pass through the facade's existing safe-error projection: cancellation and known Action errors remain typed, stale backend errors map to stale state, and other provider failures become unavailable. No new raw SQL/path/provider error string is exposed to a public Action response.

These are source conclusions, supported by the retained focused inverses below. They do not assert that a real production corpus or an Apple application has executed this candidate.

### Focused text-section correction

`1f0` removes only the implication that a truncated section must contain the full requested maximum. The original Window can omit a preceding prefix and return a shorter focused suffix while truthfully keeping `truncated=true`. The current original Window remains byte-identical at `91544eb636cf643eb975734aa186f2e476d9a4055aab2915aa48f7d5d46ee591`.

The exact Executor diff preserves nonempty output, count at most the requested limit, bounded display reference, unique segment locators, UTF-8 text budget, original reference validation, backend/work identity and requested catalog/data revisions. It does not alter source rights, generation checks, routing, cancellation, private identity or the original text/window contents.

## Retained execution evidence and exact reuse limits

No control was rerun by this review. All 204 artifacts declared by the public-identity manifest match the independently read immutable Git inventory. Both coverage files were reconciled case by case against their actual original execution receipts, including retained failures and corrected fixture expectations.

| Evidence | Actual retained result | Exact applicability |
|---|---|---|
| Public identity: initial `6e3dcd38abe66f1fca58a46a65550112ecbe31f0c1244ef70cee7570449dd33d`; targeted `d165a291b46d655681a0a35583c3dbd21782ade3ba83bfb4101991e7d8cdb2cd` | Original 53/55 passing, followed by only the two corrected expectations passing 2/2; 55 distinct covered cases. The first compile failure remains historical evidence. | Entire actual facade, extracted unchanged live identity helper, original models/mapper/normalizer/public guard and actual Core resolver execute against explicit synthetic DB/provider/readiness boundaries. Production and generated code are unchanged across the two executed control sets. Only fixture expectations and exact-selector support changed. |
| Focused section: initial `615861597885179ef1bd5a428bcc02e79c4a1d8a8f36b9402a95428b3fa9a479`; targeted `bbd77326c87672d1f8bdfc42a06ce39a9161668311e555b1d8e1507cb7eb05e1` | Candidate 22/24 initially, then only the two corrected fixtures passing 2/2; 24 distinct candidate passes. Original source passes 20/24 and preserves the four real suffix failures. | Actual complete original Core public execute with original Window/models/identity bridge and explicit provider/authority fixture ports. The same original one-time Core build is reused. All 38 declared candidate package source/resource hashes match the conceptual H2 + `1f0` source. |
| Original SQLite/provider default32: `d5268e14bc40da710978191a74aa414718cdb77833537cc612b1507454aed032` | Actual 1/1 focused control, default maximum 32, original start 3, suffix 7/11 and both text rows retained with `truncated=true`. | Genuine original SQLite/reading-unit/mapper consumer evidence on a fixture DB without user data, using exact `c49` facade/live bytes and exact corrected Core object. It is not whole-App, production-corpus or native evidence. Its complete service/provider closure does not equal H2. |

The public-identity suite's 47 production inputs have 46 exact matches to the conceptual H2 + three-path candidate. The sole difference is the intentionally corrected Executor. Its fixture invokes the original `CatalogActionResolver` and facade, not `ActionExecutor.execute`; that separately reviewed change does not alter the executed resolver/facade source. The original receipt still describes its actual historical linked binary. No new integrated 55-case run is fabricated.

The focused Core artifact is `dedf26a556bbf2f601bb72a5762bb2e00055e136ffe9b02401a3ce89f0865197`; module `cb0738e5b096c2e69195d8828536bd5567a0fbc8da3c520716567f94f8404ca0`; build receipt `a0d166182de4b7bd02b20edcd9ca7f0690ab1f0395d7bfa925771a3d934b2ea1`; full source/resource manifest `07a588b424d5ec4dd0aaf32da76e723ccee91d955000237445db45d82ca945cd`. The original provider retest references that same object and manifest. Its baseline dependency list still names the original Executor hash; its explicit one-file corrected-Core override is the authoritative actual linked input, not an inconsistency to erase.

### Default32 does not qualify the current H2 background service

Only 27 of the provider receipt's 33 original input files equal H2. The six differences are:

| Path | Exact difference relevant to evidence scope |
|---|---|
| `MaktabahBackgroundLibraryService.swift` | H2 SHA `b93c5812cc09fdbdd7b9c63897675021d7ee68ef7690896f71e9cd6b95970480`; receipt source SHA `99d5b908143761873048e879d5ad7f647e616605630d5ad49f5d85a48cc2f26d`. Separate requireComplete/Sefaria completeness and successful empty Otzaria catalog semantics differ. |
| `MaktabahSpotlightRouter.swift` | Receipt path is absent from H2; independent consumer intake is not part of these three source paths. |
| `LibraryBackendProtocols.swift` | Receipt carries catalog completeness protocols; H2 instead includes its accepted version-intent addition. Neither should be overwritten by this source tranche. |
| `OtzariaGenericBackendAdapter.swift` | The actual diff is category-node ID construction only; its original identity normalizer/section methods remain unchanged. The full-file hash still differs and is recorded honestly. |
| `SefariaHybridCatalogStore.swift` | Receipt has explicit catalog completeness snapshots; H2 has the original catalog-array interface. |
| `Tests/HQ/system-integration/spotlight/BackgroundCatalogProviderBoundary.swift` | Original provider fixture boundary is absent from H2; this remains a separate evidence/harness dependency. |

The three-path correction may retain the successful original default32 receipt as component evidence. It must not claim that H2's background service, a future service combination, or all of the separate consumer controls are already qualified. Root is independently reviewing that service handoff and its original prerequisites. This review neither requests those six files be imported nor changes their owners.

## Integration constraints and remaining acceptance

Root can apply the verified exact source sequence in its new isolated future branch while preserving every other current product path. The original source metadata/gate must be rebound to the actual resulting source; the H2 source receipt and its current SDK proposal cannot be relabeled as having executed the new three-file source. Existing original SDK artifacts remain their declared immutable source/variant evidence, subject to the unchanged current-app/source admission rules.

Apple compilation/type checking of the complete live app, genuine public consumer behavior, the separate BackgroundLibraryService/Spotlight integration and appropriate native/runtime acceptance remain outside this review. Original full-three SDK, release-device/signing and TestFlight gates remain unchanged. No all52/R6 witness/policy successor is implied by this source acceptance.

## Evidence custody

Owned retained GCP directory:

`/mnt/development/projects/evidence/otz-pro03-debug-sdk-20261201/action-source-review-20261202/`

| Retained file | Bytes | SHA256 |
|---|---:|---|
| `INITIAL_SOURCE_READ.json` | 793425 | `dc3d17034528f5868843c21ec2e7fed05369c8a7a46def4458f77d5dc86703ea` |
| `EVIDENCE_SOURCE_READ.json` | 550460 | `bcf6c38c1d6861c9b24169a9058555bd716198c35cdd729ae9635ae7db1b8d17` |
| `DEPENDENCY_ORIGIN_READ.json` | 144029 | `d0dbb931c14a9407fc4409771f03459397f55b2fb412a035bb34a7eed656847a` |
| `ORIGIN_EVIDENCE_READ.json` | 182077 | `ecf14e3dab2c1b38c2468802abb38b5cb22a52a84ca3087124932856ea1d457e` |
| `UPSTREAM_PATH_ORIGIN.json` | 2800 | `b3a382ea9d204c9fddd02d803501d56104a58e46f3fcfb693ab64d09d7839ccb` |
| `EVIDENCE_RECONCILIATION.json` | 5786 | `1b97af38188cc1a099ce87d96f76f6de7d04b314b4045289ab5f31ef9b621760` |

The first source-read helper failed before writing because an unscoped filename query also matched a historical documentation copy. The corrected read succeeded. Its initially large transport output visibly contained Sentinel truncation even while its outer truncation flag was false; that response was rejected. The exact retained file was recovered through bounded read-only chunks and verified by total size and SHA256. Those genuine failures are retained; no test failure or test pass was inferred from the transport state.

All reviewed immutable original source and evidence identities are available under the stated Git commits. There were zero product source edits, branch/index mutations, test reruns or native executions in this independent review.
