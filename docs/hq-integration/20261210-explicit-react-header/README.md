# Original React explicit module diagnostic evidence

This record accompanies ff95e75b8b339cc4a86b21af67771416b76b94cb and retains actual control output and compiler commands before the owned diagnostic caches are archived. It does not establish complete application build, runtime, UI, archive, signing or TestFlight acceptance.

## Observed correction

The original full application compiler failed when generating the explicit ExpoModulesCore PCM because _DarwinFoundation1 was not provided. That generated PCM invocation did not retain the VFS overlay used by the application importer. The correction places the authenticated canonical original React header directory before inherited copied include directories in OTHER_SWIFT_FLAGS. It retains the VFS overlay, original React Release ABI flag and native explicit module scheduler. No framework, module map, SDK or product source bytes were replaced.

## Retained evidence

- helper-controls01/tests.log and RESULT.json: all 22 helper controls passed.
- helper-controls01/baseline-new-control.log: the new include-order control fails against the unchanged 61b6542 helper, showing that it detects the regression.
- target-import07/*-command.json: exact Swift driver argv retaining the original application importer search paths, module maps, C++ interoperability and explicit module settings. The action typechecks the existing original Expo import probe; output and caches are isolated per case.
- target-import07/baseline.log: original search order fails with the same missing _DarwinFoundation1 error.
- target-import07/canonical-first.log: canonical React include precedence succeeds with exit 0 and no compiler errors. Raw warnings remain.
- manifest.json: SHA-256 and byte count of every retained raw artifact plus source and original input receipt identities.

## Reproduction scope

On the authenticated original Mac preparation, pass the JSON command arrays directly to subprocess.run after choosing fresh owned output/cache paths. The paths deliberately record the actual machine layout. The retained probe.swift is the same existing original probe referenced by both arrays. Diagnostic PCMs must not be seeded into release caches or treated as product acceptance. The combined release source requires a new authentic native-input receipt, a full original HQ build, and all required native, UI and distribution gates.
