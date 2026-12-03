# OTZ-FINAL-03 — Menu/Scene and guided-tour native repair

Base: `1642d47a25b9ea34d6743b71fad3f046654dcbc4`.
Product: `29216d35c3250130abbb9b0592cb4fadd40e0615`.
Phone test registration: `f568b9b5de46c254c324cdceff540fc877e6d4b9`.
Branch: `otz/final03-menu-nav-20261203`.

## Actual changes

The original guided-tour panel explicitly moves VoiceOver focus to the current instruction or blocked message, with a task bound to step and text. The original search keyboard responder remains separate. The root coach now defers to the original Inspector coach whenever the actual same-scene live Inspector witness is visible, including awaiting-user and blocked phases. The read-only session property rechecks original surface identity, foreground and mount state. No new observer, registry, action engine, editor or guide engine was introduced.

The new native test uses actual `XCUIDevice.shared.voiceOverService`, current spoken focus, real tap/doubleTap, original guide receipts, Hebrew/English labels and the original search keyboard. The two original study guide cases additionally require one coach after manual Inspector opening and after the original Inspector receipt retires. Peer source review found no concrete blocker; it grants no runtime PASS.

An actual old registration bug was found by the original verifier: the phone guide method was declared on the base suite, but the matrix routes only `NativeRoutingPhoneAcceptanceTests/` to phone and intentionally requires a direct declaration. The unchanged phone method was moved into the existing phone class; its original same-file journey helper became fileprivate. The validator, expected assertions and matrix were unchanged.

## Actual Apple SDK result

Final job `job_f024bb11548f`: Xcode27A266a / Swift6.4, actual iOS27 arm64 Simulator SDK and installed Apple XCTest overlay. Complete original UI target: **46 real source files, exit0, 0 errors, 1,599 warnings**. This is not a zero-warning result.

Original Guide6 declaration gate: **DECLARATIONS_MATCH**, six unique exact cases. `APPLE-SDK-RESULT.json` and `GUIDE-SELECTION-02.json` are actual receipts. Final compiler log SHA256: `f6bdee0eebcb090a66d6a18f017bc21865d08caf4f178763e878fcc1ee0563b9`.

The first successful 46-file result on29216 is preserved. SDK typing was repeated only after the phone declaration source changed. The earlier two setup failures are preserved: omitted installed Swift XCTest overlay, then two omitted production files already present in the original UI PBXSources phase. No target membership fix was needed. The original full44-file declaration scan exposed the phone failure; the corrected scan uses the complete changed file, while the other43 inputs are unchanged and the full final46-file target was Apple-typechecked.

**Actual app build, Simulator/VoiceOver gestures, system menu execution and physical acceptance remain NOT_RUN in this worker.**

## Original Guide6 runtime selection

`GUIDE-ACCEPTANCE.json` binds six selectors to the unchanged original runner and verifier. Five route to the11-inch iPad and one to phone. The new VoiceOver selector plus two changed study selectors are separately identified. No Native116, Release114 or Release136+2 count was rewritten.

With a qualified same-source original app/test build, normal miniTest10 prerequisites and a fresh owned original artifact destination, run the existing matrix using the JSON selectors:

```python
import json, os, subprocess, sys
from pathlib import Path
plan = json.loads(Path('docs/hq-integration/20261203-final03-menu-nav/GUIDE-ACCEPTANCE.json').read_text())
env = dict(os.environ)
assert not env.get('FAITHFUL_RUNTIME27_MANIFEST')
assert not env.get('FAITHFUL_RUNTIME27_RELEASE_MANIFEST')
assert not env.get('FAITHFUL_RELEASE_XCTESTRUN')
assert env.get('VALIDATING_BASELINE') != 'true'
env['FAITHFUL_DIAGNOSTIC_CASES'] = ','.join(plan['selectors'])
subprocess.run([sys.executable, plan['runner']], env=env, check=True)
```

This original runtime command has not been executed here. Original Guide9 unit evidence cannot validate the changed coaching UI.

## Original Menu native gate

`ORIGINAL-MENU-NATIVE-GATE.json` lists the exact original six hosted Menu tests and six visible system-menu UI tests. `Scripts/CI/runtime27-hosted-source-inputs.py` requires the current `build/hq-stage2/result.json` with `SIMULATOR_BUILD_FOR_REAL_UI_PASS`, original `build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app`, admitted original SDK, actual native XCTest host, owned SDK-matched13-inch iPad and verified full-v40. Keep normal production bootstrap, `OTZARIA_SYSTEM_MENU_NATIVE_ACCEPTANCE=1`, fresh UUID workspace and original zero-skip/result-verifier requirements. No substitute native host was created.

Full-v40:4,355,063,808bytes; SHA256 `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`. Reuse the existing verified corpus and preserve the active Google reader run.

Original input bindings rechecked: `Tests/HQ/study-layout/full-v40-preparation/BOUNDED-DATA-HANDOFF.json` SHA256 `21dbf54db6362c3d93aa81cfdb57c1fc480ecdb6694079fcdb3ba1e4676f8224`; original `docs/hq-integration/wave2-20261127/reader/perf-natural-target-batch01-recovered-v40/DISCOVERY.json` SHA256 `efd18aad0afa12b31355c5b449bc96cec3c2a0249bfa48e6286935859a73c01e`.

Menu6/UI6 remain NOT_RUN. A small synthetic host cannot establish whole-app corpus, focused-window, lifetime and system-menu behavior.

## Retained18/18, with no identical rerun

Exact original receipt: `docs/hq-integration/20261202-pro01-menu-public-invocation/receipts/CALLER-RUNTIME-01.json`; SHA256 `aa0cdd627e2c670750909bbd2a44a3dc5095dcb04060f430795e8ca36cbf8f7d`. Evidence carrier `8a7db9c91a7b1766dea1f69b75353683fbd6f6a8` records nine Menu and nine Spotlight controls. Menu source `ff518e79db54cb7dc7df50930cad91f3859d92c1`; Spotlight source `d85f464760befbe1a9444790e5c7547f73ae746e`.

`RETAINED-18-SOURCE-BINDING.json` confirms both exact current caller hashes, all three original accepted host-contract files, both original composition helper bodies and the reserved receiver signature. Every comparison matches. No18 controls were reexecuted. Their original fixture explicitly uses synthetic native observations; it does not establish original receiver execution, UIKit or system delivery.

Original Guide engine remains unchanged, SHA256 `8e02c43fe534d2f703be0539a6b910bb99759b140966c1ea560654fc41669ad4`. String Symbols81 and the other native/release matrices remain separately source-qualified by root; no result was reclassified here.

## Legacy N/P/I/U review

Read original tasks and handoffs N1220548885571611, P1220548879767958, I1220548822513071, U1220548967133104 and current inbox1221124574832560. N/P's exact scene/lifetime authority, retained original Core guard and frozen-v1 legacy delegation stay in the original graph. The composition retains one shared ActionExecutor. Both public-v2 and legacy parser bytes are unchanged; portable parser suites were not repeated.

I's source/locator/version/loaded-hit acceptance stays with the original reader/search owners. Cold selectedHit/cursor remains rejected when the cold Core contract cannot supply it; no guessed locator/fallback was added. Existing native loaded-hit/page continuation remains owner-backed.

U's source inventory and old HID/window outcomes were treated as dated evidence. Static inventory and route presence are not native acceptance. Native116, Release and Study gates, including physical requirements, were not marked PASS from this SDK result. The initial narrow guide scope was coordinated in the current inbox before edits.

## Custody

`APPLE-SDK-EVIDENCE.tar.gz` retains67 hash-bound payloads plus manifest: actual source versions, all raw compiler attempts, original selector failure and corrected selection, commands and results. Bytes941,865; SHA256 `59182d3a119d410b442083b70968f24a2273207e4ff42e6b34f2241561b4eaab`. Mac→Google transfer and all67 payload hashes were verified.

The first encrypted upload quota403 is preserved in the packet. The final closed bundle completed original archive-object encrypted offload and readback with VERIFIED_OFFLOAD_OK, recorded in `ARCHIVE-RECEIPT.json`:

`dev_archive_crypt:evidence/Maktabah/otz-final03-menu-nav-20261203/f568b9b5/final-apple-evidence-f568b9b5.tar.gz`

No source/evidence was deleted. Warm ModuleCache was temporarily leased to the peer Spotlight worker for one original component SDK check; it is excluded from immutable evidence.

Conversation `conv-a17972e58b3f4b00815952b2d4f3f805`; agent `agent-9cfe628a7d434a29944cf9cbcd0c11db`; run `chat-d0cefc7d48fc482191d2a87eb45e0498`. Root owns normal intake/publication; release owner remains UD-G7 1221057340948111. No competing upload, Bundle ID change, new account or key.
