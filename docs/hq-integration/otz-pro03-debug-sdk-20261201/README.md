# Exact successful Debug job consumer scope — 2026-12-01

## Result and scope

The original SDK workflow **46588607805 remains completed FAILURE**. Its Debug
job **142440544804 completed successfully**. This change adds an explicit,
source-bound consumer route for that job. It does not reinterpret the failed
Release Simulator job, modify the original producer, qualify Release/device
outputs, grant native application acceptance, or authorize an archive.

The work starts from Maktabah `1f7d95ee3137284dadfcae9976417673739445e9` on
`otz/pro03-debug-sdk-20261201`. No application sources, signing identities,
provisioning assets, SDK implementation files, or producer workflows change.
OTZ-PRO-03 owns this consumer integration. OTZ-PRO-01 retains the single original
SDK producer. Unified Documents PRO-03 retains the single final combined
publisher; no Mac job was dispatched by this worker.

Coordination: reserved consumer paths were posted to Asana story
`1221071869178118`; OTZ-PRO-01 acknowledged them in `1221072040645012` on task
`1221006210489998`. The final publisher acknowledgement is `1221070302784871`.

## Genuine source and job

| Fact | Exact value |
| --- | --- |
| Repository | `davidpovarsky/anytype-swift` / `1289863025` |
| SDK source | `38d217775b3ef8ec82d76ac82699db339708c265` |
| SDK tree | `d1eb1c9a9b0745c72e24c2614026261abc74c277` |
| Workflow | `.github/workflows/otzaria-current-original-sdk.yml` |
| Branch/event | `codex/otzaria-wave1-sdk-shared-deps-20261129` / `push` |
| Run/attempt | `46588607805` / `1`, completed **failure** |
| Debug job | `142440544804`, `original-editor-framework`, completed **success** |
| Actual hosted runner | `GitHub Actions 1000028134`, label `xcode-27` |
| Job interval | `2026-12-01T06:12:09Z`–`2026-12-01T07:01:43Z` |
| Original private draft | `462283820` |
| Original native donor | `04e0ab2c916542597a40f3a84669cee7fc44d529`, run `46259857756` |
| Hanlin source | `9bcdecfc829d446a773a78b249e894e204b1bcaa` |
| SwiftAI source | `abf0921c6e89e6521cc2b510ff11016b45a0ef08` |

The immutable packet was uploaded while its job was in progress. Those bytes
remain unchanged. Separate authenticated GitHub metadata corroborates the final
successful job and failed whole workflow. The consumer preserves both states in
its provenance result.

Original run: <https://github.com/davidpovarsky/anytype-swift/actions/runs/46588607805>

Original Debug job: <https://github.com/davidpovarsky/anytype-swift/actions/runs/46588607805/job/142440544804>

## Original bytes and source review

The original private transport at SDK source 38d was used unchanged:
`Tools/OriginalEditor/hosted_private_transport.py`, Git blob
`c0df9ed79327ec1c36c04360f743e6be8cbb0d8d`, SHA256
`d5c2b34ae388ad0aa902f3068d9b6a3726eba08f4a71995c447a108c7988ffd6`.

| Role | Original asset | Bytes | SHA256 |
| --- | ---: | ---: | --- |
| Packet | 816196836 | 8,075 | `14fbe4446708cba4d0ea5c8b942b3c8782d52fe7885aacdc1280475b431657f8` |
| Framework ZIP | 816189975 | 492,777,389 | `cfef3d006bf1fa2ccd8a0fd90ca5dc97e1b9460dd82617566480695ad7d4e32d` |
| Distribution | 816190654 | 1,595,863 | `a2fad72d9935d59e99f42591f55f06a6be93469ef0454ad5c7bef0f8f4991916` |
| Qualification | 816190743 | 1,815,044 | `6c8b9857db363378237f1cec150ff3fe1fc90471f0077adce464c69d7d8236d1` |
| Original source | 816190864 | 16,036 | `567a003b883073de5a51e22affac296c096ba2d1a5e743627f7ffe43bc187fae` |
| Hanlin source | 816190978 | 843,237 | `1f997b1fe7fae6715e80f752656d63f314cd2c9f3c3abfa67cdc85af07ecdc5c` |
| Source before | 816191126 | 443,191 | `e902d9b86d0de618d7a23ce6ea70ae2e228103be0d6289a8f848543dbd3408ec` |
| Source after | 816191253 | 443,191 | `e902d9b86d0de618d7a23ce6ea70ae2e228103be0d6289a8f848543dbd3408ec` |
| Public contract | 816191369 | 36,363 | `e32e9a46b7c7cfca96f853819b7363c51c45f52903306e344595c49480c20bf3` |
| Raw retention | 816196696 | 747 | `7a505110848df7d8c05abaa11e9eba5203e6bcf0f624ea3790cdf00d7795a4f9` |
| Auxiliary FINAL | 816196940 | 8,947 | `8db3e271e371214c36645efeeef73055c7f65db773ceb5be623b1120e494bd70` |

The separate raw archive part, asset `816194317`, contains 924,691,859 compressed
bytes, SHA256 `706714a1718ccb94bb92fc1f8325cb6c1bf65ee9685bdfc0a1a187081ce731bc`.
Every one of its **8,896 files / 2,285,509,383 expanded bytes** was hashed against
the original complete file index. Index SHA256:
`3c6ebead9c27f390d66cce38a2154cec928260dcb773adfb61ce4a47d63934a8`.

The first reviewer attempt used raw-string ordering instead of the original
producer's POSIX path-component ordering. That reviewer failure is retained.
The corrected check compared the unchanged original index with exactly the
producer's ordering after hashing every file. It did not alter the archive or
producer evidence. The later SCP timeout was a separate transport failure, not
a failed raw-byte check; its log also remains retained. A verified-prefix SFTP
continuation completed the exact 492,777,389-byte framework transfer.

The 65bc→38d producer change review covers the 32 changed executable/workflow
paths and their source dependencies. The new profile pins **49 source records**
by byte count, Git blob and SHA256, independently checked against the original
38d Git objects. The original ownership policy remains unchanged: **13 SDK
implementation modules, 12 direct Host products, and separately owned Logging**.
The bd9 and 65bc profiles and historical default remain registered independently.

New profile SHA256:
`658677593baf6b7a167828ed6c65dbe232ee5a85deca6ba90e9728f89c675cd0`.

## Actual validation performed

| Validation | Result | Receipt SHA256 |
| --- | --- | --- |
| Original raw complete-file closure | 8,896 exact files | `f96411277c02106393993597c4278e1f246d3348280aa7835978bd7c6df8291f` |
| Original framework ZIP content audit | 3,297 exact files | `c9d09eeb6749440274f68e4f406bb890ca243c527d52f8e85ee4bfc4cacebee0` |
| Independent original Git object review | 49 exact source inputs | `aac99bae36e37ca42e9e5bfc65bd9d750ad49420c80004880376ef0bfe3d2f94` |
| Original `restore_archive` and actual Logging Mach-O topology | PASS, 3,297 files / 1,549,199,570 bytes | `958e122f61150dc8c81af5e62d2d409af45eefb5578310e80178c53e15a23e40` |
| Authenticated live successful-job source preflight | PASS, 11 original assets | `f965d2533fa8fb16f42d4f8118791628c610f25e20639dfd50b9def6ceb5786f` |
| New Debug scope controls | 17 tests, including 196 source-record refusal subcases | `d52bac4b1adf66c4a245803e1625f5c71228734668a6e4e567fbf362250ea887` |
| New Debug proposal/closure controls | 7 tests | `68ac1752514a7741745077e48182adde4b360dd780fb874091a1e373a5c7893a` |
| Original hosted admission, Release and route controls | 56 tests unchanged, PASS | `6e3fcd27ee779901d0b8ffc314b98dee5562dddb3e74eb26fd01e41abdfa425a` |
| Original full-three preparation controls | 12 tests unchanged, PASS | `9ab2c12c76b11e496539d89df40df0010306f7896115df367aa834c223288550` |

The new controls reject unmarked failed workflows, falsely relabelled whole-run
success, wrong source/tree/job/attempt/runner, changed original assets, altered
packet snapshots, missing source/Logging ownership, missing English or Hebrew
observations, and use in full-three/Release/device/archive routes. The original
unmarked successful-run behavior remains intact.

The authentic SDK qualification retains both actual English and Hebrew external
consumer resource runs, strict unchanged dependency resolution, and observed
single shared implementations. Its native editor UI count is zero. These are
SDK prerequisite receipts, not the application's Native116, Study22, Hanlin Live
or editor UI acceptance.

## Preparation and original consumer entry

`SDKPrivateMirror/prepare_debug_job_admission.py` reuses the original per-variant
constructor and qualification routines. The original full-three mirror and
preparation files retain their exact bytes:

- `mirror_qualified_sdk.py`:
  `324007629bbce7f5d4f5552b5295324404ae4a9f300dd61782e5e6cbe93a25b1`.
- `prepare_hosted_admissions.py`:
  `65b1801e4258a8eaf7553ce13896caebcf86715b8de5ee9cd9357a58446b6c56`.
- Original private publisher:
  `5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f`.

The Debug preparer requires a clean, committed final product source manifest,
the original final source validator, the NOTICE source URL naming 38d, authentic
live producer metadata, the exact privately published mirror closure, and
current private mirror state. It never substitutes a fake whole-run success or
creates a three-variant route. It writes two proposal files under a new owned
build directory:

- `Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json`
- `Scripts/CI/original-editor-hosted-debug-job-38d21777-provenance/producer.json`

The root integrator must review and commit those exact proposed bytes. The
original consumer entry is then:

```text
python3 Scripts/CI/hq-stage2-focused-apple.py --build-for-testing \
  --original-editor-admission Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json
```

Use the original runner's remaining required arguments and one coordinated Mac
lease. Restoration does not skip actual Apple toolchain, Mach-O, signature,
Clang/module, shared implementation, final source, privacy, native build or UI
gates. The exact successful Debug scope is explicitly rejected by the
full-three route loader.

## Evidence locations and pending acceptance

Google source worktree:
`/mnt/development/projects/worktrees/Maktabah-otz-pro03-debug-sdk-20261201`.

Google retained evidence:
`/mnt/development/projects/evidence/otz-pro03-debug-sdk-20261201`.

Windows authenticated intake and private mirror:
`C:\Users\DAVID\Code\otz-pro03-debug38d-intake-20261201`.

The successful actual restoration is retained below the owned worktree's
`build/original-editor-hosted-debug-job-38d21777/distribution`. The exact original
raw archive and private release assets remain retained. No original files or
other agents' data were deleted.

At this code tranche, the final application input remains to be generated and
committed after the parent integrates the reviewed source gate. Apple binary
admission, actual application build/test, Native116/Study22/Hanlin Live/editor
UI acceptance and physical-device checks remain open. The separate original
Release Simulator continuation remains owned by OTZ-PRO-01. No new build number,
archive, signing identity, TestFlight upload or processing result is claimed.
