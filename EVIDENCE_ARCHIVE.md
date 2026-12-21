# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `feature/itorah-communication-staging-20261209` |
| Parent commit | `a1e483603ad4a3bd673afddfa463e06edc6fdd51` |
| Files offloaded | 1 (3,402 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/feature__itorah-communication-staging-20261209/evidence.tar.zst` |
| Archive SHA256 | `cfcc063c6eafbc38c17fdb11c16ee3cae67a96bc5161ef24157ccc846ab19b88` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/feature__itorah-communication-staging-20261209/MANIFEST.tsv` |

Restore any offloaded file: `git checkout a1e483603ad4a3bd673afddfa463e06edc6fdd51 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
