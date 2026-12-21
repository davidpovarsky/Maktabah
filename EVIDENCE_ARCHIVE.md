# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `codex/otzaria-miniapps-bridge-20261123` |
| Parent commit | `bd8bb2d3a0244d1005c2e0eaf1d17901e3b87ade` |
| Files offloaded | 8748 (498,794,204 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/codex__otzaria-miniapps-bridge-20261123/evidence.tar.zst` |
| Archive SHA256 | `4829e53411d7f33094780af0baa4eac128ed4bca15bc87ac7c6363446e2e92a1` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/codex__otzaria-miniapps-bridge-20261123/MANIFEST.tsv` |

Restore any offloaded file: `git checkout bd8bb2d3a0244d1005c2e0eaf1d17901e3b87ade -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
