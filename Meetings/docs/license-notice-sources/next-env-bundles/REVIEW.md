# Exact Next env bundled notices

The two missing bundled-license texts for the observed `@next/env@15.5.29` implementation are now retained alongside its primary Next MIT notice. This is a targeted notice-text result for the 9,949-byte bundle SHA-256 `44e84a28e712bca30781e892e3e64d3aecdc46bef9d23b5b7f39bfa1fcef6baa`; it is not a reproducible-build or whole-distribution license approval.

The package metadata pins dotenv 16.3.1 and dotenv-expand 10.0.0. Root collected the original LICENSE member from each exact official npm archive and recorded registry/archives and SHA-1/SHA-512 integrity verification in `provenance.json`. No package was installed or executed. The independently read bundle exposes external require calls only to Node built-ins `crypto`, `fs`, `os` and `path`, and contains the recorded dotenv/expand implementation markers. The `@vercel/ncc@0.34.0` build-tool metadata remains distinguished from those external runtime calls.

| Bundled input | Declared license | Retained notice | SHA-256 |
| --- | --- | --- | --- |
| dotenv 16.3.1 | BSD-2-Clause | Original Scott Motte 2015 notice, 1,294 bytes | `74b629b24865e1e83c5277ee84590b7937644d6fd959d0c7bdce758676cd2ced` |
| dotenv-expand 10.0.0 | BSD-2-Clause | Original Scott Motte 2016 notice, 1,295 bytes | `3726b9470c3a6b54e1ebcc1d802d37089b5a5fc97273b52b2cee578a4421ec45` |

Primary version metadata: https://registry.npmjs.org/dotenv/16.3.1 and https://registry.npmjs.org/dotenv-expand/10.0.0 . The complete archive URLs, integrity values, exact member paths and license hashes are preserved in the provenance record.

The offline generator now checks each retained text against that checksummed provenance and verifies the currently installed container metadata, exact declared dependency version and actual bundle SHA before accepting the notice. Generation and `--check` both exited 0. The resulting 148-document aggregate retains both new bodies verbatim; their exact byte slices were verified separately. Prior aggregate/manifest/supplement bytes remain in `before-adoption/`.

The specific missing bundled-notice-text row for Next env is satisfied. The broader manifest still has eight review rows. Five are absent from the separately inspected historical standalone339531 artifact; the included sharp-libvips variants and the client-only attribution gap remain open. The new candidate must record its own actual inclusion. No license has been assigned to client-only from Next, and no partial sharp/source obligation is marked complete. The generated publication status remains `notice-and-artifact-review-required`.

Only notice generation and evidence were changed. No build artifact, dependency, product source, runtime configuration or public release was changed.
