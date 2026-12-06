# Exact Study derivation input closure

## Change and purpose

Source commit `15e21f9990656108f754bbf381ab201b1d9ae6ae` changes only
`Scripts/CI/reviewed_selected15_vendor.py`. Its literal
`LOCAL_RELEASE_INPUTS` retains every existing entry and adds the exact
27 inputs consumed by the reviewed original-provider derivation admission:
3 runtime files, 6 producer/custody files and 18 committed execution proof files.

The original application vendor transition and source preparer still derive
the ordered provenance list. Their actual result contains 115 distinct inputs.
Removing the 27 additions reconstructs all previous 88 inputs in their original
relative order, including the already accepted glog producer. No input equality,
physical-source, original recipe, provider, observer, native or UI gate changed.

## Immutable closure actually checked

The finite closure was inspected against reader commit
`129ac4bcac7c3e79f44c0271186faedd109b71a0`, whose genuine original three-stage
derivation used application source
`8e7f12845a3880c773a8245988d43c6ad681f9c8`.

All 27 declared files matched the verifier's actual constants and their immutable
Git objects and physical bytes. All 24 producer/proof records matched the
committed contract's exact byte counts and SHA256 values. The three STDERR
records remain genuine zero-byte files with Git blob
`e69de29bb2d1d6434b8b29ae775ad8c2e48c5391` and SHA256
`e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`.
No newline or placeholder was introduced.

The seven provider/test Git objects at the intake tip equal the actual derivation
source objects. Fourteen directly audited production/native/UI test files are
already covered by the original complete application trees and native test tree.
They were checked against the exact source-contract audit bytes.

Supporting-only `RAW-ARCHIVE-MANIFEST.json`, `DERIVATION-RAW.tgz` and
`HANDOFF.md` are deliberately absent from this runtime declaration because the
verifier does not consume them. The finite proof closure is fully listed in
`raw/closure03/CLOSURE.json`.

## Actual result and scope

Mac2 Sentinel job `job_93e771215afa` completed successfully at
2026-12-06 22:27:16 UTC; process duration 1.86 seconds. Its lease
`c65f67342d48d3f226ccaf39` is closed with zero incremental reservation and no child.
The exact closure result SHA256 is
`2683bde5974e27e795e4e651f4f557bb6e48c53ab283ea36dc2156436c6a75bb`.

This is a source identity and declaration proof. It does not rerun the original
derivation, the reader owner's negative controls, any earlier accepted test suite,
the source preparer, or any native/compiler/UI acceptance. Root must separately
accept the reader's final verifier controls, then publish the final bound source.
The original full source preparer must consume that exact final source and
rederive its exact ordered input manifest.

## Preserved refusals

Closure attempt01 stopped before imports, hash checks or a running lease because
the independently owned reader branch had legitimately advanced beyond the
reported immutable tip. Attempt02 pinned Git objects correctly but stopped on
an overly narrow audit assertion that only allowed paths under `Source/`.
The real original audit also includes the two already protected native/UI test
paths. Attempt03 uses the existing original application tree declarations plus
its original native test tree; it does not add a new application allowlist.
All original failure results, operational scripts and Sentinel output remain
in this packet.

## Integration

Cherry-pick the one-file source commit `15e21f9` and this evidence-only tail
onto the reviewed source. Do not inherit this branch's older prepared metadata.
Original `prepare-system-phase-source.py` is unchanged, SHA256
`a3c915da3018aff281fb30c1cd3df3737f0ffdcdd0ba49de326c681af340c821`.
The declaration file SHA256 is
`0ebc8d4b4169ecdfca6b6f397262fc1e330e299e936bc7ff81133980600201c8`.

The current app consumer remains `cfd745723ca6ed532b6c7b39e01c34c922bb42e1`
for product source `7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f`.
HQ09's failed result, generated inputs and warm DerivedData are retained.
No new app source was installed and no TestFlight result is claimed.

The original raw Git patch and declaration terminal log contain authentic trailing
whitespace. They are stored with verified lossless gzip encoding, described in
RAW-ENCODINGS.json. The initial publication format refusal remains preserved;
no receipt bytes or acceptance checks were normalized.
