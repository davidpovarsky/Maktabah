# Original Maktabah Hanlin root composition

This source-only integration follows the app callsite checkpoint `0467d713c9a618c689b982bc10e3cedce25a0da3`. It does not advance any gitlink, remote package requirement, lockfile, deployment setting, or release branch.

## One SDK graph

The actual `Maktabah-iOS` target now links its ten existing Hanlin products and the four required products `HanlinApplication`, `HanlinExternalBridge`, `HanlinExternalBridgeUI`, and `HanlinTorahTools` through one local package reference at `Vendor/HanlinSDK`. Existing product identities and framework links are preserved. The four former nested package references are removed, so the original HostContracts, Core, renderer, bridge and Torah contributor are compiled through the same root graph. There is no second SDK checkout or dependency graph.

All fourteen names are present in the exact observed intended PRO-03 root manifest at `7a3fe96d773d51a5d6339699599942cc658f27e0`. That observation is a source export check, not approval of the candidate, a facade compatibility result, or a new dependency pin. `HanlinApplication` supplies the original `AI_Hanlin` module used by the existing ChatSession/View.

## Original app and Core membership

The target includes the original corpus helper `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinTorahInstallation.swift` once in its source phase and original source group. The source itself belongs to the corpus lane, first committed at `b31a352cd12eef546c96a9254135c225f9dd466d`; this change does not copy or modify it.

`Source/Otzaria/Actions/Sources/OtzariaActionCore/Engine/ActionSourceTextContribution.swift` belongs to the existing `OtzariaActionCore` Swift package. Its `.target(name: "OtzariaActionCore", resources: [.process("Resources")])` uses normal source discovery without an explicit source list. The new Core file from `1b4378d4fb6c4acb34cf63e61d39d2ec0c11de06` therefore requires no app compile entry. It is deliberately not compiled twice.

## Integration dependencies and evidence limits

The retained `Vendor/HanlinSDK` gitlink remains `9bcdecfc829d446a773a78b249e894e204b1bcaa`. It does not supply this complete new root export and checked SDK/facade lifecycle. This commit is an integration patch for the isolated PRO-02 aggregate and must not be presented as buildable against that frozen gitlink. PRO-03 must supply the coherent original facade root, original bridge-host glue and checked lifecycle, and approve the final compatible pin. The observed root manifest and the existing original routing package both declare iOS 27; this patch does not alter deployment settings.

The aggregate also requires the original corpus Core and adapter commits above, the current source receipt follow-on where adopted, and the separately coordinated original Composition prepared-source ABI. Missing OAuth deployment configuration remains a truthful disabled external connection, not fabricated credentials.

Validation here is source inspection and `git diff --check` only: unique helper membership, one root package reference, fourteen product mappings, unchanged original source/package manifest and unchanged pins. No package resolve, build, native test, simulator run, or release has been performed for this composition by the author. Earlier component test counts do not validate this app graph. Parent owns focused native admission; only PRO-03 owns final merge and distribution.
