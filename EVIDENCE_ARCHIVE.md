# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `otz/integration-release-20261205-82e3b3e5` |
| Parent commit | `08452d5555c32108d2fe3a38910d0d52f61931d7` |
| Files offloaded | 18767 (723,259,079 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__integration-release-20261205-82e3b3e5/evidence.tar.zst` |
| Archive SHA256 | `8d0185eff08518b1d8fc0c5ffb0bb0464d44d2002ac00a99d0640ab00ae04ff3` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__integration-release-20261205-82e3b3e5/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 08452d5555c32108d2fe3a38910d0d52f61931d7 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
