# R1 actual source verification for SDK intake 339c

The unchanged final_integration_source.py verifier ran against exact commit
a868c87ac3993873eb5fc041aa8924f739401b45 and manifest
be10a9a78704454a2f1248c167b9fa16391c10b8e83b49558fb748a2648842fa.
Its exact source SHA256 is
51284c1a43b6c2e1dbf2f82f9c86dcf60939ceda5863c9c4171984be53f85117.

The original verify(root, manifest_path, expected_manifest_sha256) call completed
on 2026-12-01 at 02:59:03 UTC in 557.484 seconds and verified all 372 additional
product objects, original vendor/source history and build-input bindings.
ORIGINAL_RESULT.json is the unmodified original result; its SHA256 is
3be7badf2b99bec4a510be51aa03c7bcfb0f5b866d56615b8d92dc5ac4f09e85.

START.json and RESULT.json bind this real execution to its exact inputs.
INPUT_CUSTODY.json records only tracked Git input materialization needed by the
unchanged verifier in the sparse checkout; tracked source changes and network
fetches were zero. The worktree and HEAD were clean and unchanged on completion.

This evidence applies to a868c87a only. A later evidence-only commit does not
receive a claim that this earlier invocation ran on its new HEAD. Product trees
and workflow bytes are separately checked unchanged when retaining this packet.

This is source verification only. The SDK producer, app build, native UI and
system journeys, signing, upload and Apple processing remain separate gates.
No SDK/native acceptance or TestFlight upload is claimed by these files.
The original SDK device Release attempt later failed in dependency transport;
that historical failure remains preserved and is not accepted by this packet.
