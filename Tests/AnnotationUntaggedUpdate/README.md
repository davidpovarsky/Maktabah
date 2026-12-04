# Original untagged annotation updates

## Change

An existing annotation that remains without tags must update its existing tree node after the original store publishes `.updated`. The prior single-update implementation updated only retained named-tag groups, leaving an untagged node's value and title stale and omitting it from the update diff.

The product change is confined to `AnnotationTreeBuilder.updateAnnotationInTagTree`. It preserves the nil-ID early return and delegates to the existing `performBatchTagTreeUpdate` implementation. The original batch implementation, helpers, queue, event routing, comparator, and book-group identity remain unchanged. This is the same single-to-batch delegation present in maintained upstream revision `4203de5fd77beb119e5826e039be1a61325f7be0`; the current branch's nil-ID guard is retained.

## Qualified execution

The actual same-host macOS pair is:

| Phase | Passed | Failed | Symbols | Compile | Runtime | Strict wrapper |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Original baseline02 | 224 | 35 | 0 | 0 | 1 | 1 |
| Candidate01 | 259 | 0 | 0 | 0 | 0 | 0 |

Both phases use the same 259 ordered, unique checks. Only the allocated product file changes across 20 immutable inputs; the other 19 inputs, all eight extracted original members, and generated Swift sources are exact matches. Compilation and runtime diagnostic files are empty. The launcher separately records the same Swift driver version line emitted by the compiler-version query.

The suite exercises 16 value/tag scenarios and the original nil-ID public reload route. Controls cover note edits and clearing, full annotation values, color/type, node identity, unchanged neighbors, whitespace and duplicate tags, tag addition/removal/reparenting, retained named tags, and a real named tag with the same localized label as the special untagged group. Every single-update result and diff is compared with the unchanged original batch route.

## Original implementation and boundaries

The compiler receives 12 complete original source files, including the complete unmodified-for-testing tree builder, original value/node/sort/change/event models, insertion helper, and Arabic helpers. The actual original Combine subscription, serial queue, full rebuild, single/batch event handlers, root accessor, and diff publisher execute.

Eight exact original members close the small component: two pure tag sanitizer functions, four annotation-default declarations, the original `hideMissingBookAnnotations` property, and `String.removingHarakat`. Their only surrounding declarations are recorded fixture shells. Symbols are generated with Apple's `xcstringstool` from the original annotation catalog.

Only `AnnotationStore.events/loadAnnotations` and `LibraryDataManager.getBook` are in-memory test ports. No original repository/store initializer or database method is compiled. Defaults are supplied and restored in the process-local volatile argument domain; the fixture does not write persistent defaults. This proof does not qualify database/import/CloudKit behavior, a mounted editor or UI, the application, SDK, physical devices, or a release.

The final pair ran on the same observed Mac2 host with an identical compiler binary hash, Swift/Xcode versions, SDK path, target and flags. OS framework binaries were not separately hashed.

## Retained preparation failure

The initial Mac1 baseline01 compiled successfully but trapped before writing cases. It is retained as an **unqualified fixture failure**, not a product RED result. The only fixture correction moved subscriber construction from the test main's inherited actor context into the nonisolated lock-protected recorder. Assertions and product bytes remained unchanged. The source-informed actor-context diagnosis has no captured crash backtrace: one bounded own LLDB attempt timed out, and no debugger retry occurred. A later read-only process check found no own debugger or component process.

The qualified baseline02 and candidate01 both use the corrected fixture. The unqualified archive, exact fixture correction, tool result and process-reconciliation record preserve the earlier attempt.

## Reproduce the component

On a separately coordinated macOS slot, run the existing original-source component with a new output directory:

```sh
python3 Tests/AnnotationUntaggedUpdate/run.py \
  --source-root /absolute/path/to/Maktabah \
  --output-root /absolute/path/to/new-proof-directory \
  --phase current \
  --base-commit IMMUTABLE_COMMIT
```

The runner uses one compiler job and a private module cache. It propagates symbol generation, compiler and runtime failures and rejects missing cases, duplicate names, wrong counts, or changed inputs.

## Evidence

`PAIR-QUALIFICATION.json` binds each retained input to the original Git base or exact candidate source, checks all original member slices and generated files, validates all actual case rows and exit codes, and records the whole-file inverse.

`receipts/native-pair.tar.gz` contains the frozen baseline02/candidate01 raw outputs, immutable original/test inputs, generated sources, commands, manifests, cases, results, and fit/start/after/strict-wrapper receipts. It excludes executables and module caches. `receipts/INDEX.json` records every member hash and the archive hash.

`receipts/unqualified-baseline01.tar.gz` retains the initial raw result, manifest, logs and original fixture. The original host artifact directory also remains intact. No old full application or native suite was rerun.
