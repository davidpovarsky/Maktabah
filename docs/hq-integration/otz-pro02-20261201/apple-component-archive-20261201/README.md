# Root Apple component archive — 1 December 2026

## Result

**BLOCKED_QUOTA_403_NO_EXTERNAL_RETRY.** The existing archive helper attempted one put and returned exit 2 at 2026-12-01T21:03:20.532965Z. Its stderr reports Google Drive 403 RATE_LIMIT_EXCEEDED for the shared client's per-project queries-per-minute quota. No successful remote receipt or readback exists. The source archive and every original input/output remain on the Mac. No source deletion, credential change, alternate-account retry, or external retry occurred.

The final local package is `/Users/m1/builds/Maktabah-otz-pro02-20261201/archive-components-20261201T203637Z-final/root-apple-components-through-20261201T203637Z.tar.gz`, 908,345 bytes, SHA-256 `114893aa8c145aa59aa05dc0186c6ec16929d0225e34c4ecffbbf8a77314e9f2`.

Its intended encrypted destination was `dev_archive_crypt:evidence/Maktabah-Otzaria/OTZ-PRO-02-20261201/root-apple-components-through-20261201T203637Z.tar.gz`; this is an intended location, not a verified stored object.

## Scope and custody

The archive has 132 verified source, input, diagnostic, result, failure, and binary files (3,431,063 raw bytes) from closed root-owned Apple component jobs through the 20:36:37Z Search candidate result. It excludes module caches, app bundles, and native UI runtime artifacts. SOURCE-MANIFEST.json records exact files, hashes and source metadata. The package uses the original metadata-preserving bsdtar operation. This package does not cover subsequent XCTest typechecking or pending storage/macOS repairs.

The first preparation failed before creating its output directory because that Python lacks os.listxattr. The second preparation caught a lower-case module-cache inclusion before upload. Its unuploaded 15,641,392-byte archive remains locally as evidence. The final preparation excluded cache path components case-insensitively and verified every retained member. Raw preparation and scope-correction receipts are retained here.

The two earlier Library archives have independent successful put/get hash receipts in `docs/hq-integration/otz-pro02-library-20261201/archive-custody-20261201`. Their successful status is independent of this failed additional put. No global archive durability is inferred from those two successes.

## Evidence

The seven files indexed by EVIDENCE-INDEX.json are byte-exact copies of the retained Mac receipts. In particular archive-run/put.stderr and put-RESULT.json preserve the actual failure, while PACKAGE-RESULT.json and SOURCE-MANIFEST.json bind the surviving local package. No native app acceptance or production timing conclusion follows from archive custody.
