# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `otz/final05-original-sdk-ci-20261203` |
| Parent commit | `8fc60dd557273dcd8350b81ddff173e8f7e2a98e` |
| Files offloaded | 17388 (676,354,704 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__final05-original-sdk-ci-20261203/evidence.tar.zst` |
| Archive SHA256 | `7ac9b2db0559b31e6197ea4157c9d7c83de511b0110b8e466167bed7281e9450` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__final05-original-sdk-ci-20261203/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 8fc60dd557273dcd8350b81ddff173e8f7e2a98e -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
