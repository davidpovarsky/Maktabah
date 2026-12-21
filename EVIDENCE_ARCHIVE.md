# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `codex/otzaria-release-completion-20261129` |
| Parent commit | `d1da43ebe5dde0ab4f375cf67bb455c41a97026b` |
| Files offloaded | 15749 (664,813,879 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/codex__otzaria-release-completion-20261129/evidence.tar.zst` |
| Archive SHA256 | `cbaa37c945ea64aca7d299d8082df26f424f0c4d75d6c5960b5b8244fa4b30a2` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/codex__otzaria-release-completion-20261129/MANIFEST.tsv` |

Restore any offloaded file: `git checkout d1da43ebe5dde0ab4f375cf67bb455c41a97026b -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
