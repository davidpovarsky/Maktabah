# Original MiniApps menu source intake

The existing Reader menu could invoke MiniApps after its Reader or selection had changed. Maya's original fix retains the original Reader and one-way menu lifetime, and preserves opening when an annotation database source is unavailable.

This commit adopts exactly the ten paths from owner commit `2e73b673dddf78f9c400c0e364ed2a7876da6d63`. Its UIKit postimage is blob `517ff7b0463edf01bf407c8d1de4c095c6286ebd`. All nine declared boundary preimages were independently read from PR138 parent `c3cabbb31a720868fe12a5182107c61112850159` and matched the owner's baseline blobs. The six existing modified paths retain their original 100644 modes, checked against the actual existing f635 source. The four donor evidence files are added without altering their contents.

The original five test/runner changes and four evidence files accompany the product change. The 44 controls remain **PREPARED / NOT_RUN** here. No current application build, UIKit execution, native UI, physical-device or TestFlight result follows from this source intake. The full runner dependency graph has not been revalidated by this commit.

Maya's explicit source ownership handoff is Asana story [1221443613029221](https://app.asana.com/0/0/1220547779919596/f). The later manager-hunk coordination is story1221443599531261 in the same mailbox. Reut owns the separate Share/read-witness work; Ariel integrates. The canonical iOSNavigationManager in PR138 remains its current e8e0a494 preimage until that separately reviewed correction is ready. NativeBindings and its 35/45 controls are not adopted or modified by this commit. The donor parent d7c is a provenance reference, not a second commit parent or a claim of full integration.

See [INTAKE.json](INTAKE.json) for the exact path/blob mapping. The published original donor handoff remains under ../20261213-maya-miniapps-menu/. Subsequent Share changes must preserve these MiniApps hunks and assess any genuinely affected controls once with the designated test owner. Eitan and Codex retain application build and release ownership.
