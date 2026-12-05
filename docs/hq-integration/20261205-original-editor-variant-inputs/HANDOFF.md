# Explicit execution inputs for three original editor variants

This successor is intentionally separate from db1c878e636cdacfafaf0effab220344241258c2. Merge it only with the two genuine original Release application-source contracts supplied by the SDK producer owner.

The only executable change is adding two literal paths to the existing LOCAL_RELEASE_INPUTS in Scripts/CI/reviewed_selected15_vendor.py:

- Scripts/CI/original-editor-hanlin-application-source-release-simulator.inputs.json
- Scripts/CI/original-editor-hanlin-application-source-release-device.inputs.json

The existing Debug contract remains in the inherited original input closure. All ten prior local Release inputs and all twelve collector/admission function ASTs are unchanged. There is no path discovery, optional-file handling, source relaxation or build-time contract mutation. The collector SHA256 is f9c51fa78e9caa7ea72798d162976fb94efb4c2ee1db27e6908cf36dc13645fc.

The original preparer remains byte-identical, SHA256 a3c915da3018aff281fb30c1cd3df3737f0ffdcdd0ba49de326c681af340c821. Its existing application transition includes these paths, its profile loop reads each exact committed object, and it computes their actual input digests. SOURCE-REVIEW.json records real Git readbacks through the unchanged original raw reader: both new paths are currently absent and are rejected with exit128. That exercised only the original file reader, not the source admission constructor or complete preparation.

No frozen manifest/profile was generated or changed. Relative to this branch's existing profiles, the two additions alone produce 148 rather than146 v32 inputs, and170 rather than168 v40 inputs. Root must calculate the actual final counts and digests on the integrated cohort, including any other reviewed changes.

The original complete source preparer and final source gate remain mandatory after the real producer contracts and root's generated-input guard are integrated. No producer, source, runtime, native build, signing, TestFlight or app acceptance is claimed by this change.
