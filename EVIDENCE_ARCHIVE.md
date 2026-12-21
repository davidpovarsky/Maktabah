# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `fix/otz-communication-lifecycle-b1d56428` |
| Parent commit | `86588c64e5df5e9893c5c229d505f861aacdf9e6` |
| Files offloaded | 32 (127,050 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/fix__otz-communication-lifecycle-b1d56428/evidence.tar.zst` |
| Archive SHA256 | `0aeb6b15020e8225b4a955fdbf168c966ac66ed82effd7d78fb3ef5f67bd6522` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/fix__otz-communication-lifecycle-b1d56428/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 86588c64e5df5e9893c5c229d505f861aacdf9e6 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
