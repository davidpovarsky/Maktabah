# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `otz/pro03-hanlin-application99-20261203` |
| Parent commit | `2a2193d3d0d004499e6385fd795b111ae68e867a` |
| Files offloaded | 17888 (691,599,879 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__pro03-hanlin-application99-20261203/evidence.tar.zst` |
| Archive SHA256 | `a18254d0ed5b08817443112468fde5e8f85872d4b70fcb6299f6a3a78b015800` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__pro03-hanlin-application99-20261203/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 2a2193d3d0d004499e6385fd795b111ae68e867a -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
