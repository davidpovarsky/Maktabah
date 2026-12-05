# Canonical v40 inputs and the original application installer

Status: source-qualified route/capacity mapping, not a new application installation receipt. No simulator container, managed database, cache part or acceptance record was written while producing this map.

## Existing source and exact frozen release

The read-only source closure is `2251fa9af33be3d688d0ce489606dd217ffbf153`; the 13 original input hashes are in `ORIGINAL-SOURCE-INPUTS.json`. The original canonical constant is `runtime27_hosted_inputs.V40_RELEASE = 455390662`, tag `v40-20261123094345`. The database is 4,355,063,808 bytes, SHA256 `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`, with 8,259 books and 7,925,185 lines.

The actual official latest release observed on 5 December 2026 was v41 / 459809828, with different compressed parts. The exact v40 and latest API observations are in `OFFICIAL-RELEASES.json`. Commit `41e6efdf11d40fa1c43e2c4470abd9f3e2ccd78c` fixes the original R5 invocation to use the existing canonical v40 constant, matching the hosted producer. Successor `0886191f8cab8817a8fda7665c8e5800a7d84247` preserves original per-target SDK selection. Final R5 script SHA256: `692c5b3ce536663835fcaf73a94cf2a2927b08d94a13bd0ed3c7dc2831108a36`.

## Existing canonical files on Mac2

Read-only root: `/Users/m1/validation/otz-final01-corpus-v40-20261203`.

| Input | Relative path | Bytes | SHA256 |
|---|---|---:|---|
| Installed-source DB | `seforim.db` |4,355,063,808|`8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`|
| Official multipart manifest | `corpus-manifest.json` |589|`ab51577bad2f457e24ab5f28082ba830597951ab5738a39652dec821e1dff2e3`|
| Database part 0 | `seforim-schema7.db.zst.part-000` |1,992,294,400|`91a9985084e5217b661664c3b53c357aaf354498752bf9f7c55d93581dcc9c33`|
| Database part 1 | `seforim-schema7.db.zst.part-001` |137,608,236|`a5469c776bae891d49dfcf33986474416b56ee739c4b0fba37ef7eb9ec53af1a`|
| Lexical database | `lexical.db` |57,122,816|`b42e36626802629fed178068e8cf11f0f034d6f24ae3b72ac9999b9311bf299f`|

The ordered database archive is 2,129,902,636 bytes, SHA256 `39a2b52129323ea53ac3629835c4721e25acff010a8fc971bf076a666a3b9587`. `FULLV40-RESTORE.json` records the original restore/quick_check; this source restore is not an application installation.

The independent managed service fixture retains its DB and lexical resource at `/Users/m1/validation/otz-final01-library-integration-82e3b3e5/managed-corpus/Otzaria/`. Its former Zayit index and the separate private query clone were legitimately retired after accepted native tests. Their historical receipts do not establish present index readiness. Canonical 74 compressed Zayit parts (3,159,917,458 bytes) remain; the original 15 compressed Otzaria parts (4,150,325,346 bytes) remain unextracted. Otzaria expands to 5,696,232,697 bytes and remains an independent capacity queue.

## The real application flow

`prepare-faithful-ipad-fixtures.py --profile production --release-id 455390662` resolves the actual installed app container, launches the actual Debug app's original native bootstrap and waits for its own JSON result. It sets `INSTALL_SEARCH=0` for production and `REQUIRE_RESUME=0`; the miniTest10 route sets `INSTALL_SEARCH=1`. It neither installs a database by copying one into the container nor accepts an externally manufactured native result.

The native entry calls the original `OtzariaBootstrapAdapter.downloadAndInstallManagedDatabase()` default `.databaseOnly` route. The original release client obtains the selected official release and hash-binds its multipart manifest. The original service checks capacity, uses the downloader, verifies every part and the assembled archive, extracts, validates SQLite, promotes and activates the managed DB, and cleans its own temporary downloads. The original native runner writes the actual result after those operations.

Hosted native inputs and R5 must each use their actual owned simulator as specified by their original runners. R5 installs the real Debug app for provisioning and then replaces only the app binary with its real Release app on the same device/container before the original system/UI gates. A detached service report or the canonical source DB cannot substitute for that application execution.

## Exact existing resumable-cache contract

Let `G` be the actual `group.com.davidpovarsky.itorah` container resolved for the owned, installed original app. Obtain it using the existing actual-container route; never create a pretend App Group directory. Production `OtzariaProfileStorage` yields:

`D = G/Otzaria/Downloads/Maktabah/Otzaria/Downloads`

| Role | Existing native cache path |
|---|---|
| Parent resume metadata | `D/seforim.db.zst.part.json` |
| Complete part 0 | `D/seforim.db.zst.parts/part-000/seforim.db.zst.part` |
| Part0 resume metadata | `D/seforim.db.zst.parts/part-000/seforim.db.zst.part.json` |
| Complete part 1 | `D/seforim.db.zst.parts/part-001/seforim.db.zst.part` |
| Part1 resume metadata | `D/seforim.db.zst.parts/part-001/seforim.db.zst.part.json` |
| Native assembly temporary | `D/seforim.db.zst.assembling` |
| Native verified archive | `D/seforim.db.zst.part` |

Parent metadata is the original `OtzariaDownloadResumeMetadata` for release 455390662, manifest asset 782942035, with the exact original `Multipart` record. Child metadata uses the same release/tag and the actual respective part assets 782942221 /782993890. Generate any future cache metadata using the original model and encoder; do not manufacture HTTP validators or installation acceptance. All three metadata records must match the official release identity. Full-sized complete parts are accepted without inventing ETag/Last-Modified by the original reusableOffset policy; partial files require the actual original HTTP validator.

The original downloader verifies each complete part before assembling and the service verifies the whole archive before extraction. Thus an explicitly owned APFS COW cache copy can save the payload download while retaining native verification, extraction and promotion. Canonical source files must remain outside the simulator and unchanged, with independent cache inodes because the installer later deletes its successful download workspace. A symlink or hardlink into the canonical source is inappropriate.

No existing production CLI in the inspected routes accepts a cache-import directory. This document supplies the exact existing format and supported native reuse behavior; it does not claim that a cache importer has been implemented or executed. Any such bounded preparation must prove the actual owned container, exact official bytes and original metadata, then run the unchanged native installer and preserve its real output. Complete-cache reuse is not a new HTTP Range/cancellation test.

## Capacity that the original installer actually enforces

For v40 archive `C = 2,129,902,636`, the original unknown-output multiplier is 6 and safety reserve is 1,073,741,824. The multipart assembler is additionally budgeted one archive. Original `requiredDownloadCapacity` is `remaining + 6C + C + reserve`.

| Input state | Original required free bytes before download/extraction |
|---|---:|
| No retained parts |18,112,962,912|
| Both complete parts already in the valid cache |15,983,060,276|

The actual new payload peak of assembling 2,129,902,636 bytes plus extracting 4,355,063,808 bytes is 6,484,966,444 bytes before safety/other work. That observation does not replace or lower the conservative native preflight. Root must retain the full original estimate plus other live jobs' measured future growth. Existing extracted source DB/parts and existing cached APFS blocks are already consumed disk, not a second future reservation.

`INSTALL_SEARCH=0` means this application DB step does not require another full Zayit/Otzaria index extraction. Search acceptance remains separately source-qualified and must never be credited from this database-only native report.
