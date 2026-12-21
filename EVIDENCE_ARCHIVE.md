# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `otz/expo-direct-release-metadata-66505ff9` |
| Parent commit | `fb8e280c7dc06e341b3e81e180441bb2bfef84c1` |
| Files offloaded | 22039 (887,295,659 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__expo-direct-release-metadata-66505ff9/evidence.tar.zst` |
| Archive SHA256 | `8d0f2a767249a3a57d707291ba5a5b514876473c54a9d916fe8f8f6ea20416d1` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__expo-direct-release-metadata-66505ff9/MANIFEST.tsv` |

Restore any offloaded file: `git checkout fb8e280c7dc06e341b3e81e180441bb2bfef84c1 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
