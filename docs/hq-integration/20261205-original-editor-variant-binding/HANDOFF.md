# Three original editor application contracts

The consumer now selects a distinct committed application-source contract from the original producer's exact schema, configuration and platform. Debug preserves its existing contract path. No production contract, producer configuration, artifact, SDK revision, compiled-source map, ownership proof, install state or acceptance marker was changed.

## Closed selection

| Original variant | Schema | Configuration | Platform | Committed contract |
| --- | --- | --- | --- | --- |
| Debug simulator | 3 | Debug | iphonesimulator | Scripts/CI/original-editor-hanlin-application-source.inputs.json |
| Release simulator | otzaria.original-editor.production-input/1 | Release | iphonesimulator | Scripts/CI/original-editor-hanlin-application-source-release-simulator.inputs.json |
| Release device | otzaria.original-editor.production-input/1 | Release | iphoneos | Scripts/CI/original-editor-hanlin-application-source-release-device.inputs.json |

The producer owner must call the actual updated `producer_binding(config)` to obtain the full binding. It now includes configuration and platform as well as every previous source, archive, distribution, qualification, original-source, Hanlin-source, run, lock and Clang identity. The selector does not create or mutate JSON and never falls back to another variant.

## Source review

The preceding API review is commit f3e0937e6988b76cc7fc0768dc448865cc113253. Its runtime27_hanlin_source.py authentication remains b22cda992ade6530853397efff097d3de2360c04e04d49ef951c70b26c11068e. The helper after this change is 5f3d98e93ed3378d733cffa0c823c57cf029be8ae3e9a9ed18927e7eb3a9e242.

SOURCE-REVIEW.json records the exact AST comparison. Eleven existing functions, including the original API loader, mode validation, application selection, provider validation, full compiled-source verification and proof enrichment, are unchanged. All three original producer predicates and six of seven preflight predicates are unchanged. The seventh now checks the closed variant's exact path instead of the single Debug path. Reading retains the unchanged original physical-file, digest and Git HEAD checks, with additional rejection of duplicate JSON keys at every depth.

## Focused Mac validation

The exact new Release simulator selector control first failed on the preceding helper with “Missing exact shared application source contract selector”. BEFORE.json and before.stderr.log retain that actual red result.

The original focused test file then passed all 27 test methods on Mac1 in 1.159 seconds (1.292 seconds including process startup). AFTER.json and after.stderr.log bind the exact helper/test hashes. The controls cover all three variants, missing selected files, unknown/inconsistent selectors, duplicate selectors/paths/JSON keys, all six contract-path and contract-body interchanges, archive/distribution/run swaps, ownership swaps, same archive/run with a different variant, and the original UNBOUND contract for each variant. Existing whole-proof, source/API, mode, revision, physical file, compiled membership and provider checks also pass.

Command:

```sh
PYTHONDONTWRITEBYTECODE=1 GIT_ATTR_NOSYSTEM=1 /opt/homebrew/bin/python3.12 Scripts/CI/test_shared_editor_hanlin_application_source.py
```

These controls use clearly synthetic producer and installation fixtures. The API identity controls use real temporary Git repositories. No SDK installation, native compiler, framework acceptance, app build, simulator, signing or release is claimed.

## Integration sequence and remaining original work

1. Root may review the earlier API-only commit independently.
2. The SDK owner supplies three genuine original producer results, using this helper to generate three independently bound contract bodies. No null/UNBOUND value may be replaced with guessed evidence.
3. The execution-input collector addition is a separate successor commit. Root must take it only with both real new Release contract files; the original source preparer continues to fail if either file is missing.
4. Root combines the exact consumer, producer and generated-input guard changes, commits a new reviewed source freeze, runs the unchanged original preparer and full source admission, and only then continues the genuine application gates.

At this commit, the Debug production contract remains byte-identical UNBOUND (SHA256 6ee662a02a5bd8d09151e1353217bf6d9a1e478840e4bdd65b9a240faa0a9002). Both new Release contract files are absent. This is implemented consumer support, not a producer handoff or application acceptance.
