# Complete the original Expo producer input closure

The original source-only preparer for ef56 stopped at 20:02:50 UTC on 6 Dec 2026 before writing any metadata. Its exact-equality guard found that the separate review enumerated 87 provenance inputs, while the authoritative selected15 LOCAL_RELEASE_INPUTS still declared 86. The new original_expo_provider_generation.py dependency had been added to the actual prepared-source producer but was missing from that authoritative execution-input list.

This change adds exactly that one dependency immediately after prepared_native_host_source.py. It leaves prepare-system-phase-source.py, every equality check, all original product/native/runtime gates and all product sources unchanged. No prior tests are replayed for this declaration-only correction. The next original source preparer and full-source verifier must execute against the newly reviewed combined source.

Old failed HQ05, the entire old Pods tree and all 13 generated root inputs remain preserved with their original inodes under warm-source-preparation07. Original DerivedData inode 29752340 and the selected15 pin remain untouched. The historical Expo authentication failure is explicit and was never relabelled successful. The app consumer is at ef56 on its isolated native branch, clean except the original managed Hanlin worktree indication. No npm/Pod/resolver/native build, signature or upload was executed by this source-only attempt.

The failed original review, logs, supervisor, source-only 64MiB admission, exact same-inode custody plan and closed lease 2e8b6854f6359d99adcd60d9 are retained here. This is a dependency-declaration repair with a preserved integration failure, not source or native acceptance.

Next: integrate this exact declaration with the currently accepted product source, compute its separate original provenance list before the expensive preparer, resume from the already completed custody, and execute the unchanged original source/preparation/build gates. Fresh original HQ preparation retains its original 5 GiB budget; full native compilation retains 10 GiB, plus 4 GiB OS and actual peers in each phase.
