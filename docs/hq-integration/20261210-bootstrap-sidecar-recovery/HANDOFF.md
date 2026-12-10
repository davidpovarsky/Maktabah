# Bootstrap resume sidecar recovery — current candidate

Source task: 1219682272017128. Parent conversation: conv-04cf8e1ad1bb45cc977bc57b0b50cbca.

## Product result

Commit 07905c391e3947a75cea95f88c79cfb474bdf3b9 fixes an endless retry when existing download resume metadata contains undecodable JSON. Only JSON DecodingError is interpreted as absent metadata. The original preparation policy then retires unidentifiable temporary download bytes before starting the selected release. Real Data(contentsOf:) and write failures still propagate. Valid resume identity, selected checksum, multipart accounting and offline read-only behavior are retained. This is a downstream helper change, not another downloader or database engine.

## Actual first execution of retained original tests

The exact previously prepared de65040 18-case fixture and runner were recovered unchanged. Their SHA256 identities are respectively 7ca63dfe69c1b58d6c95580932717d1938a7334da81a010a116802c940638c33 and d5ee995149fc66a1fb75ea7f750c6fd464c9a499e42025dcabc327a0bce80331. These had not previously run.

At 2026-12-10 15:08:54–15:09:00 UTC, native Mac1 job job_b50f6c8f2222 compiled both phases successfully and ran the same 18 cases/68 assertions. Baseline fb8e280c7dc06e341b3e81e180441bb2bfef84c1: runtime exit1, 9 PASS/9 FAIL. Candidate07905c3: runtime exit0, 18 PASS/0 FAIL. Both owned process groups were empty after completion. The retained raw baseline failures are intentional and establish the product regression.

Cases cover fresh/matching/missing/different identity, six corrupted JSON forms, repeated retry, valid/corrupt offline discovery, real directory-read and parent-write errors, and valid multipart cached identity. Original complete DTO/policy files and exact downloader member projections are byte-bound in SOURCE.json; projection inversion was exact. An unused installation-profile initializer is the sole compile boundary. No HTTP request, database install, extraction, library activation, app UI or physical device was executed. These broader tasks remain open.

## Custody

RAW-NATIVE.tar.gz contains the original binaries, inputs, generated units, commands, logs, disposable fixture files and supervisors. 439211 bytes; SHA256 d7d26c1654f9b89489e952cb719a26d990f96ccf89164c4b25ef4977c2b883b9. Independent QA verified all101 payload entries and all102 tar file entries without rerunning tests. The first encrypted upload failed403 due to a shared Google Drive quota and is retained. After a quiet period job_ff84a8eabec6 succeeded: put0/get0, separate restored object exact size/SHA. Logical path dev_archive_crypt:evidence/Otzaria/bootstrap18-07905c39-20261210/bootstrap18-native-07905c39.tar.gz. All originals remain preserved.

Baseline RESULT SHA256: 76e93a96e15d5f8209f4f40fbb4a1035e3fff2e57931f3fd711a924aa196416b. Candidate RESULT SHA256: 0123841a252e8329b7020dc759d11624573da4e4344cb8f331848c9c463129d9.

Independent review by /root/performance_native_qa found no bounded source defect and reconciled source, compiler inputs, outputs, binaries and supervisor terminal status. This is component acceptance only. No claim is made that the release candidate or full native product has been accepted. Rollback is the single product commit; user data and installed databases were never opened.
