# R1 catalog source and original source verification

The catalog source commit is 122df2d2b908695ea7b302b3721fb9c21da3ce80.
Its sole product change is the approved 694-byte insertion for the existing
Could Not Save Annotation title in ar, en, he and id. The original UI caller,
all existing catalog values and every other product file are preserved.

The separate source-binding commit is 89b02fd84c882bded8e3530a2e64b05af5e17713.
It changes five original metadata files and PREPARED.json, preserving the
complete earlier catalog attribution and all original accepted components,
explicit merge records, project reviews, official resources, workloads and
selectors. Its manifest SHA-256 is
8af22365d881a4e4b746578ac34d2d42876ec204d6f94a01cbc0e07e9889565c.

prepare_catalog_anchor.py is the exact reviewed external preparer executed
once for this catalog source. verify_original_source.py retains the original
source-gate body with four literal root, output, HEAD and manifest bindings;
ORIGINAL_GATE_BINDINGS.json records those exact bindings.

The unchanged original validator completed at 2026-12-01 09:11:53 UTC, verifying
all 372 product objects in 666.312 seconds on the binding commit. Its raw output
and wrapper receipt are retained here without rewriting them. This proof
custody commit adds evidence only; the original source-gate result remains
attributed to the exact binding commit above.

This is source acceptance only. NOTICE still names SDK source339c0566.
No new SDK qualification, native build, UI execution or TestFlight upload is
claimed. A later genuine SDK intake must pass every original three-role,
private-mirror, source, native/runtime, owner and signing gate. Its NOTICE-only
source-binding predicate remains unchanged.
