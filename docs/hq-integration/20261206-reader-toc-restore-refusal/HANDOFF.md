# Refused backend restore preserves current TOC ownership

## Final source and outcome

Source `158866492d2fc9776edbb36b8c6d48fdeffb8160`, branch `otz/reader-toc-restoration-e4c21e0a`, extends durable-restoration proof `f751b9ad09e3ad338f26aca6f5515fe3ff91c980`. The final complete eleven-file product diff relative to accepted7fb is in PRODUCT.diff.json/gz; the narrow two-line correction relative to f751 is in REFUSAL-DELTA.diff.json/gz. Both wrappers preserve exact raw diff bytes.

Parent source review found a real refusal edge before integration: beginMacBackendRestore seeded a new saved preference before beginMacBackendContent rejected an invalid decoded book/locator. Because that rejection happens before adopting the decoded book, the previous live reader remained active while its selected preference had already been replaced. Original valid-route21 did not cover this refusal; its passing result was never represented as coverage of the newly discovered edge.

The correction copies the exact existing content-entry predicate before the restore seed, with only the local expression locator.map changed to state.currentLocator.map. It requires a book backendLocator and, when a separate locator is supplied, matching backend and work. Optional missing locator remains valid. The source driver proves this is the only original pre-adoption return and the next original statement is currentBook = book; later nil returns happen after adoption. The original beginMacBackendContent, legacy restore, state/TOC/provider implementations and all prior predicates remain byte-identical.

## Actual new verification

The new matched pair ran on Mac1, genuine Xcode27.2 (27B52), Swift6.4.2 and macOS27.2 SDK, from21:34:55 to21:35:25 UTC on6December2026. Each variant compiled the complete previous43-unit original/source-extracted closure with the same Swift6 strict-concurrency, warnings-as-errors and explicit fixture-only iOS selected-setter projection. Both compile outputs were empty. Baseline compile15.358s, candidate12.269s; runtimes1.070s/0.981s.

| Proof | Baseline | Candidate | Runtime attribution |
| --- | --- | --- | --- |
| New refusal-only controls:93 | 57 PASS;36 preregistered expected FAIL | 93 PASS | Fresh native04 |
| Previous actual valid backend route plus namespace health:21 | 9 PASS;12 expected FAIL against original7fb | 21 PASS | Native03 retained unchanged; no replay |
| Previous unaffected controls:270 | 147 PASS;123 expected FAIL against original7fb | 270 PASS | Source-bound native02 observations retained unchanged; no replay |

The93 new controls cover each of the3 providers, both an already loaded current selection and a pending one-shot restore, and each of3 original refusal conditions: absent backendLocator, supplied locator with another backend, and supplied locator with another work. Each checks rejection, identical actual current book/content authority, byte-semantic exported state, unchanged original TOC/navigation/provider scheduling, and preservation of the previous current or pending owner when loading resumes. Three fresh isolated SQLite/provider-continuation health controls complete this run.

No combined fresh384-control run is claimed. The original native02 FAILED result, rejected wrong-route18 executions, native01 admission HOLD, and native03 corrected-route history remain preserved in the prior packet. The new baseline is f751, where all durable-state features exist but the pre-adoption refusal bug remains. Its36 failures are independent of the original7fb feature baseline.

## Exact source and reuse bindings

PREPARATION.json verifies every inherited source unit against the original native03 archive, all current committed source blobs, the unchanged previous fixture/driver, the exact two-line guard substitution, original content method and legacy restore. PRIOR-VALID-EVIDENCE-REUSE.json separately references the retained21 and270 outcomes. Valid old inputs already satisfy the original identical content-entry guard, so its earlier evaluation does not alter those paths.

The full legacy @discardableResult restore span, including its attribute and boundary whitespace, remains968B SHA256 `097564911541cdf3a171956cbaba0b37f3819d71447596fa2726d35eae7dba18`. The full @MainActor beginMacBackendContent span remains1004B SHA256 `d44f715e1b148311637ba40616623b39a3171be69c36a615d3d48d7b562d7573`. The preparation also records declaration-only hashes; those intentionally exclude attributes/boundary whitespace and describe different exact spans.

The copied predicate is175B SHA256 `b8f9258b73e8c6948977bf74e27b7740c6b729b293a20fdb308446a2d5007f80`; the original predicate is162B SHA256 `47e61652d276cefaac9a8da4baf6a173ba68677d0b00d714a8e28ee24da812e9`. Only the documented13-character qualifier is added.

## Raw evidence and resource closure

- Actual result: SHA256 `8308a6a1208228111f3464031af0cf93a9c7b4d1549ecbc077ec226fe2dcf97d`.
- Preparation: SHA256 `d7c229543a1b7a127e6b9ec26b100b13fcdcac5d5b71686fe07aefed52b28276`.
- Immutable source packet:224,251B SHA256 `eddf3d26f85584227b0ff9cc6db71cd590f9b289ca9145938dd3e1aa77f8d654`.
- RAW-REFUSAL-EVIDENCE.tgz:2,775,328B SHA256 `7b329974fb780d17ab1004f79418dcaebf27f3a7e6beb0ad437da58a3745ac32`;130 entries, exact original inputs, commands, logs, observations, binaries and owned SQLite fixtures. Every archived entry was reread and verified; only reproducible module caches/compiler temporary files/Python bytecode are excluded.
- Actual Sentinel job:`job_a800faf6f5d1`, exit0.
- Lease:`6f7f70ad173827381a4cbe29`, finished21:35:25.934247UTC, exit0, estimate0, childnull. Owner40044/runner40052 confirmed absent before archival. Closure SHA256 `e5d566990d9f24c1d18e60047ac02ed4d4676a0857a273cfa3da57f9f03bf562`.
- Fresh admission recorded20,875,808,768B free against4,831,838,208B required (0.5Gi own+4GiOS);5,233,524,736B reclaimable RAM against1Gi; actual peer/native/compiler lists empty. No foreign process change or global Xcode selection.
- Native workspace:`/Users/m1/builds/otz-toc-restoration-refusal-native04-e4c21e0a`. Source owner:`/Users/m1/builds/otz-reader-toc-restoration-e4c21e0a/source` on Mac2.

This is exact-source native host component validation with the original explicit UI/provider/catalog boundaries. It grants no mounted UI, actual provider-network execution, full application, physical cold relaunch, Study22, signing or release acceptance. Full application/observer/native gates remain with the build owner. Recipe review resumes on the authentically recovered Nov29 source; later derivation/capture will bind to the final root-provided freeze.
