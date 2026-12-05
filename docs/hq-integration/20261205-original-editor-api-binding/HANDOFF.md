# Original editor application API binding

## Change and reason

The original editor consumer pinned runtime adapter SHA256`5902235cdd0ec04e3df8afd27057878b29ffdc05b2717ed1e4956c5d36212829`, while the adopted, committed adapter is SHA256`b22cda992ade6530853397efff097d3de2360c04e04d49ef951c70b26c11068e`. The real original API therefore rejected the current application before it could check the producer contract.

This commit changes only the `API_SHA256` assignment in `Scripts/CI/original_editor_hanlin_application_source.py`. The resulting consumer SHA256 is `f502a1ec47cf95cfa11e4a83ae7ece9ef7a8f3a304d4b786116db57dafa594cb`. There is no fallback or dynamic acceptance of arbitrary HEAD bytes. The exact hash, physical-path, Git committed-byte, schema, mode, revision, complete proof, compiled membership and producer ownership checks remain intact.

Work ran on Mac1 in `/Users/m1/builds/otz-integration-editor-api-82e3b3e5`, branch`otz/integration-editor-api-82e3b3e5`, from published base`6f8f7c482159f3996cd26760a85e87cbac80e5b2`. The root-owned Mac2 consumer was not read or modified during this task. No SDK was installed and no native build, signing or upload was attempted.

## Actual adapter comparison

The old exact bytes were recovered from original commit`e40b56b7917657d5fdef562045077f4bda1f3226`. `ADAPTER.patch.gz` and `API-COMPATIBILITY.json` retain the actual byte and AST comparison against the adopted adapter. The differences are limited to:

1. Adding the explicit `package-graph-sdk15-v1` schema selector.
2. Reading the selected application review through the already-authenticated `final_integration_source.application_review_selection` dispatcher.
3. Using the exact contract key returned by that authenticated selection.

All function signatures are unchanged. The bodies of `require`, `committed_bytes`, `read_config`, `source_mode` and `proof_pin` are identical. All8 `require` predicates inside `verify_application_source` are identical, and its returned proof structure is identical. Existing source-v1/package-graph-v1 selectors and the authenticated implementation input list are unchanged.

| API consumed by the editor | Preserved contract |
| --- | --- |
| `committed_bytes(root, name)` | Reads only the exact physical, committed input |
| `read_config(root)` | Reads the committed original HQ configuration |
| `source_mode(config)` | Accepts only the existing legacy or application source modes |
| `proof_pin(dependencies)` | Validates the selected proof schema, immutable revision and false native/app acceptance flags |
| `verify_application_source(root, config)` | Retains full original Vendor, installed-source, contract, marker, profile and revision checks; returns the whole original proof plus mode and contract selector |

The new dispatcher remains closed over authenticated review manifests. It does not accept an inferred SDK revision, a pending published catalog, a replacement installer, or a partial compiled producer inventory.

## Focused verification

The existing8 test methods failed on the original stale binding, with21 failing subcases and3 errors. A newly added real-Git positive API regression independently reproduced the exact stale-hash error before the one-line fix. The same focused suite then passed all15 test methods in0.550 seconds (0.664 seconds process wall time).

```bash
/opt/homebrew/bin/python3.12 Scripts/CI/test_shared_editor_hanlin_application_source.py
```

The added controls use real temporary Git repositories to reject different committed adapter bytes, exact reviewed working-tree bytes that differ from Git HEAD, and an aliased adapter. They also confirm the actual committed adapter's existing API and schema contract. The source, mode, revision, null producer, incomplete producer, complete compiled membership and original whole-proof controls remain required. Mode tests now assert their specific errors so an earlier unrelated refusal cannot make them appear to pass.

Positive SDK installation and producer evidence in the older consumer fixtures remains explicitly synthetic. These are source/contract controls only. No original SDK or application runtime acceptance is claimed.

The exact original UNBOUND JSON is preserved as `Scripts/CI/fixtures/shared-editor-unbound-original.inputs.json`, SHA256`6ee662a02a5bd8d09151e1353217bf6d9a1e478840e4bdd65b9a240faa0a9002`. Negative tests use that immutable fixture, allowing the actual production owner to bind its separate real contract later without removing the UNBOUND rejection control. The positive synthetic fixture explicitly supplies the reviewed API digest. The production UNBOUND contract, producer=null and all three variant admission JSON files remain byte-identical to the base.

## Integration and remaining ownership

Root can merge this small guard/test change together with the original SDK owner's producer and variant handoff. The production reader changes by one assignment only; the other code changes are the focused test file and its preserved fixture. The native app source, project, SDK pins, lockfiles and producer contracts are untouched.

The existing application consumer now reaches the original source-mode/producer predicates. Historical75a98ba/9565 package-mode producer inputs still cannot enter the current50b application-mode host. A real producer handoff remains mandatory. Update the production contract's `consumerAPI.sha256` to the reviewed adapter only as part of that authentic handoff; this commit does not bind or qualify the producer.

The146/168 execution-input profiles currently retain the prior consumer helper hash. Regenerate them once with the original preparer after the combined producer/API integration and final source freeze, as root planned. The older source/component proofs remain attributed to their actual source and are not relabelled as full application acceptance.
