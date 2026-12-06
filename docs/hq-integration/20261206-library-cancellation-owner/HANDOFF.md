# Library cancellation ownership — accepted component handoff

## Outcome

Native candidate 64daba70ea9b14379c894b020c792c9e81d6be2e passed all25 new cases and203 assertions on Mac1 with actual Xcode27.2 / Apple Swift6.4.2 / macOS SDK27.2. The matched compiler-only baseline f181145e1076df676da8a9b03d7267f41a14fcf9 produced12 PASS and13 exact expected failures. Both variants used the same25 case bodies, original adapter, fixtures and strict flags. All21 packet files remained unchanged; SKIP0 and NOT_RUN0. A subsequent receipt classification confirmed every admitted preparation/index call drained and no expected baseline failure was a fixture timeout or infrastructure failure.

The original raw7fb baseline first failed compilation before runtime on Swift's ImplicitStrongCapture diagnostic. Its50 pair cases remain NOT_RUN. Exact error, commands, inputs and resource admission are preserved. The separate one-line f181 baseline makes the already-strong owner capture explicit using Task { [self] in }; the identical declaration is in the candidate. No compiler warning/error flag was removed or weakened. COMPILER-BASELINE.md contains the original surrounding closure and provenance.

## Actual product repair

Exactly two product files changed:
- Source/UI/iOS/Managers/BootstrapManager.swift
- Source/Otzaria/Features/Settings/OtzariaLibraryUpdateView.swift

Each caller now cancels only its own captured parent Task. The original adapter already cancels only its invocation's captured preparation child through withTaskCancellationHandler. Removing redundant process-wide cancellation prevents an idle or unadmitted scene from cancelling another scene's DB/corpus preparation or unrelated optional search operations.

Both callers reject cancellation before admission. Bootstrap retires its existing UUID on terminal success/failure without clearing a newer task. Settings admits queued progress only for the current install UUID and retires that progress authority on cancellation/completion while retaining its resource owner until the original operation drains.

The full original adapter, models and update policy are byte-exact. The original selected-source/manifest checks, reader-resource lifecycle, exact preparation discard, and non-cancellable database/paired promotion, activation and rollback remain in place. Current valid Hebrew progress is preserved. Cancellation during committed publication does not manufacture rollback or completion.

## Exact source bindings

| Product file | Final SHA256 |
|---|---|
| BootstrapManager.swift | 4b3970fef94f04d6f42e99b1510017191b9f1d11ecf5eba9e33ee8898907a536 |
| OtzariaLibraryUpdateView.swift | c74c2d2ab01321f0bbfcb2fefe61a07b370637ab50a7fa782c537e5648d61a41 |

Full two-file delta against7fb: PRODUCT.diff.
Native input manifest: Tests/HQ/updates/cancellation-owner/source-inputs-capture02/INPUTS.json, SHA2562641912f3943fee1a1f69eab23b0a29b970a639b749295cd862c09d0d41a1542.
Native result: native02/native-attempt02/RESULT.json, SHA256d019e5c1e657f039db173f0169df3540aa7a349225e56e5b036ad3e678a4ab4c.
Native source and one-line baseline are both published independently; this proof-only commit does not retroactively change the executed source.

## Execution and resource custody

Native02: 2026-12-06 21:27:20.126711–21:27:35.482747 UTC,15.35584975s for the complete serial pair. Supervisor closed at21:27:35.549986 UTC, owner37246/child37267, original leaseee9deaa0595cae99bdfa6178 terminal exit0/estimate0/childnull.

Fresh admission measured25,977,266,176 free bytes against4,966,055,936 required, including0.5GiB component growth, unchanged4GiB OS margin and the actual128MiB root provider-custody peer. Reclaimable RAM5,616,222,208 bytes exceeded the1GiB component forecast. The checked ps-comm inventory returned0 and found no active compiler; the foreign xcodebuild34713 was recorded and preserved. This is a point-in-time resource observation, not a claim of host exclusivity or app performance. The old R03 invalid-pgrep admission limitation is not reused here.

Original failed native01 also closed its own lease; no runtime cases executed there. Both exact supervisors, source packets, compiler commands, diagnostics, case logs, binaries, small fixture data and terminal lease receipts are retained.

Complete archive: NATIVE-RAW-EVIDENCE.tar.gz,928,697 bytes, SHA256e3a8d385667540a5083a0e0fb5eaf04c3ce41cb8c353cf3aa0e9b94425f5aae5.
Manifest: NATIVE-RAW-MANIFEST.json, SHA2564fbfdf1ecb8684c4d0d53dbdf3fccaae5a3e52bfa0c0fcabfa8d5ba1e62cf5ca.
It contains344 original files /3,537,981 logical bytes and was freshly read back on Mac1, then streamed through the pinned SSH relay and byte/mode-verified on Mac2. Regenerable Swift module caches alone are excluded. No original source, evidence, database or cache was deleted. Full metadata-restoration/deletion eligibility is not claimed.

The optional original encrypted Development Archive upload/readback reached Sentinel's30-second tool timeout. A fresh pinned-SSH process inventory confirmed no owned archive helper remains; the wrapper produced no terminal readback receipt. Remote custody is UNVERIFIED, no upload was repeated and no source/evidence was removed. ENCRYPTED-ARCHIVE-STATUS.json preserves the actual tool failure and process observation. Git retains the complete exact archive, so the native proof is durable and unaffected.

## Scope and remaining gates

The component compiles the whole original Bootstrap and Settings files, unchanged adapter, real original release/manifest models and update policy, exact original Core progress/BackendID declarations, and the source-bound original exclusive-resource method. Read-only Task accessors are appended to copied caller files for deterministic draining. Controlled network, storage, engines and remaining host members are explicit boundaries. The actual original manifest decoder/policy executes against owned tiny fixture files.

This establishes caller/adapter task ownership and observable state behavior. It does not establish a real production DB install, live network transfer, native search engine, signed App Group, iOS navigation/rendering, full app or TestFlight. The broader Books Updates task1220539610434045 and original full-app gates remain open.

No accepted downloader, original recovery-owner, policy15, full-v40, native engine, G4/G5, menu or Study suite was replayed. Frozen app source7fb/cfd and the original SDK producer/controller were untouched. Root owns review/integration into the next product candidate.
