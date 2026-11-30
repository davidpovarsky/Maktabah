# Exact SDK, Host and retained MiniApps source composition

The hosted SDK and current Host use Hanlin `9bcdecfc829d446a773a78b249e894e204b1bcaa`. The actual retained MiniApps producer is still `9565a9e4775901a4cee6f0402d7fd2978fab6612`. The old v1 verifier cannot express those distinct roles: it requires the MiniApps producer and consumer to match. Its original implementation and all historical reviews remain unchanged.

The new exact committed source contract admits one explicit composition. The complete SDK ownership receipt remains matched to the complete original Hanlin snapshot by the unchanged `validate_provider` predicates. Copies of both the SDK owner inventory and full Host inventory are projected to the three shared package roots solely for the unchanged shared-byte verifier. The original MiniApps verifier independently checks both complete 16-file Git inventories and the existing exact reviewed Picker hit-area insertion. The returned Host inventory still includes all 959 files and all four packages.

The existing `original_editor_shared_runtime.py` has exactly one import and two call replacements. Reversing those three strings yields original SHA-256 `2055d7087b8b46aa9203d3e1539948fb3e9e22099bba1c3da09841401b65b903`. No product Source, Vendor gitlink, Xcode project, native test, original SDK admission predicate or release assertion changes. These files are downstream CI integration.

## Actual mechanical evidence

On Oracle, 18 controls passed, zero failed/errored/skipped, in 4.113 seconds. They use genuine 9bc and 9565 Git objects and the exact complete 5,162-file snapshot retained from failed SDK source `65d60dfdcf876f0bdc529fcfdb19708d9b1e3f44`, run `46277782420`, attempt 1, asset `808918167`, SHA-256 `1f997b1fe7fae6715e80f752656d63f314cd2c9f3c3abfa67cdc85af07ecdc5c`. Its original SDK qualification remains failed. The fixture is explicitly a source-only Host repository, not a current app build. No framework or native tests run here.

The actual shared 943-file SHA-256 inventory matches the failed producer snapshot exactly; 4,219 other SDK snapshot entries remain preserved. Controls cover changed original source bytes and Git blobs, altered receipts/verifier, missing/additional Host files, missing/changed shared SDK files, relabelled source roles, further Picker edits, unchanged old route behavior and the exact three-line dispatch inverse. The missing-9565 control constructs a real bounded object store containing the 9bc commit and all four-package objects but no 9565 commit; original verification refuses it without lazy fetch.

## Caller prerequisite

Every caller selecting this explicit composition must hydrate the real 9565 Git objects before source verification, while leaving the current 9bc checkout and gitlink unchanged. A depth-one 9bc preparation is insufficient. Source validators do not fetch missing objects or rewrite source identities. Root owns that staging/workflow integration.

Actual hosted SDK qualification, authenticated private mirror, final product/NOTICE adoption, final app source manifest, original app/native suites, signing and TestFlight remain separate requirements. The source contract grants no new SDK or native acceptance and does not fabricate a 9bc MiniApps producer.

## Reproduction

Run `Scripts/CI/test-original-editor-hanlin-source-composition.py` with `--source-root` for these exact files, `--hanlin-git-dir` for a readable mirror containing both real revisions, `--hanlin-snapshot` for the exact failed65 source receipt and a new owned `--output` directory. All needed source objects must already be available; `GIT_NO_LAZY_FETCH=1` is enforced. The full private SDK snapshot is retained in its original private release and the isolated Oracle control directory, and is not copied into this repository.
