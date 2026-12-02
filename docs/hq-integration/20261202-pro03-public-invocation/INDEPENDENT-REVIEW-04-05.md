# Independent source review — public invocation candidates 04 and 05

## Decision

**Hold candidate04/05 for source intake.** The author-discovered Phone/Search/Saved final-observation gap is closed by the reviewed four-file candidate05 source delta, with two retained focused controls passing. Two independent findings remain for the author's next candidate: the consuming generic component route still lacks the same original feature-latch check after the new callback, and candidate05 Phone names the original Host type without importing its module. The author acknowledged both findings and owns the correction. This review did not execute tests, typecheck, compile, launch an App, use a simulator, or change product source.

This is a bounded source review of a separate incoming candidate. Root retains the existing H2 App source freeze and sole native dispatch. The three Sefaria semantic JS targets remain a separately owned typed-authority dependency; their explicit refusal in the new public path is recorded below, not counted as a new finding.

## Frozen scope and custody

Original repository/worktree: `/mnt/development/projects/worktrees/Maktabah-otz-pro03-public-invocation-20261202`; branch `otz/pro03-public-invocation-20261202`; base/HEAD `4e7262920401d3cc8766b116f854404f45bf0f63`. Candidate04 was an isolated, uncommitted 13-file source snapshot. The reviewer checked every frozen postimage against SOURCE and every receiver preimage plus the original Composition preimage against the exact 4e Git object. The full actual 13-path Git diff equalled the frozen diff byte for byte.

| Immutable input | Bytes | SHA-256 |
|---|---:|---|
| Candidate04 SOURCE.json | 3119 | 4d0dcce58a6f2dafc2b9b119144bbdbcf620bfb4aae06399c2f32f85c9a68046 |
| Candidate04 INPUT-PACKET.json | 29941 | 63bc1c2706389da592e6ca312fe04dcfa7bdd7e1b669126fe7918b3e309fe3e7 |
| Candidate04 full source.diff | 88899 | a3b643af089e171b0ca9a67611c9cf8f056827432d5c28d71bb0ea4a9facd571 |
| Candidate04 receiver-source.diff | 50794 | be73763940d737b9a1f6caa6734a19650ee7d294d3bd17bf20a9ce118d79140c |
| Candidate05 SOURCE.json | 4675 | 1647c928051512093006394d1ab1e2a64a6bab397638852cc9aa191396437443 |
| Candidate05 INPUT-PACKET.json | 18551 | 23deacbddd49b75e5eade5c27c78aa00787553bb05e28072c34a93974753915c |
| Candidate05 delta from04 | 10474 | 5362c9296b396f68763da54618c32992d5c1bf51ee113eba028c13ec1e93d492 |

The complete 13 pre/post SHA and byte-count table is retained in `13-PREPOST-CUSTODY.json`, with exact source copies under `source/`. Composition04 is 359153 B / `5576763938caad132cf6d94152c5ec6e24e56ade1d7c5cf0bb2d1cb390b041e2`; its original 4e preimage is `592481d6c389769ee18728a33d8b7394a1692677ccca270b1223a405f038dcb7`. The intermediate candidate03 hash in INPUT is not mislabeled as the 4e base.

Candidate05 changes only Phone, Search, Saved and the original TOC capture facet. Exact full postimages of those four files were independently joined to its manifest; the other ten candidate05 rows retain candidate04 hashes. The extra TOC file's original preimage is `bcd89a1db89cb881cf5b5649e5f04e91c2cef008be4866a6dd7b288bd80cbf24`. No SDK pin, project, Core/receiver ownership, or native evidence is advanced by this review.

## Findings

### R1 — author-discovered three-leaf observation gap, source closure in05

Candidate04 Phone helper at 546–554, Search helper at 390–398 and Saved helper at 361–369 bracket the public callback with pending/source identity and validity checks. Their original feature observations are hidden in validateData/validateForeign closures. A one-way observation can invalidate while the pending instance and its separate valid flag remain unchanged; the original effect can then run before later validation detects the change.

The author identified this before the independent review and retained a real failed focused control group. The reviewer independently confirmed the source path, rather than claiming discovery of the author's result.

Candidate05 retains the exact existing observations and checks their pure latch after the callback:

- Phone retains both its existing observation and the original TOC capture's exact claim observation.
- Search retains the existing observation and existing Combine-invalidated Zayit latch.
- Saved retains its existing foreign observation.
- The TOC facet moves the unchanged capture body behind a tuple-return method; the legacy method delegates once and returns the same validator. It does not create another observation or refresh a snapshot.

The source fix closes R1 within those four bytescoped files. The author's two selected candidate05 groups passed; the fourteen unrelated previously passed leaf groups were not replayed. Whole-file Apple compilation is not established, and R3 must still be corrected.

### R2 — independent generic component finding, still open in04/05

Candidate04 `NativeComponentRevealOwner.render`, lines194–210, runs the retained original validator, invokes the new callback-bearing beforeOriginalEffect, then checks presentation/view/pending identities before calling the original reveal. Those identities do not revalidate the original feature observation after the new callback. The opaque original Settings/Library source closures keep their feature latch inaccessible to this final check.

This is a concrete reachable route, rather than an unbound typed receiver:

- Original `MaktabahNativePublicBindingAdapter.shape` explicitly admits Settings components at145–146 and Library components at147–148.
- Original Settings source captures its one-shot observation at65–85 and checks it only inside the returned validator at87.
- Original `Source/Features/Setting/SettingsView.swift` at184–187 passes the reveal directly to `proxy.scrollTo(anchor.rawValue, anchor: .center)`.
- A callback that invalidates that captured Settings latch without changing owner/pending/view IDs can therefore reach the original scroll before the post-reveal validation at216.

The original latch implementation is `NativeComponentSourceObservation.validate`, lines57–61: it only reads its Mutex-backed invalidation bit. Checking that same retained object after callbacks does not need a new capture or a callback-bearing source read.

The exact consuming generic factories already established are Settings, Library, the three original TOC anchors, Workspace Profiles and Workspace Overview. Session installs them at2488,2742–2743,2774. Annotation Controls, Search Entry and TOC Query are the three explicit validation-only generic wrappers with their deeper fixed effect checks. The Library reveal is a no-op, so this review does not claim a Library UI mutation from that example. Original TOC has actual expansion/scroll at261/271; no blanket claim is inferred about every generic factory from the Settings proof.

The author accepted R2 and is preparing same-capture observation propagation under the original writer reservations. A future delta must preserve the old captureSource/default path, refuse missing observations for the new consuming route, and retain the deep-leaf distinction. No new capture or broad validator rerun is a substitute for the final pure latch check.

### R3 — independent Phone module import omission in05

Candidate05 `MaktabahNativePhoneTOCPresentation.swift` SHA `d9bc486d615fda6141fd13c7b6d8b6b40c0e6dc5b67deacf9c59d069f9d6016a` adds `[NativeComponentSourceObservation]` at93/101. Its only imports at2–4 are Foundation, Observation and OtzariaUIRouting. The newly named type belongs to ChavrusaUIRoutingHost. Search, Saved and TOC already import that module.

The author confirmed the missing import and that no re-export is being claimed; it will be added in candidate06. Combined extraction fixtures can hide a per-file missing import, so their success does not establish compilation of this file. This is a source compile risk; no compiler failure is fabricated. A separate attempted original re-export search encountered Sentinel transport error and is retained as such.

## Reviewed boundaries with no additional blocker found

- **Original ownership and command binding.** One stable forwarding driver is registered per original Registration; its original Session and retained caller are weak. Registration retains the real Session. The new API joins manager/session/lease/public binding/driver identity; asynchronous activation and binding are followed by checks. The same Core-delivered Reader transport is bound once, while the original caller deadline and delivered deadline both remain mandatory.
- **One-way request lifecycle.** Callback-bearing checks enter a checking phase before invoking providers. Caught reentry retires the request. Metadata-only original apply keeps the old source predicate live while awaiting the actual effect. The leaf hook checks the exact immutable command, Session token, submission, mounted and foreground state before and after its callback.
- **Deferred render and real witnesses.** The generic owner retains its existing view/layout/revision checks and its post-render source check. Annotation, Search and TOCQuery use validation-only generic callbacks so their deeper original effect is not prematurely consumed. None of the new hooks fabricates a visible surface or a Core receipt. R2 specifically remains open at the consuming generic callback.
- **TOC arm then literal.** ParentPublication291–323 performs original callback-bearing validation, the new hook, then the original pure admission/source-latch joins before arming. SceneBindings calls the fixed original setter immediately after willCall; no new callback is placed between arm and literal. Session's retained original final-latch facet at933–945 reads the same metadata/foreign/reader latches. Field activation/focus performs the hook before its fixed UIKit statement, then preserves the original same-attachment checks and one-shot flags.
- **Cleanup.** New release is request-bound; the Session clears the new observation in endObservation/unmount. The driver forwards original cleanup even after cancellation or retirement. The new begin-boundary failure invokes original endObservation, while partial original begin failures retain their original cleanup. An old request cannot clear a different observation by token reuse.
- **Legacy and route scope.** Added overloads delegate nil for old callers; the no-retained-request driver path delegates original methods. No grant/pin/Core replacement is introduced. Original PublicV2 shape rejects BookInfo explicitly and excludes typed Library/Inspector/Annotation selection and note-opening variants. Missing new hooks in those unreachable apply branches are not reported as defects.
- **Known JS boundary.** Only the new retained-public path rejects the three semantic Sefaria targets with public_semantic_source_latch_required. The old no-retained path remains original. Root owns the separate original typed-source-latch integration; this review neither implements it nor counts the deliberate refusal as new acceptance.

## Existing focused evidence read; zero reruns

All three RESULT files below were actually read from the original owner's retained evidence directory, not inferred from a green summary. They use genuine original Core/Host or verbatim receiver methods with explicitly synthetic downstream collaborators. They do not qualify UIKit/App/native/provider behavior.

| Original receipt | Result | SHA-256 |
|---|---|---|
| attempt-08-inner-render-fence/RESULT.json | 1 selected original render control PASS | 30b251593e83e80642d4e055f29222f834d133afdfebb9cbfd7f9d389d3f19de |
| attempt-10-leaf-fixture-actors/RESULT.json | 14 PASS, 1 author latch group FAIL retained | 496a65208d66d9a181b882cfee8fdd07524e3749e8436b501d034bfcf29fa8e3 |
| attempt-11-original-latches/RESULT.json | 2 selected controls PASS | b7460e0985143a231960f2ed0e1ac743651a06e6150684dc5f8cd70aa5612efb |

Original raw-log digests remain `da66bb86a86f9521355088860a775e4e9810d5453a12026a6452c9b83059f1ea`, `28425c84c0072335c3612d1f0895a8d7cd7f8a1d3926da4e2a3955577fe5346e`, and `4a7a19c98263b5c046961dc9ac13a316c8b34b1cc5819ecddc17d958a8888ebc`. The full receipt bytes and source-only scope are retained in raw/original-author-receipts.json. This review did not reopen every per-test log or run any unchanged suite.

## Next bounded review

Review only the author's immutable correction delta for R2/R3 and its newly affected controls. Preserve candidate04, the author RED, candidate05's source closure and the whole-file import limitation. Root alone decides integration and subsequent Apple acceptance. No current H2 source, runtime, SDK, queue, or release state was changed by this review.
