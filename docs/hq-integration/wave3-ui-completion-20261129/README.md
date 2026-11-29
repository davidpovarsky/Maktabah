# Integrate retained TOC and Book Info with current Inspector

## Source composition

The baseline is `f6156008f1095986fefe3b619dd5936df0d72aa5`. The current original-owner Inspector completion and qualified TorahInspectorKit pin are retained. This change composes the retained TOC field/parent lifecycle and Book Info setter/sheet owners into that source. The application requires the companion Library integration commit `2d35e79e70cc84a8c64a9a53013dcb76249f8432`. No SDK revision or lockfile changes are included.

Six shared files were merged against their historical common preimage. Twenty-one conflicts were resolved individually; `SHARED_CONFLICT_RESOLUTIONS.json` records the blocks and decisions. `INSPECTOR_PRESERVATION.json` verifies all twelve existing named Inspector functions in Session and Composition occur byte-for-byte in the result. The fifteen nonshared sources and their exact intake hashes are in `NONSHARED_SOURCE_INTAKE.json`. `PRODUCT_MANIFEST.json` covers all twenty-three product files in this change.

## Ownership and upstream review

Custom services, publications, bindings and presentation adapters are under `Source/ChavrusaText`. Original application owners continue to publish state: the original TOC field, original navigation mode and Book Info setters, and existing original Book Info sheet. No parallel screen or search algorithm is introduced.

| Existing upstream connection | Delta purpose |
| --- | --- |
| `Source/Features/Reader/iOS/Toolbar/iOSTOCView.swift` | Observe the original field lifecycle and attach the downstream query adapter |
| `Source/UI/iOS/Managers/iOSNavigationManager.swift` | Fixed weak TOC mode publication and original Book Info setter observations |
| `Source/UI/iOS/Views/iOSMainView.swift` | Bind existing column visibility and original Book Info sheet to downstream publications |
| `Maktabah.xcodeproj/project.pbxproj` | Register seven new local adapters and three companion Library files in the original iOS target only |
| `Source/Localizable.xcstrings` | Add one English/Hebrew TOC query accessibility label |

The ReaderHost coordinator and pager changes are downstream. The project edit has forty additive lines and its exact inverse restores the original bytes. The catalog adds one key; all 794 prior entries and original bytes are preserved. Future upstream syncs should review the three original UI connection points and explicit project membership. The separate Wave 2 owner observed upstream `4203de5fd77beb119e5826e039be1a61325f7be0` and common ancestor `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4` on this date; no upstream merge is attempted here.

## New actual validation

- Apple Xcode 27.0 / Swift 6.4 parsed all twenty-one composed Swift files for arm64 iOS 27 Simulator: exit 0, empty diagnostics. Exact inputs and invocation are in `APPLE_PARSE_RESULT.json`.
- Actual Apple OpenStep plist parsing and target-object validation found each of the ten added app files exactly once in the iOS Sources phase and in no other Sources phase. `PROJECT_MEMBERSHIP.json` and `HOST49_STAGE_RESULT.json` record the result.
- Apple Swift 6 typechecked all forty-nine Host package files, including the two retained Library and two Book Info additions: exit 0, empty diagnostics, about eleven seconds. `HOST49_TYPECHECK_RESULT.json` includes all hashes, reused binaries and command. Reused ActionCore/UIRouting binary inputs were checked against 103 identical baseline source files before use. New cache consumption was about 53 MB.
- `git diff --check` is required before committing.

This is source composition, syntax and Host-module validation. It is not a full application build, current UI/native acceptance, archive, signing or TestFlight result.

## Prior evidence and remaining gates

Retained Library 35, Book Info service 23 and combined Library/Book 26 controls remain evidence for their exact original source and scope. They do not become current application acceptance by being copied into this branch. Retained TOC runs contain 82 individual candidate passes across attempts, but the final controller timed out before completing all five baseline and four omission controls. Its full control gate remains open. The source intake and conflict ledger make those distinctions explicit.

Final integration must include the companion Library commit and coherent original SDK closure, run the existing complete Xcode-membership verifier, and build the actual application. Reproduce remaining native failures on the exact final candidate before diagnosing or fixing them. Historical Native116 evidence is not current-source acceptance.

TestFlight remains gated by the authentic owner-review verifier and the full Release114 plus two separate oracle executions. The release verifier requires the exact candidate/dependencies (or its bounded documentation-only descendant), a successful authorized workflow, recent complete authentic xcresult/data/binary evidence, and every manifest configuration. Both iPad sizes include `FaithfulReaderUIAcceptanceTests/testNativeVoiceOverSpeaksRealOverviewAndPaletteControls`. The retained independent fixture and matching-toolchain evidence report Apple's navigation Code 3; `PROJECT_BOARD.md` preserves the physical-device requirement. The current producer is simulator-oriented. A separate device screenshot or Native116 pass cannot replace the genuine speech executions or the same-run artifact contract. No test, manifest, gate or approval signature was changed here. Root owns physical-device availability and release admission.

The private typed Library query route is subsequent coordinated work; it is not claimed by this baseline composition.
