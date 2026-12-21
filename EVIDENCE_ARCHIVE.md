# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `otz/owner-reader-native-tab-reveal-20261213` |
| Parent commit | `f82a30e182bd86ff0c851a0ce1d8be62decf6494` |
| Files offloaded | 22129 (887,846,989 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__owner-reader-native-tab-reveal-20261213/evidence.tar.zst` |
| Archive SHA256 | `9dc54443528aa763b070992e62cb232ad9ffe9478fddd0f1a3e0689781f5678d` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__owner-reader-native-tab-reveal-20261213/MANIFEST.tsv` |

Restore any offloaded file: `git checkout f82a30e182bd86ff0c851a0ce1d8be62decf6494 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
