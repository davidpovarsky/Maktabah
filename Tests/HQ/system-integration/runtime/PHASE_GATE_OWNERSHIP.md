# Native system surface phase gates

## Scope and source

- Task owner: ChatGPT `/root/apple_surface_research`; integration owner: `/root`.
- Isolated branch: `codex/system-runtime-gates-20261130`.
- Base: `6ace315b2d33a640e322146fdf275aefb80d0470`; initially clean.
- Actual maintained upstream HEAD verified before this work: `4203de5fd77beb119e5826e039be1a61325f7be0`.
- Merge base: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.

The original release matrix remains unchanged: 134 UI cases and two separate
oracle executions across its existing configurations. Additional system surface
acceptance runs on its owned production iPad, after the real full-v40 installer
and before its same-container Release upgrade. It uses the already-built original
Debug app and original hosted/UI XCTest targets; it performs no second app build.

## Ownership and minimal integration

| Paths | Ownership | Necessary change | Validation |
| --- | --- | --- | --- |
| `Tests/HQ/system-integration/runtime/**` | Downstream | Phase selection, genuine input orchestration, language/resource/provenance admission, focused result verification | Portable policy/negative controls; actual SDK qualification separately |
| `Maktabah-iOSUITests/SystemIntegration*.swift` | Downstream | Split read/write negatives; exact identity and Hebrew labels; real OS actions; independent state restoration | Actual SDK closure; later genuine native execution |
| `Maktabah-iOSNativeTests/SystemIntegrationRuntimeInputTests.swift` | Downstream, additive | Read original coordinator/catalog/navigation/text owners and export immutable inputs independently of Intent/Spotlight outputs | Original hosted XCTest target and strict hosted verifier |
| `Scripts/CI/run-faithful-production-release.py` | Downstream existing release owner | One conditional focused phase call after original installation, before Release upgrade | Preserve original matrix/installer/Release commands and failure behavior |
| `Scripts/CI/runtime27-release-stages.py` | Downstream existing orchestration owner | Add the sum of the phase's existing native bounds to the original production budget | Main-only 7200 seconds and original per-case deadlines remain unchanged |
| `Scripts/CI/verify-runtime27-release-gate.py` | Downstream existing release gate | Require exact additional phase evidence when shipping targets declare the capability | Missing/wrong phase, backend, language, source, product and actual test failures reject |
| `Source/ChavrusaText/SystemIntegration/Targets/targets.json` | Root integration owner | R5 has the two original UI dependencies; root inherits them into earlier phases once | Deterministic existing project generator |
| `Maktabah.xcodeproj/project.pbxproj` | Root integration owner | Existing synchronized groups own new tests; no duplicate explicit membership | Reviewed generated diff; original app/extension settings retained |

No application implementation, original renderer, provider, storage owner, test
result, corpus, or source response is replaced. Root authorized these exact test,
controller and membership seams on 2026-11-30. Root retains canonical phase merges.
This branch does not edit the target manifest or PBX.

Root separately authorized the minimal source-labelled Spotlight metadata
correction while reviewing the actual three-engine input plan. Product commit
`f41980750549b9ab5b76e5976ec5bd16cc3509b0` changes only the existing projector,
sink and focused controls. Evidence commit `84c538ea38194dc2b74af131e926e44984e250d7`
retains exact Apple SDK/component results, with native system executions zero.
Original item IDs/catalog titles/locators are unchanged; old cache payloads
remain readable and source-language metadata causes an incremental reindex.

## Execution plan and honest boundaries

1. Preserve R1 requirements; derive R2/R3/R4/R5 from the actual target manifest.
2. Export original inputs for Otzaria, legacy Sefaria and embedded Sefaria through
   the real app-hosted owner. Bind source revision, actual installed executable
   and resource bytes, original native installation, language and source text.
3. Run R2 read and invalid-read independently of R5 mutation intents. Run Action,
   Spotlight and Share only when their shipping targets exist. Never skip an
   expected phase/backend because its original provider is unavailable.
4. Use actual AppIntentsTesting system dispatch, Safari's native activity sheet,
   SpringBoard Spotlight and the original editor/store. Keep passive DEBUG
   selection evidence and genuine UI hierarchy/screenshots. Restore favorites
   through original public actions, never by editing SQLite.
5. Verify each xcresult with the existing zero-skip/declaration verifier; retain
   original native logs and attachments. A source/SDK preparation PASS is not
   native system acceptance.

At preparation start, native system surface executions are **zero**. Existing
unsigned device extension builds do not supply a simulator application or runner.

The integration owner must give each later-phase production workflow a job
envelope covering source restoration, the original production budget, the
calculated additional phase budget, and artifact retention. The source-bound
controller does not change R1's workflow timeout. Optional MP4 recordings stay
in the original separate captures artifact; mandatory raw results, screenshots,
hierarchies and input witnesses remain in the main evidence artifact.
