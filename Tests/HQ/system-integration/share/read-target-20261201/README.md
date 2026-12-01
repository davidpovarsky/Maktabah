# SYS-R3 original read-only Share target

Product commit: `66bbcac6da6919ad7977112038ad6f90e4872ced`

Exact original R3 parent: `744dc7b7cb053e9e9a947fc1a4e415db9ccfaaa3`

Branch: `otz/pro01-r3-read-share-target-20261201`

Owner: OTZ-PRO-01 / `/root/intents_extensions`

## Delivered behavior

Original R3 already contains the real Share activation plist and the
`MaktabahShareViewController` reader, but its manifest and project register only
Intents and Action. This change registers and embeds `MaktabahShare.appex` using
that original controller. The original Share plist remains byte-identical.

The target reuses all 148 original engine-source entries and the 18 original
Action-specific entries. Their union is 165 distinct files. It retains the same
five packages, original search-engine framework, Sefaria resource-copy phase,
and 15 resources. A new Read InfoPlist string catalog copies the exact existing
`share.title` translations: English/Indonesian “Otzaria”, Hebrew “אוצריא” and
Arabic “أوتساريا”.

The existing bundle ID is `com.davidpovarsky.chavrusatext.Share`; the existing
profile variable is `MAKTABAH_SHARE_PROFILE_SPECIFIER`. The three unchanged
App Groups are `group.com.davidpovarsky.chavrusatext`,
`group.com.davidpovarsky.itorah`, and `group.com.itorah.shared`.
Their configuration is reused; this report does not claim Apple registration,
profile approval or signed installation.

Only four product files change. No Swift source, engine, editor, user-data
store, entitlement, generator, Pods script, runtime policy, or phase flag changes.
The generated PBX adds 204 objects and five entries to existing parent arrays.
Removing only those additions yields the original PBX bytes exactly. Original
Action and Intents schemes are byte-identical.

## Actual verification

| Evidence | Actual outcome |
| --- | --- |
| Original project lookup of `MaktabahShare` | RED: target absent; original Share plist present |
| First baseline generator attempt | Timed out at the explicit 25-second subprocess limit; clean original bytes and no surviving generator confirmed |
| Original baseline generator, 21:58:06–21:58:48 UTC | PASS: original PBX and both original schemes byte-identical |
| New target generation, 21:59:50–22:00:46 UTC | PASS using unchanged original generator |
| Initial metadata validator, 22:02:43–22:02:56 UTC | 11/12; global uniqueness assertion exposed five preexisting duplicate PBX ID pairs |
| Final metadata validator, 22:04:45–22:05:00 UTC | PASS 12/12; exact preservation of old object multiplicities and bytes, every new object unique |
| Generator idempotence, 22:05:00–22:05:59 UTC | PASS: all four product files and both original schemes byte-identical |
| Apple builds, host UI tests, signing operations | 0; not executed by this work |

The duplicate pairs are already in original R3 (CloudKitSyncManager,
CloudKitSyncable and iOSHistoryView references/build entries). This additive
target preserves them exactly. The first failed validator and its source are
retained with hashes in `EVIDENCE.json`; the original product and CI validators
were not changed to obtain a pass.

`RESULT.json` contains all twelve checks, the actual 165-file source inventory,
15-resource inventory, original Git object identities and SHA-256 bindings.
Asset catalogs are bound as Git trees; they are not assigned a fabricated file
content hash.

Final validator receipt: `1a623dbfa4a8a41c9359a0ae9f271a5c2f75c5fcf35d138a91e584d3831324ce`

Idempotence receipt: `8798df4b476be9f0a79da4db9d1f14a7bcf9ebabde2930e1b33b38ec5705827b`

Unchanged target generator: `f9bd6d4b952817e7fe291579b9ace0ab9f0e5e920a341dd59b8da098ed2b4b2c`

## Product bindings

| Path | SHA-256 |
| --- | --- |
| Source/ChavrusaText/SystemIntegration/Targets/targets.json | `85ee19f98e27b4ff3c10d73ce876f42430b249be2352e8d87c449b3c1112aefa` |
| Maktabah.xcodeproj/project.pbxproj | `7eeef77c5689995048618976967cba5513b73af4b44ba45198e7a831e4efcec2` |
| Source/ChavrusaText/SystemIntegration/Share/Resources/Read/InfoPlist.xcstrings | `a96f9f5ca2147e4319cbb5a4ff897be48838f560d8ad354bcc3f9b5c01953603` |
| Maktabah.xcodeproj/xcshareddata/xcschemes/MaktabahShare.xcscheme | `6dd0d648bd7211c2dd4f9fd934937ba312f2ccf751ab445c062519c8406c654d` |

## Reproduction scope

The source-only checker reads actual original project objects and source blobs.
It does not generate files, launch a host, construct NSItemProvider substitutes,
or call an Apple/signing/network service.

```sh
python3 Tests/HQ/system-integration/share/read-target-20261201/verify_read_share_target.py \
  --root . --output /absolute/new/receipt.json
```

Use a complete source checkout with original parent `744dc7b7cb053e9e9a947fc1a4e415db9ccfaaa3`
and the original R5 identity metadata carrier
`c337e4ce3934b99293ee9949a6b867062f69354f` available. That carrier supplies only
the existing bundle/profile identity comparison; its Save/editor source closure
is not imported. The checker requires the isolated product bytes and original
source graph. Its receipt does not retroactively qualify a later integration
tree containing peer changes.

## Intake and remaining acceptance

1. Apply this additive target only after original R3 intake, preserving peer
   source/project changes. OTZ-PRO-03 candidate `78cd0ade81bafd5c014d14b97615942dc441c23f`
   is an R1-based tree; authenticated inspection found its SystemIntegration UI
   test files absent. This is not a direct cherry-pick qualification for that tree.
   Original stage snapshots are not a presumed linear merge chain.
2. The separate Safari input assertion is frozen in
   `5144daa17ffe117ea046648a33ee60faed67d0fe`. It checks the actual host selection
   in `system-share-query` before `openOriginalSource` replaces the query.
   It requires matching original UI-test preimage after R3 intake.
   The separate input cancellation repair `cb7250e031b52bdce1659483dc1839caf9ba4c66`
   must be preserved as its own source overlay; this metadata commit does not
   include or requalify it.
3. Security owns runtime admission/exporter/test-driver changes. R3 Read Share
   uses `MaktabahShareViewController` and `system-share-root`; R5 Save Share uses
   `MaktabahSaveShareViewController` and `system-share-save-root`.
   Target-name sets alone cannot identify these capabilities after promotion.
   Existing `ShareSurface` has only Action/Save and its save path asserts the
   save root, so it cannot honestly stand in for a Read Share journey.
4. Run the source-bound Share target build with original Pods/resource closure
   under the coordinated Apple allocation. Existing Action-only build evidence
   does not prove this new target or a foreign-host interaction.
5. Execute real Safari Action and Read Share journeys for the three original
   backends: assert the received selection before any replacement, compare the
   actual original search hit and renderer text, exercise actual contents and
   related/commentary locators, copy the original source back, cancel without
   losing host content, and keep the containing app closed.
6. Before writing Notes selectors, observe the real Notes share surface,
   accessibility tree and actual delivered provider payload on the allocated
   device. No such observation was available here. Existing helpers hardcode
   Safari, and `expectedSharedNote` always appends the Safari URL; that expectation
   is unsuitable for a text-only Notes activation. Extend the original driver
   from observed host behavior, then execute Notes Action and Read Share cases
   with Hebrew/RTL, iPhone and iPad evidence.

SYS-R3 remains open until these native and real-host criteria pass.
