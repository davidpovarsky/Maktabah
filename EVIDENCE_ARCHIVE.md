# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `otz/testflight-candidate-be762f5c` |
| Parent commit | `befb663ba870a3108775dcd0195bcec451cac512` |
| Files offloaded | 22128 (887,844,509 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__testflight-candidate-be762f5c/evidence.tar.zst` |
| Archive SHA256 | `cb46726e14a780ceba1a83ec049f8390546b2c8c295d9868b764daabbc24abc8` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__testflight-candidate-be762f5c/MANIFEST.tsv` |

Restore any offloaded file: `git checkout befb663ba870a3108775dcd0195bcec451cac512 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
