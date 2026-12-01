# Closed Library evidence preserved in encrypted Development Archive

## Verified result

On 2026-12-01, the existing authorized Windows archive helper completed one immutable put and one separate get for each of the two closed Library evidence packages. Both returned the expected SHA256 and exact byte count. Total verified archive content and independent readback: **463,535 bytes**.

Sentinel job `job_706edfb746b9` exited 0 at 20:31:32 UTC. Actual helper statuses were `VERIFIED_OFFLOAD_OK` and `VERIFIED_RESTORE_OK` for both objects. This result is based on actual put/get receipts; the earlier READY status was only a preflight observation.

| Object | Bytes | SHA256 |
| --- | ---: | --- |
| library-component-evidence.tar.gz | 313651 | `a04373677d41cd92c502f9ed805d3bd8b3cfc3f364a20184da7376c390854633` |
| library-production-v40-evidence.tar.gz | 149884 | `e3f5057005187d1dc0828f0891ce7ccfa413e17414f5d70452d3211891bee2bb` |

[RESULT.json](RESULT.json) records the helper commands, immutable destinations, timestamps, individual helper receipts, independent local hashes and unchanged source identities. [CUSTODY.json](CUSTODY.json) records source admission, transfer evidence, the execution job and acknowledged Heartbeat identity. Exact original Windows logs, supervisors and receipts are retained in gzip under `raw/`; [EVIDENCE_INDEX.json](EVIDENCE_INDEX.json) records both decoded and stored hashes.

## Custody paths

### library-component-evidence.tar.gz

Encrypted logical object:

    dev_archive_crypt:evidence/Maktabah-Otzaria/OTZ-PRO-02-20261201/library-component-evidence.tar.gz

Independent verified Windows readback:

    C:\Users\DAVID\Code\Maktabah-otz-pro02-archives-20261201\readback\library-component-evidence.a478bb7580874d9d97b5ed913d7374f6.tar.gz

### library-production-v40-evidence.tar.gz

Encrypted logical object:

    dev_archive_crypt:evidence/Maktabah-Otzaria/OTZ-PRO-02-20261201/library-production-v40-evidence.tar.gz

Independent verified Windows readback:

    C:\Users\DAVID\Code\Maktabah-otz-pro02-archives-20261201\readback\library-production-v40-evidence.76473297356547a382f5f916506eb8b0.tar.gz

The Windows staging root is:

    C:\Users\DAVID\Code\Maktabah-otz-pro02-archives-20261201

The helper used the existing authorized encrypted remote `dev_archive_crypt:` and existing `archive-object.py`, SHA256 `967673363d1514d399983a982d16f3594c43da33bb1d420557d54f59d76a0462`. No archive configuration or credential file was copied or changed. Google Cloud archive authentication was not assumed.

## Source preservation and transport

Both original Google archives were verified before transfer and remained byte-identical with unchanged inode and mtime after the archive work. They remain at the exact paths in CUSTODY.json. The source implementation is commit `9c0ca95609a7b0f77baa5d3188eca91bf97f4232`; the subsequent production-evidence commit is `bf4792dccba4ee35d91f4713d7d29f69eba0e7c0`.

The single pinned SSH staging attempt, job `job_4f830c8c17bc`, hit its 45-second bound after 294,912 of 313,651 bytes. Its owned SSH process exited after termination. The partial file and failure receipt remain untouched. No archive put used that partial file.

The authorized Sentinel fallback transferred only the two closed archives in 15 bounded chunks without printing payload data. One transient read failure was recovered with one bounded repeat of that missing range. Both complete Windows files were decoded and independently read back before any archive put, matching the original hashes and sizes.

Each object then received one external put invocation and one external get invocation. The existing helper retains its built-in rclone retry setting; the supervisor was prepared to stop on the first observed quota, rate or credential rejection. No such rejection occurred and no external retries were performed. Local sources and independent readbacks remain available.

Available Windows disk space was 78,107,512,832 bytes before the archive helper operation and 78,106,972,160 bytes afterward. These are observations on a shared host. No local data was retired, and no reclaimed-space claim is made.

## Observed notice and scope

The successful helper calls emitted the existing rclone notice about retirement of its shared Google Drive OAuth client ID. This did not block these operations. Raw stderr preserves the notice; no authentication or configuration changes were attempted.

This milestone preserves two closed evidence files only. No corpus, compressed library parts, active worktree, product source, native build or user data was transferred or modified. The original component and production acceptance boundaries remain unchanged. A later source correction requires its own evidence; this archive does not certify later code.
