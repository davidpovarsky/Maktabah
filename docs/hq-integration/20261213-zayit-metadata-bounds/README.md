# Zayit schema3 bounded metadata component evidence

Owner: שחר / agent-ade3b7aacce14f4e92ed832ec572302e, parent אריאל / conv-1e6cdadff974452ebeaf152dab0f0728.

## Product change and original contract

The schema3 validator previously used an unbounded metadata read. The existing distribution contract limits metadata to16MiB. The one-file candidate enforces the same bound before and during descriptor reading, checks expected length and terminal EOF, and preserves supported regular-file aliases. The schema2 release validator does not read this JSON and is outside this patch.

Candidate: Vendor/ZayitSearchPort/Swift/ZayitSearchDataValidator.swift,3982B,SHA256 dd076f0781af895c6f0193b57d6ab90bc3a08eb103a64826693e999fb013224a.
Baseline schema3:2649B,SHA256 2c0f9d7387d010ba150938cd7c129522c36fce64e7fa68e885edd8b78a075b1f.
PRODUCT.patch is the exact source delta. The candidate was not part of bb1dbf1082a0823e28a22a65b6d001a1b11f64af/PR139 at test time.

## Actual execution

Mac2 job job_8f90c6915b07. Entry2026-12-13T04:26:34.858397Z; completion04:26:42.411563Z; exit0.
The complete original validator, original models, original ZayitIndexVersionAdmission.swift harness, and original manifest declaration projection were compiled with Swift6 strict concurrency. No validator reimplementation or assertion lowering.
The baseline and candidate each passed29 at-limit/control checks and3 over-limit checks. These32 per-version observations include manifest declaration checks. Baseline over-limit assertions deliberately document the old allowed behavior; they are not a product acceptance claim for that behavior.

- Exact16MiB valid JSON, using original966B metadata plus JSON whitespace: accepted by both complete validators, managed and manual paths.
- Exactly16MiB+1, still valid JSON: baseline accepted; candidate rejected, both paths.
- Schema3, schema2, missing metadata, malformed metadata, missing schema, schema4, string/bool schema, empty metadata, metadata directory, supported regular-file alias, directory alias, and unreadable file controls: all original expected outcomes held.
- No dynamic growth/truncation race was executed. Source checks cover descriptor/length/EOF handling; static runtime fixtures do not prove race behavior.

Peak sampled recursive aggregate RSS348,798,976B; maximum new allocated48,848,896B. Both compiles and all four harness runs exited0 with no owned descendants at each phase boundary.
RESULT.json:SHA256 6ddb6db437c6a8480dd703e5558d091439696e2658c8ccff425e73c5eb886974.
INDEPENDENT-CLOSURE.json:SHA256 69b8272070762c3fb971fa4032675ea84407103f2c64e5f80a2477df249bd4aa.
Independent observations04:28:02.580250Z and04:28:02.671673Z found all witnessed PID/birth identities, controller38887 and all14 process groups absent. Seven staged inputs, including runner, were unchanged. Future own RAM/NEW returned to0; retained products preserved.

Remote evidence root: /Users/m1/builds/otz-shahar-zayit-metadata-32d247ef-20261213.

## Admission review remains separate

The earlier04:22:27 pre-staging RAM refusal is preserved; no test or files were staged then.
The successful test entered under root's changed-condition instruction after original Main return886ff67a and Cherri current0, using5GiB RAM/14.1328125GiB disk total requirements. It included OS2.5/7, UNKNOWN.5/8MiB, oldOTZ6GiB disk, proposed Cherri1.5/1, and own.5/.125.
After dispatch, native Main successor2GiB/4GiB (message04:24:21, physical return pending then) and Core22 grant04:26:17 / entry notice3GiB/2GiB (notice04:26:56) were read. Root is reviewing actual timing and the original return receipts. Product behavior and physical closure stand independently; no retroactive full resource-gate PASS is claimed. See ADMISSION-REVIEW-NOTE.json.

## Scope

SOURCE/COMPONENT PASS applies to this complete Swift metadata validator experiment only. It is not a new engine/query run, SQLite corpus validation, Apple XCFramework build, app/native integration, physical-device test or TestFlight acceptance. The original19/19 engine evidence was preserved without replay. Apple package and current-consumer/app gates remain pending under Eitan/Codex ownership.

