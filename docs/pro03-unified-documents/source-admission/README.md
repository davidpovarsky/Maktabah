# PRO-03: additive original Notebook SDK source admission

## Exact scope

This transition admits one original repository module at `Vendor/NotebookEditorSDK`, pinned to `718d21f2127c0b2e561f807f2ffed81f202e3ca8` from `https://github.com/davidpovarsky/notebook-hebrew.git`. Its reviewed application intake is `6f7a7915a5795d15df4895913ea10af27a310cd3` and its Vendor tree is `363c67e8ccbf79089c97581de9a605fe822ceafe`.

The original NotebookKit package tree is `cf66446c3feb4737d4ccdbf3824003e7783386e9`; NotesSyncKit is `a9ea1f7470b446d9daa61f6921dbb15584b2a290`. The original resource producer remains `Config/notebookkit-resources.sh`, blob `77da01acd4d37eb49bd0f7d1f0564127a38be10e`. No editor source, package graph or resource producer is copied or rewritten by this gate.

The source contract has `native_qualified: false`. It proves source identity and preservation; it does not accept an SDK, app, UI interaction, signed build or release. Earlier SDK/native receipts keep their original SHA, inputs and tested scope. A final candidate needs its own integrated source manifest and changed native gates.

## Preservation and current-source checks

The original public Hanlin verifier continues to require `HANLIN_REVIEW_TREE = 06073c9dc9cc80cfda2584ae152978deeefd8f04`. The constant is not replaced. The original semantic/Hanlin paths and their complete review data remain intact.

The new dispatch requires the separate exact Notebook manifest for descendants of the intake on either declared source or actual HEAD. An old declaration cannot choose an earlier verifier. The new route verifies:

1. Both declared source and actual HEAD have the exact new Vendor tree.
2. Removing **only** the `160000 NotebookEditorSDK` entry at its exact pin from raw Git tree bytes reproduces the original Hanlin Vendor tree byte-for-byte and by Git object ID. The complete leaf inventory independently confirms preservation of every prior entry.
3. `.gitmodules` is the exact old file plus the one canonical Notebook section. Duplicate sections, changes to old sections, alternate URLs, modes and uncommitted changes are rejected.
4. Every original regular Vendor file still has its original actual bytes and executable mode. Git index flags cannot conceal a changed file.
5. The materialized SDK is its own Git checkout with the exact original HEAD and canonical origin. Its two package trees and original resource script match the reviewed provenance. Every tracked SDK file is read and checked against its original blob and mode; missing files, aliases, unexpected nested links, dirty or untracked source are rejected. The checkout therefore must materialize its full tracked source, including the original manifests and resources.
6. The original semantic/Hanlin verifier runs against its frozen historical source through an explicitly bounded private predecessor context. This retains every original producer, physical source, metadata, build-input and evidence assertion. The predecessor result remains nested at its original source SHA; it is not relabelled as the new candidate's receipt.
7. Existing JS/native engine preparation still uses the original predecessor's reviewed paths and build inputs. The new SDK does not change an engine producer, reuse a native receipt for new input, or skip the original app preparation checks.

The new transition reports `new_metro_bundle_required: false` and `producer_inputs_changed_from_predecessor: false`: this Swift SDK addition changes no existing JS/native producer input. The nested historical predecessor keeps its original Metro requirement at its original source scope. That report field has no execution consumer in the current preparation scripts; their original exact-source/artifact recipe remains unchanged. Reuse of an already accepted identical producer artifact therefore retains its own receipt and verification, rather than acquiring acceptance from this new source-only contract.

The two previously existing gitlinks remain byte-identical pointers and retain their existing producer-specific materialization/build checks. This new contract does not claim that an uninitialized old submodule is a built SDK.

## Review and controls

Root owns independent review, final source binding and integration. This worker owns the new focused source-admission controls. Run the entire Python process as the worktree owner so indirect Git calls cannot change another user's index ownership:

```sh
sudo -n -u ubuntu -H python3 \
  Tests/HQ/unified-documents-source-admission/test_notebook_vendor_admission.py \
  --source-root /absolute/owned/source \
  --evidence-directory /absolute/owned/new/evidence
```

The controls create a new isolated clone under the evidence directory. They validate the full new positive path once, then reject actual Git mutations to Vendor inputs, modes, the gitlink, `.gitmodules`, declared/current source binding, actual SDK origin/pin, hidden tracked modifications and new nested source. The source worktree and peer SDK are not edited. Every case is logged, the isolated fixture remains available, and the receipt explicitly denies native/app/release qualification.

## Final candidate binding

After independent code review and focused controls, merge this transition with the actual editor/source candidate. Regenerate the existing three source/build/additions inputs for that final immutable product SHA. Use the new manifest reference in `reviewed_vendor_source`; retain all historical components, source bindings, receipts and prior PBX reviews. `accepted_components` refers to exact ancestor commits in Maktabah and is source attribution only. The foreign Notebook commit belongs in this original-module provenance contract; it is not a Maktabah ancestor.

The generic verifier, original source-plan preparation and full-app preflight must still run on the actual committed final candidate with the materialized original SDK. No old candidate proposal or native receipt may be renamed to stand in for that run.
