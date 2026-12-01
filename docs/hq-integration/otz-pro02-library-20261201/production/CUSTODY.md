# Original v40 custody and native handoff

## Available source

Host: Google Cloud `development-server` (`host_d9371d7904a92eba`).

Sole decoded original corpus:

    /mnt/development/projects/otz-pro02-20261201/library/build/production-v40/corpus/seforim.db

| Property | Verified value |
| --- | --- |
| Size | 4,355,063,808 bytes |
| SHA256 | `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01` |
| Mode | 0444 |
| Device / inode | 2049 / 1930676 |
| mtime_ns | 1796153449772837163 |
| ctime_ns | 1796153479307977440 |
| Genuine installation sidecar | Absent |
| SQLite sidecars | Absent after the completed validator run |
| Custodian | OTZ-PRO-02 Library; root coordinates handoff to OTZ-PRO-03 |

The full-file restore proof and completed execution agree on this exact identity. A new custodian should first inspect the small receipts and stat identity. The retained result already supplies the complete hash. Copy only if the native owner needs a separate host; preserve the received hash and avoid unneeded corpus duplication. Any installed-manifest or native acceptance evidence must be recorded separately. The restored database is original release input, not an existing installed application library.

## Closed evidence

All paths below are relative to:

    /mnt/development/projects/otz-pro02-20261201/library/build/production-v40

| Path | Meaning |
| --- | --- |
| `public-recovery/RESULT.json` | Completed source restore and full decoded hash; SHA256 `64fbc19b7463a913ce14f9ac489155591abdffa40b0813e43a64ae488380318f` |
| `validator-run/RESULT.json` | Whole c3d source, original support, real v40: 2 pass / 0 fail / 0 skip; SHA256 `dd5bcf2846e3f799db68e746614170d6281b8c2068346f110aad363430608365` |
| `validator-run/inputs/` | Exact six compiled source/control files |
| `validator-run/full-v40-storage-compatibility` | Executed Linux binary; SHA256 `760fdc06c8620087811eea67435fa06b3db3a4f01277d10a451d2767040386d7` |
| `public-recovery/official-v40-manifest.current.json` | Original split manifest, SHA256 `ab51577bad2f457e24ab5f28082ba830597951ab5738a39652dec821e1dff2e3` |
| `public-recovery/seforim-schema7.db.zst.part-000` | 1,992,294,400 bytes; SHA256 `91a9985084e5217b661664c3b53c357aaf354498752bf9f7c55d93581dcc9c33` |
| `public-recovery/seforim-schema7.db.zst.part-001` | 137,608,236 bytes; SHA256 `a5469c776bae891d49dfcf33986474416b56ee739c4b0fba37ef7eb9ec53af1a` |
| `seforim-schema7.db.zst.partial` | Preserved stopped-transfer prefix, 155,639,808 bytes; SHA256 `346f0d61d1496d69772e57ab5043e5d03445c789db559debfc7143d8da00ea89` |
| `library-production-v40-evidence.tar.gz` | Small closed evidence package, excludes corpus, compressed parts, prefix and module cache |
| `PACKAGE-RESULT.json` | Evidence package byte count and SHA256, written after packaging |

The ordered compressed parts equal the original 2,129,902,636-byte archive, SHA256 `39a2b52129323ea53ac3629835c4721e25acff010a8fc971bf076a666a3b9587`. No assembled compressed archive was created on Google. The source archive on Windows remains at:

    C:\Users\DAVID\Code\Maktabah-unified-study-full-v40-20261129\seforim-schema7.db.zst

Retain the corpus, parts and closed evidence for OTZ-PRO-03. This handoff authorizes no cleanup or repeated download. Disk free was 14,339,911,680 bytes at restore completion, 19:31:19 UTC; subsequent shared-host usage can change it.

## Apple whole-file typecheck

Source implementation remains commit `9c0ca95609a7b0f77baa5d3188eca91bf97f4232`; storage source SHA256 `c3d4646c9572d3d783d96488d5c43b9fb1218965bce9d3efa9bb85190a0da313`.

The already closed component packet is:

    /mnt/development/projects/otz-pro02-20261201/library/build/otz-pro02-library-20261201/library-component-evidence.tar.gz

It is 313,651 bytes, SHA256 `a04373677d41cd92c502f9ed805d3bd8b3cfc3f364a20184da7376c390854633`. Its `linux-candidate/inputs/` directory contains the five exact files listed in [APPLE_TYPECHECK_INPUTS.json](APPLE_TYPECHECK_INPUTS.json), plus the old control source. Select the five files only; omit both control sources. The exact same five-file closure is also present in `validator-run/inputs/`.

Root should resolve the selected SDK, target and Swift compiler from the approved Mac environment, then execute the equivalent structured argument vector:

    swiftc -typecheck -swift-version 6 -parse-as-library -sdk <observed-SDK-path> -target <approved-platform-target> <five-verified-source-files>

The JSON handoff supplies the argument template and complete expected hashes. Use the same observed SDK 27 and target choices as the root-owned native lane, with a new private module cache. Resolve SDK/compiler paths through the existing Xcode toolchain. No Linux SQLite modulemap should be injected into the Apple SDK check.

This compiles the Darwin and Apple-platform conditional code without running the 84-control executable, migrations, app installation or UI. The existing frozen Apple `run.py` has no typecheck-only mode and must not be invoked for this task. AppConfigShim is the repository's existing standalone directory-lookup shim; the full app target and real entitlements remain outside this component typecheck.

No Apple job was dispatched by the Library worker. Root owns the SDK job and its actual receipt.
