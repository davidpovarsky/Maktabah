# R6 exact source-only stage

One authorized attempt completed on the real Mac at 2026-11-30 18:50:28 UTC. The controller completed in 66.106 seconds and SSH exited with status 0. The result is `EXACT_CLEAN_SOURCE_ONLY_STAGE_READY`.

The new real repository is `/Users/m1/builds/otzaria-system-integration-20261130/native-r6-6b1a7b943132` at exact Git source `6b1a7b9431325e0c00cc04763011596723a04d96`. Its two real submodule repositories are at the original Hanlin `9bcdecfc829d446a773a78b249e894e204b1bcaa` and Sefaria `2fd173a5a3bd32d94a9ba1222e4e32a37f6bd23c` pins. No source/workspace symlink was used. Read-only object alternates remain dependent on the protected original donor object stores.

All 4,543 materialized source files were checked against original Git blobs and modes. The exact bundle was verified on the Mac against all five required real prerequisite commits. The protected `native-r3` donor, its two known generated modified files, and both source submodule heads/statuses matched the before snapshot after the stage.

The source phase admitted 5,450,948,608 available bytes after both shared maintenance locks were acquired. It reported 150,138,880 allocated bytes immediately before the final receipt write, below the 201,326,592-byte cap; final available space was 5,297,967,104 bytes. These are observations under concurrent host activity, not cleanup attribution. The required 2 GiB OS margin and 300-second stage bound were preserved.

The phase stopped before node_modules, Pods, Metro, SwiftPM resolution, DerivedData, compiler, simulator, model, signing and runner operations. Native and SDK acceptance remain false. The actual child processes completed normally; no unsettled-child flag was present. The controller exited, released both maintenance locks and returned the allocation window to the archive owner.

`ACTUAL_MAC_RESULT.json` and `ACTUAL_WINDOWS_RESULT.json` have byte hashes identical to the original recorded result digests; their exact raw JSON bytes were reconstructed from the retained authenticated terminal output only after the complete hash matched. The full materialized file inventory and donor-before receipt remain in the Mac verification root. `CUSTODY_MANIFEST.json` binds the local controller, unchanged plan, requested five local pipe controls, transport launcher and terminal records. The local pipe controls are component controls only.

Earlier reviewed controller snapshots are retained separately. The actual execution used controller `619774187b65ac2ea21713fe5c8b5a27d7c3d56fe892d4a626e008aa2322289f` and plan `fef035933ab827be9c00032f0beb57e7d5caf46ac1cf1553c0a06fb401e4861d`. No canonical Git branch was changed by this operation.
