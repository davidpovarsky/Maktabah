# Original Hanlin package graph consumer

## Problem and resulting behavior

The original Hanlin SDK at `344773da4819770696a46225a8513d0c775aead5`
retains four local Swift packages. Its selected application profile has 26
manifest inputs, 82 root targets and five retained targets. The earlier
`source-v1` application contract has 22 inputs and a flattened package. Those
contracts must not be treated as interchangeable.

The newer original `selected_source_paths` API calls `selected_package_graph`,
which evaluates retained Swift manifests. Calling it from a source inspection
would therefore execute Swift. The new downstream consumer reads an
independently qualified original graph and checks it with the original
nonexecuting `verify_package_closure` and `source_patterns` functions.

Selection is explicit:

```text
--mode application-v1 --application-contract package-graph-v1
```

The existing default remains `source-v1`. An unknown selector, an application
selector in legacy package mode, a relabelled 22-input contract, conflicting
graph verification operations, or an unbound graph contract is refused before
the corresponding source/installer work.

The full installed application route still requires the unchanged original
installer check, exact native catalog/support qualification, physical source
inventory, and marker equality. A metadata graph is not an installed SDK.

## Source and ownership

This change is based on Maktabah
`dddfbb33278729e3047e45c02bf1fe678471c43d`. It changes downstream CI consumers,
their focused controls, exact verifier bindings and this documentation. It
does not edit original Hanlin source, the product Source tree, Xcode targets,
native acceptance suites or SDK gitlinks.

The original current Hanlin source is:

| Item | Exact identity |
| --- | --- |
| Commit | `344773da4819770696a46225a8513d0c775aead5` |
| Tree | `284bc8362b11ead2eb23da224fa8c1c5f8f09c26` |
| TorahLibraryKit direction | `96c94e6d730516982fc51bbdaaf78a0a2ce46963` |
| Original installer SHA256 | `5b8d800c0b9439a2c1def6eb33a22b7b0298ad0011c2b1bfaa2155e7b23bd6e0` |

The host still pins Hanlin
`99cee455f07354153d12e5213e0be68b5bfc37ca`. Its partial original attempt02 is
retained without a complete native/application marker. The new production
graph contract deliberately remains unbound until its genuine native and
prepared-support inputs can be joined. The old native evidence is not
relabelled as current-source acceptance.

OTZ-PRO-03 is the intermediate source integration owner. Canonical Hanlin
PRO-03 owns the original SDK producer/catalog. Unified Documents PRO-03 /
CODEX-02 remains the sole shared final merger and three-app publisher.

## Actual original graph qualification

On 2026-12-03 at 05:32 UTC, Root executed the unchanged original
`selected_package_graph` once and `source_patterns` once. Four original
`swift package dump-package` operations returned numeric exit 0. The already
qualified original generator/root-dump outputs were reused.

The metadata-only source namespace contained exact original manifests and
installer bytes. It did not contain placeholder target directories or
pretend to be a complete SDK. Only two root-description filesystem dependency
paths were relocated; the inverse JSON comparison and original package kind
were preserved. Both original code-object identity and all staged input bytes
and file identities remained unchanged.

| Observation | Result |
| --- | --- |
| Original nested descriptions | 4, all exit 0 |
| Retained packages | 4 |
| Root + retained target owners | 82 + 5 |
| Binary declarations | 23 |
| Source paths / sparse patterns | 70 / 81 |
| Actual supervised elapsed time | 4.139 seconds |
| Direct child / process group | Reaped / empty |

Evidence root:

```text
/mnt/development/projects/evidence/otz-pro-coordination-20261201/future-editors-integration-20261203/hanlin344-graph-qualification35/closed01
```

Root acceptance SHA256:
`7c97def4cb50c48386a34e54f7a4090af4d26559c20479a17ca9fef42897e3b5`.
Original qualification SHA256:
`f1b8f4b64e7508ec6d5f4238a48c4791418c0c9c370b2513578a5c1181d07c43`.
Canonical graph SHA256:
`fbad1037ea3fb64be52fbc06c4c57907ca465e69bfc51c80c34af2579b065119`.

The preceding controller attempt failed before launching the worker because
two environment keys share one module-cache directory. Its complete
35-entry namespace and terminal are retained unchanged. The corrected
controller creates each distinct directory once and keeps exclusive creation.
That prelaunch failure was not an original graph execution or a successful
test.

## Focused consumer verification

The selector controls passed 8/8; two additional focused controls passed for
mutually exclusive operations and refusal to relabel the old contract. Their
original executions remain attached to their exact source inputs.

The four later graph controls actually passed against the genuine graph and
four original returned descriptions. They cover:

- Complete graph inspection without invoking Swift, graph discovery or a
  subprocess.
- Refusal of retained Libffi/NodeMobile omission and retained-manifest edits.
- Refusal of an incorrect package owner, duplicate target declaration and a
  physical package alias outside the source root.
- Detection of changed retained source bytes even when `assume-unchanged`
  hides the edit from Git status and the recorded graph is unchanged.

Actual result: four executed, zero failures, zero errors, zero skips; child
exit 0, reaped, process group empty. Result SHA256:
`2e9cc5de86fcdd0bb9700e3cc8ba590e8a2f596ff6312d2c9a5ade11c55f8b1b`.
The execution is retained under:

```text
/mnt/development/projects/evidence/otz-pro03-hanlin344-consumer-source-20261203/graph-controls01
```

These controls use authentic graph metadata and explicitly labelled tiny
source-presence/Git fixtures. They do not qualify a real installed SDK or UI.
The dedicated runner requires exact fixture hashes, exactly four executions
and zero skips. An ordinary test-suite invocation without the external
genuine graph fixtures explicitly skips this class, rather than failing the
existing default contract route or reporting graph tests as passed.

The paired application-verifier and composed-contract hashes are updated
together. The composed verifier's function bodies, final source dispatcher
and existing vendor admission fixture remain unchanged. Historical gate
receipts keep their original identities; current full source admission has
not run.

## Remaining native and release work

Actual original SDK99 attempt02 stopped before native selection/download at
the original catalog's source-input verification. It reported these six
mismatches:

- `RuntimeDependencies.lock.json`
- `Scripts/Expo/package-lock.json`
- `Scripts/ExpoNativeAPI/prepare-ios-dependencies.mjs`
- `Scripts/NativeScript/package-lock.json`
- `Scripts/NativeScript/prepare-ios-dependencies.mjs`
- `Scripts/NativeScript/build-step-metadata-generator-wrapper.py`

The canonical producer must supply a genuine current-source catalog, assets
and prepared-support qualification before the new production contract can be
bound and materialized. Updating expected hashes around old binaries would
not establish that qualification. Repeating the same stale installer is not
an acceptance step.

After those inputs are available, Root must join the exact source/profile and
native-support evidence, advance the host pin explicitly, run original full
installation and source admission, and coordinate the required native/UI
acceptance and signed release with the shared owner. This commit grants no
Mac build allocation, native acceptance, new build number or TestFlight
upload. The independently observed existing TestFlight build11201 is VALID,
but its source mapping to this candidate remains unknown.
