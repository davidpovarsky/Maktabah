# Root review — native edition and default-mode acceptance

## Integrated source

Integration commit `2cfa8b29fc877c9880954f20efeda9db8afd5a41` preserves the original worker commits `bad1f5250e9320c6c7d41d8c938def7331edbacd` and `db9e537207330541af068004dd706104071499c9`. The two UI test files match the worker's frozen bytes. This integration changes no Source, Vendor, project-membership, build-configuration, or workflow files.

## Reviewed behavior

The two appended tests in the existing Sefaria full-search suite exercise three retained real edition responses at Psalms 35:17 and the selected edition across Source, Translation, Both, and cold session restoration. Their assertions bind the original native UITextView's complete body hash and length, original exact highlight union, current selected edition tuple and focus, and the same persisted group/tab UUID. Workspace reads remain read-only. The tests create no fabricated library or replacement provider.

The root reviewed every appended test body and both revisions of setup. The pre-existing GlobalSearch file prefix is preserved. Target-glyph visibility remains explicitly **NOT_PROVEN**: a visible text view plus matching content and highlights does not establish that the target paragraph is within the visible viewport. These selectors must not be reported as proving that separate gate.

The existing default Inspector scenario previously entered through a search card whose newly correct selected-edition routing contradicts that scenario's unchanged default-edition oracle. Its setup now creates a uniquely named empty group through the original UI, opens Genesis and Psalms through the original command palette controls, navigates the original Psalms table of contents, and verifies nil selected version. It preserves every pre-existing group's ordered tab UUIDs and never closes existing groups or tabs. The root follow-up corrected the command-palette row IDs and added readiness checks for the original overview toolbar. It retains the original Inspector body, content assertions, default oracle, and mode expectations; the quote helper additionally checks nil selected version.

## Evidence and limits

The actual Apple AppKit oracle run uses the unchanged original reader content pipeline with the three retained responses. It produced the committed oracle SHA-256 `5a25694bb7806438d0a8f4d251e6b04867ef59aa6acd5020d5df91f477828093`. That component execution establishes expected original-pipeline body and range values. It is not a native app journey.

At this integration, source parsing passed on Google Cloud, while SDK XCTest typechecking and native UI execution are **NOT_RUN**. A frozen 37-file SDK capsule is being reconstructed from the original committed typecheck input manifest because its former Mac directory is absent: 35 files are unchanged and the two integrated test files are the only substitutions. This records preparation, not an execution result.

Existing source79, planner1447, preferences29, production full-v40, and prior native receipts retain their original source and scope; none was blindly rerun or relabeled as current full-app acceptance. Final combined-source build, original native scene journeys, target viewport, physical-device gate and distribution remain with the coordinated final owner.
