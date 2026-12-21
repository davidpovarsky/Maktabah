# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `codex/otzaria-oracle-completion-20261123` |
| Parent commit | `c4b2bfeeeefba779e8c1ac23f301b853ddcf66f0` |
| Files offloaded | 7521 (395,232,463 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/codex__otzaria-oracle-completion-20261123/evidence.tar.zst` |
| Archive SHA256 | `53cf6f8afd8c4f5a5837eade2ca5ab48e2fb779161d3e14a9842accb68830959` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/codex__otzaria-oracle-completion-20261123/MANIFEST.tsv` |

Restore any offloaded file: `git checkout c4b2bfeeeefba779e8c1ac23f301b853ddcf66f0 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
