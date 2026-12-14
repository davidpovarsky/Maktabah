# Ariel V4: original native-tab source intake

## Result

The source branch based on PR138 `0783d78a0c8042a1f301558862b6a00c6d875ac2` now adopts the existing owner-approved PR140 `f82a30e182bd86ff0c851a0ce1d8be62decf6494` tab behavior. It retires only the superseded `cc02ebaa897ad646e7b778ea1f3816e3aa211a3f` product/test delta. All unrelated PR138 fixes, evidence, package pins, project settings and source approvals are preserved. This is a narrow development source handoff; the active Codex release checkout was not changed.

The original bottom toolbar is restored to Git blob `875b36bd84ca95ec7525961eb0d12082b7902937`. The other six accepted postimages, including PR140's latest stronger native tests and its original handoff, exactly match that PR. The native TabView toggle is the original implementation already authored for PR140, not a new implementation.

## Mechanical acceptance

See `SOURCE_INTAKE.json` for complete before/after Git blobs, original patch hashes and timestamp. The old four-path delta reverse-applied cleanly. All six existing affected files then matched PR140's base `a367cbc450d6b0e9f3f3861fd13ac8b7ed01202b` exactly. The new six-path delta applied cleanly, and all seven final postimages matched PR140 (including the unchanged original bottom toolbar). `git diff --check` passed. The product/test changed-path set is exactly the six intended paths. No general branch merge or dependency update occurred.

| Surface | Ownership and change | Remaining validation |
| --- | --- | --- |
| ReaderNavigationChromeState | Existing downstream transient state, exact PR140 source | Original component evidence belongs to its immutable source; no new run claimed |
| iPadLayout and iOSReaderView | Existing native UI integration seams, exact accepted lifecycle/toolbar hooks | Full application typecheck and native geometry/interaction |
| iOSReaderBottomToolbarView | Remove obsolete downstream callback/menu only; restore original accepted blob | Native toolbar behavior with combined app |
| Existing native acceptance tests | Adopt PR140's stronger revealed-state dismissal and retained TextKit/locator/geometry assertions | Native tests NOT_RUN in this handoff |

The alternative of keeping both navigation routes was rejected because the owner's later instruction explicitly supersedes the More route. A second toggle implementation was unnecessary. No upstream sync or broad rewrite is included. Rollback of this single source commit restores the previous source branch; the older evidence and commits remain in history.

## Branch organization and release boundary

PR135 `a367cbc4` and PR136 `4e3ea1b7` are verified merged upstream coordination inputs. PR138's source branch and their release/integration branches still diverge. The selected seven files were compared mechanically across those bases before the intake; general PR135/136 branch adoption and the final integrated candidate remain with Codex. `CODE_ATLAS.md` is absent from the inspected PR138 and PR140-base trees; no atlas adoption is claimed.

The owner instruction was acknowledged in Asana stories `1221450350307015` and `1221450350896305`. Current conversation: `conv-d6a5d86b81754bb3adec6ba9b7762ceb`; root reporter `agent-5825c837e44b4244a90dcd86eebe1b4a`. Codex was notified through native message `msg-39c0484d22224e34a2c0a83066ab96a0`.

Full-app BUILD, native UI, physical iPad and TestFlight are NOT_RUN here. Original source-approval renewal, viewport/source-anchor/RTL/LTR/device-size scenarios and the original release gates remain open. Do not translate source equality or prior component passes into full-product acceptance.
