# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `otz/quick-editor-recovery-b1d56428` |
| Parent commit | `7f2c78912c058fa52cd60f8100d7b9eedf166f43` |
| Files offloaded | 22049 (887,479,959 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__quick-editor-recovery-b1d56428/evidence.tar.zst` |
| Archive SHA256 | `48230c046c242bd9ee21509693f41980a520eec62852e848b6d27fae043365b4` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__quick-editor-recovery-b1d56428/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 7f2c78912c058fa52cd60f8100d7b9eedf166f43 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
