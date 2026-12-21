# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `codex/unified-study-layouts-20261129` |
| Parent commit | `e4982e89c08ac558dea43d34b2ff733715e50916` |
| Files offloaded | 15714 (664,819,483 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/codex__unified-study-layouts-20261129/evidence.tar.zst` |
| Archive SHA256 | `c003dd19ac7699eed455b6fd540df65a1829838091d7ec6072eff6a30ce8df57` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/codex__unified-study-layouts-20261129/MANIFEST.tsv` |

Restore any offloaded file: `git checkout e4982e89c08ac558dea43d34b2ff733715e50916 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
