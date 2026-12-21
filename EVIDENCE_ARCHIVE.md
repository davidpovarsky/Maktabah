# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `feature/hanlin-voice-consumer-hook-20261215` |
| Parent commit | `b14e5e60d1b4c7a616dd962c644691abfdf1b92d` |
| Files offloaded | 949 (39,416,943 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/feature__hanlin-voice-consumer-hook-20261215/evidence.tar.zst` |
| Archive SHA256 | `063adbe5355ffa39bdfbfafd6358625f7e50fdef2d3a99e701a606c47bebc93f` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/Maktabah/feature__hanlin-voice-consumer-hook-20261215/MANIFEST.tsv` |

Restore any offloaded file: `git checkout b14e5e60d1b4c7a616dd962c644691abfdf1b92d -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/Maktabah/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
