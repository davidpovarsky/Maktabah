# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `dev` |
| Parent commit | `b9e439ee163c264a5403079f4096c0ca477e68b4` |
| Files offloaded | 1 (3,402 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/dev/evidence.tar.zst` |
| Archive SHA256 | `cfcc063c6eafbc38c17fdb11c16ee3cae67a96bc5161ef24157ccc846ab19b88` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/dev/MANIFEST.tsv` |

Restore any offloaded file: `git checkout b9e439ee163c264a5403079f4096c0ca477e68b4 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.

## Earlier offload (feature branch)

| | |
|---|---|
| Offload date | 2026-12-15 |
| Branch | `otz/ariel-core-v2-1e6cdadf-20261213` |
| Last commit that still contained the offloaded files | `50ee946977ac9e5ca8243eab1cb86d848236462e` |
| Files offloaded | 23580 (930,807,788 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261215/Maktabah/otz__ariel-core-v2-1e6cdadf-20261213/evidence.tar.zst` |
| Archive SHA256 | `be33d3c114e6cfbe0c5a0e89528be0618b2683ce7e260702edbbd9798e72eac1` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261215/Maktabah/otz__ariel-core-v2-1e6cdadf-20261213/MANIFEST.tsv` |

Restore a file: `git checkout 50ee946977ac9e5ca8243eab1cb86d848236462e -- <path>` (history is unchanged), or extract the archive.

## Offload before the merge to dev (2026-12-22)

| | |
|---|---|
| Offload date | 2026-12-22 |
| Branch | `codex/maayanot-dev-sync-20261222` |
| Last commit that still contained the offloaded files | `513622cabf6f3b84a9b3356dde7baa3773de8b69` |
| Files offloaded | 253 (6,327,047 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261222/Maktabah/codex__maayanot-dev-sync-20261222/evidence.tar.zst` |
| Archive SHA256 | `2476a2a277a97c37042d8bb8edbb8f894e75869a2cc1758781c756ed4b67d746` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261222/Maktabah/codex__maayanot-dev-sync-20261222/MANIFEST.tsv` |

Seven logs under `docs/hq-integration/20261205-original-engine-reuse/producers/` are kept: `Scripts/CI/*.inputs.json` and `Scripts/CI/reviewed_selected15_vendor.py` read them.
