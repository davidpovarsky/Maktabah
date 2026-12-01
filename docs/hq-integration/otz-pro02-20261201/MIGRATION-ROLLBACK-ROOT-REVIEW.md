# Migration rollback integration — root review

Integrated original worker commit `31b158fa6f87c76a15f6c007d0c9bb0c5b115036` through `3d915d1668b93de2819d666463370b20d5f5171a`, preserving its history. The only product delta since 8b341699 is `Source/Otzaria/Storage/ITorahSharedContainer.swift`, SHA-256 `27fae35b4c7416f1669219486ffb0de20221e04e8036f51b527e469239a37390`. Native test source, Vendor, project membership and workflows are unchanged by this merge.

Root reviewed the complete 23,365-byte product patch and its frozen manifest. The publication helper hides the old payload before saving its identity, installs new identity before new payload, and restores old identity before old payload after an exception. Metadata directories are rejected before payload mutation. Backups use names outside ordinary staging cleanup and are retained if rollback or cleanup fails. Only a completed component pass is memoized. Public APIs, content roots, installed manifest schemas, validators and existing lock implementations remain unchanged.

The actual complete-source filesystem controls use ordinary Ubuntu UID 1000 and original built-in validators: baseline 7 PASS / 14 FAIL, candidate 21 PASS / 0 FAIL over seven scenarios. The single affected original successful-migration control also passed 1/1 with its exact original body preserved. Root inspected the selected-control method binding and source fingerprints. Historical 84 controls are not reported as a new whole-source run.

The real-v40 two-validator execution remains bound to its original c3d source. Its validators, helper region, hook region and all supporting sources are byte-identical in 27fa. This supports reuse for those exact unchanged validators; it does not establish whole-source or installed-UI acceptance of the new migration.

## Remaining interruption scope

A thrown publication failure is now rolled back and retryable. A killed process between hiding old payload and publishing new payload can leave a missing final payload with retained backups and staging. Current code can recopy a preserved valid configured legacy source on the next launch. It does not yet automatically recover when that legacy source is unavailable, and no-source memoization remains a precise follow-up. The worker's CRASH-BOUNDARIES.md preserves this limitation; a separately owned child-process failure experiment and bounded successor design are underway.

No power-loss/fsync durability, interprocess installer exclusion, rollback-failure recovery, Darwin runtime or installed-library UI guarantee follows from the seven executed scenarios. The inherited lock behavior is being reviewed separately; no unreviewed lock change is included.

Original same-source source79, planner1447, preferences29, full-v40 receipt and prior SDK receipts keep their exact historical boundaries. The next Apple whole-file typecheck must use 27fa rather than relabeling the existing c3d receipt.

## Subsequent current-source SDK result

The exact whole27fa file subsequently passed the original iOS and macOS SDK typechecks with empty diagnostics, job443793ec5f7a at21:42:26Z. See apple-library-typecheck-27fa/README.md and exact RESULT1556d26a. This is SDK typing, not Darwin filesystem or native app execution.
