# Original Reader legacy navigation ownership

Product: d1153ec6a0fa845c5482a0b32f249bcb51c016e9. Base: a0f057a10d761e55c83ce1bade129063503181ef. Branch: otz/reader-legacy-jump-9227dcfc.

## Defect and correction

The original detached jumpToPage/jumpToPart queries checked book, connection, database, archive, backend generation and adapter state but did not retain invocation ownership. An older query could therefore publish after a newer jump in the same book, or after a synchronous next/previous/identity navigation. It could also publish after leaving and returning to the same book.

Both actions now claim the existing ReaderInitialContentRequest through the existing original content owner before suspension. They validate that original request alongside every previous scope guard at the existing publisher, then finish that specific request on MainActor even when the query returns no row. No counter or alternate owner is added. The original synchronous publisher retires pending work only for an actual unqualified book and only when no validator was supplied. Qualified backend/render-mode publications preserve their token.

## Native evidence

The same ordered95 new assertions on Apple Swift6.4.2/macOS27.2 SDK: baseline02 69PASS26FAIL (compile0/runtime1), candidate01 95PASS0FAIL (compile0/runtime0). Each run created30 actual original detached Tasks and awaited all30 via Task.value. Both ended with zero outstanding query reads and setup errors, quiescent registry persistence, emptied disposable defaults and unchanged inputs. Three of37 bound inputs changed: exactly the allocated product files;34 inputs and the fixture are byte-identical.

The whole original navigation, Content extension, content coordinator, publisher/observed Reader declarations and model/registry dependencies compile. The test-only Task handle seam has an exact whole-method inverse. Controlled synchronous legacy query ports force completion inversion; no production owner is simulated. The checks cover both jump methods, all four old/new combinations, equal arguments, next/previous/fetch, latest-empty result, a newer initial reservation, original source refusals, book ABA, changed destination and reentrant original macOS publication. Entry and unvalidated qualified/nil-book token-retention controls remain green.

These are native component controls with explicit query/UI/provider boundaries. They do not attest actual SQLite query execution, mounted iOS UI, Study19+3, devices, corpus, app build, SDK, signing or release. The iOS-only publisher tail is compiled out in this macOS execution and is not claimed as tested. The common retirement hook and original request lifecycles execute.

## Preserved attempts and custody

The first baseline01 failed compilation because a new fixture constructor omitted the original required focusLocator argument; runtime was not run. Only that fixture call was corrected to focusLocator:nil, then the fixed95 inventory was executed against unchanged product. That failure, the initial existing-workspace admission refusal and whitespace check refusal remain preserved. No acceptance threshold was changed.

NATIVE-RAW.tgz holds all attempts, exact original/generated input bytes, commands, native binaries/logs and original mac_storage admission/lease evidence. RAW-MANIFEST.json records every member SHA/size and complete archive readback. Only regenerable module caches are excluded; nothing was deleted. The26 original runtime failures remain intact. Existing accepted large Study suites and the separate unit-mode95 suite were not replayed.
