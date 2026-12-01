# Scope01 native archive restore replay - 2026-12-01

## Actual outcome

The existing immutable object was restored and verified at 02:19:34 UTC by actual Mac job job_56552c26865f. The complete 466,882,560-byte stream matched SHA-256 52ff8826667a2d03dae9776051d1363b9cb2543dc8d05d9d15ab6c08c7ed9dfa. Both original rclone and native tar exited zero. All 2,681 original paths, content hashes, links and native attributes matched before exact ciphertext-file and parent-directory fsync, original durable index/delete intent, and frozen-entry retirement.

The final result is 9070afa1af9a402efc9a19f2998a30b52e7b9a0e40a2f27bbd2d351270d297de. The full native VERIFIED receipt remains at the exact Mac path and hash in ACTUAL_REPLAY_PROJECTION.json (1,977,077 bytes; SHA-256 0e23178b3a27d578f3179c245f07e12f3b1e25373f35844e8a4fdb0bae514c45). That large receipt and the original full result are not represented as copied full files in this commit. The compact projection is bound to their actual hashes and includes exact retained stream/fsync records.

No capsule or product object was uploaded again. Prior successful UPLOAD, READBACK and cipher observation records were copied without modifying their recorded timestamps/PIDs and are explicitly labelled reused proof. The previous failed attempt b698a507 remains failed and preserved.

## Concrete failure and correction

The original generic pipe rejected BrokenPipeError after tar had exited zero. The new restoration-only pump continues reading and hashing until producer EOF when the extractor closes its input, still requires both exit codes zero and the complete previously verified byte count/SHA, and leaves native manifest verification mandatory. The successful real replay observed the close error at consumer close after all 466,882,560 input bytes had been read. The earlier failed attempt did not record that operation boundary.

Original stream_control.py (3b809d6a), explicit SFTP transport (4f8b1a8e) and ciphertext durability module (cc07744d) remain unchanged. Six actual child-pipe controls passed on Linux in 3.835 seconds, with the recorded synthetic-byte and Linux free-space observer boundaries. These are component evidence, not native application acceptance.

The ordinary call-site patch changes only RESTORE to use this qualified helper with uploaded after unchanged complete READBACK equality, and adds the helper to source hashes. Its inverse is byte-identical to the accepted controller. That general call-site was prepared only; no additional ordinary target was executed.

## Retained state and capacity

The previous failed extraction was separately frozen and removed as owned reproducible scratch, with durable cleanup intent and exact inode-bound native entry checks. This was not original Products retirement. The final original Debug-iphonesimulator unit was then retired only after complete fresh restore proof and the original durable recovery index.

The original xctestrun and GeneratedInfoPlistDotEnv.h remain beside the source-side recovery pointer. The metadata capsule and all earlier failures remain intact. Historical source/run association stays UNKNOWN; folder labels are not treated as provenance.

Final observed free space was 5,276,659,712 bytes. Original-unit unlink observed -36,864 bytes, so no positive physical capacity gain is attributed to it. Failed-scratch cleanup separately observed +1,656,266,752 bytes and fresh-restore cleanup +1,656,868,864 bytes. These are point observations in an active shared filesystem, not unique physical size or a capacity guarantee.

All ten referenced local process groups were absent, both remote descriptor operations explicitly returned, and handback was true. No native app, simulator, model, signing or OS system-surface acceptance is claimed.

## Custody boundaries

The initial in-memory JavaScript projection rounded 24 nanosecond integers above 2^53. The initial copier attempts refused before any repository write. A later Windows-only workflow read also refused on the locale-default codec before any repository write; explicit UTF-8 decoding preserves the original workflow bytes. This custody uses the original Python stdout verbatim and the four independently read exact raw receipts, preserving every integer and source hash; the failed copy records and precision comparison remain included. The original Mac acceptance receipts and decisions were never altered.

Only this downstream Tests/HQ evidence directory is added. Canonical phase branches and product sources are untouched. FILE_CUSTODY.json binds every copied exact receipt and reviewed source. Raw authentication/helper stderr and archive payloads are excluded. Exact recovery recipes remain in the original index and authentic projection.
