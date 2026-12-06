# G5 — original revision history directory and explicit close retry

## Current source / execution state

Original application source: 7972b2499ced3dc80b8339a8dba8ab280a6776a2.
Retry-only source: f6b71e8a2768562161f7ca42febf7407f1d47a8f.
Independent directory-only source: eacd5ad3d10c21c8b8ad6d53dd322f19c2a073cd.
Combined product source: 3219890a4f15e647d094b0c2ac263c62f02d7942.
New isolated runtime qualification is pending; no candidate runtime acceptance is claimed here.

## Two original source defects, independently isolated

Original RevisionAttempt.prepare persists a witness, retains its URL in History,
and only then returns the prepared native owner. Its genuine onDrained callback
later persists result.json in that same captured database/annotation/attempt
directory. The exact Foundation component failed with Cocoa516/POSIX EEXIST:
directory() attempted single-component mkdir again, without admitting the already
created real directory. The actual native01 baseline retained3PASS/11FAIL, not
the predicted6/8; candidate runtime was correctly held. Diagnostic02 captured
the exact original error and witness-present/result-absent state.

The separate narrow repair admits only CocoaError.fileWriteFileExists from the
same original mkdir, then always calls the unchanged exact requireDirectory.
It retains withIntermediateDirectories:false and rejects regular files, symlinks,
other write/permission failures and removed paths. This also handles another
legitimate writer creating the directory between observations.

The original History additionally retained its failed durable Task forever, and
Receive did not forward explicit retry intent. The second repair retains the exact
original writer closure and shares one successor per observed failed generation.
No normal await automatically retries; no native invocation, new attempt,
current owner or replacement receipt is acquired. Original byte/path and
captured SQLite completion/lifetime checks remain authoritative.

## Focused verification without accepted-suite replay

All14 original case predicates/boundaries from native01 remain byte-identical.
Its original failed receipt is reused as observed source-diagnosed evidence with
freshPass:false. The new pair runs the actual directory-only commit (expected
6PASS/8missing-retryFAIL), then the final two-fix candidate (required14/14).
Four separate candidate-only directory guards cover regular file/symlink refusal,
unchanged permission error and two real concurrent witness creators.

The gate executes exact complete History and RevisionFile declarations plus exact
Attempt drain and Receive close methods. Filesystem failures/readback are real;
SDK DTOs, prepared session, UI/account handles and linked-completion are declared
boundaries. These are not SQLite/native SDK/remote ACK/UI/AppGroup/device/App
acceptance. Original G4, ImportHistory and native-revision suites are not rerun.
