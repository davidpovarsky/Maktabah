# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `otz/integration-sync-20261211` |
| Parent commit | `4e3ea1b747f68e913eaa9dcaa47cc8506e775891` |
| Files offloaded | 22128 (887,844,509 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__integration-sync-20261211/evidence.tar.zst` |
| Archive SHA256 | `4042bf55b366f172d489f87b26e96fd20a528e82b4efe9165b21fe764ad65f9a` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__integration-sync-20261211/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 4e3ea1b747f68e913eaa9dcaa47cc8506e775891 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
