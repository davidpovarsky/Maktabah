# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `otz/notebook-receipt-b1d56428` |
| Parent commit | `4c69c0844f827b717cc24d7426188de22f880037` |
| Files offloaded | 22039 (887,295,659 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__notebook-receipt-b1d56428/evidence.tar.zst` |
| Archive SHA256 | `220d051560cbb212b69cdd3533ee6ec9f99ae770a225e75f870e8e3324bea516` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/otz__notebook-receipt-b1d56428/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 4c69c0844f827b717cc24d7426188de22f880037 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
