# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `sqc/maktabah-case-license-ci-guard-20261211` |
| Parent commit | `a34a81ea0a3863ab23272a6dff9620403cc4fc77` |
| Files offloaded | 22128 (887,844,509 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/sqc__maktabah-case-license-ci-guard-20261211/evidence.tar.zst` |
| Archive SHA256 | `93a2f4bfbaead648873100dcef0133262dac6f8be3c826af8156c7aa2726df22` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/sqc__maktabah-case-license-ci-guard-20261211/MANIFEST.tsv` |

Restore any offloaded file: `git checkout a34a81ea0a3863ab23272a6dff9620403cc4fc77 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
