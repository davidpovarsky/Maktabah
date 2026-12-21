# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `fix/itorah-api-domain-20261210` |
| Parent commit | `c898a700f370c2495643f57837a42dee74b7363e` |
| Files offloaded | 1 (3,402 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/fix__itorah-api-domain-20261210/evidence.tar.zst` |
| Archive SHA256 | `cc8ce81a812981a17ca22f94ccd60c10b5488f6dd4902192249d6709930fc5e6` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/fix__itorah-api-domain-20261210/MANIFEST.tsv` |

Restore any offloaded file: `git checkout c898a700f370c2495643f57837a42dee74b7363e -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
