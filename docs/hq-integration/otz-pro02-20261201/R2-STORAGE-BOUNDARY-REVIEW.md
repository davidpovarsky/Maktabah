# R2 storage boundary — bounded read-only review

Reviewed R2 source `cc045dd18f56b5095fdaf9f492e0cfe8aafaa464` against common ancestor `914ac2e359a9430999638235dc99e74f4fd951ff`. This is an ownership and interaction review of the listed storage seam, not approval or execution of all 114 proposed R2 product paths.

## Compatible ownership

R2 leaves ITorahSharedContainer.swift unchanged relative to that ancestor. Our c3d identity-validation and 27fa rollback/retry changes must remain when R2 and this branch are combined. Do not replace the integrated file with the R2 preimage.

MaktabahUserDataEnvironment chooses the existing ChavrusaText App Group's SystemUserData/v1 for the original three user database families: Annotations.sqlite, SearchResults.sqlite and History.sqlite, including their WAL/SHM files. This is separate from the iTorah content corpus roots and profiles used by our database/search migration. Original annotation, saved-result and history owners keep their schema and transaction work. OTZ-PRO-02 does not introduce another user-data migration or synchronization owner.

The original SQLiteDatabase now retains the optional fileLifetime value on the actual handle. The examined annotation, saved-result and history constructors pass the original shared lease; the unchanged deinitializer finalizes cached statements and closes SQLite before stored-property lifetime ends. Existing captured connections therefore retain that same lease independently of repository references. This source analysis does not replace concurrent-process or Apple runtime tests.

Original qualified identities are imported into the R2 shared identity database without renumbering the captured negative IDs; the original TextLocator persistence key remains the identity. Our optional Reader edition selection and mode/publication guards do not create a competing canonical identity.

## Content helper and embedded provider

The extracted OtzariaDatabaseStorage struct is byte-identical after surrounding whitespace normalization: 6,328 bytes, SHA-256 `2d67cd09121603b021ebe3f8f7047e598d664eb3cf6b4523c7726d4948896950`. Its content root, staging/previous paths, multipart capacity calculations and original manifest paths are retained.

The read-only review also covered OtzariaDatabaseAccessController's observed shared selection revision and SefariaEmbeddedSharedStorage's original library directory handoff. The latter retains the original embedded provider, a shared original corpus directory, private per-host expansion, and source-qualified live path verification. It adds no alternate content provider. Native framework/runtime evidence must bind to the current combined source separately.

## Files examined and limits

Full source was read for MaktabahUserDataStorage, MaktabahUserDataFileLease, MaktabahUserDataBootstrap, MaktabahUserDataEnvironment and LegacyIdentitySharedDatabase. The exact original three SQLite consumers, SQLite handle-lifetime/deinitializer seam, database-storage extraction, selection-controller delta and embedded storage bridge were also inspected.

This ACK covers path/identity/ownership compatibility at the seam. It does not certify the R2 bootstrap on a device, all maintenance failure paths, extension entitlements, original editor save-fence behavior or distribution. The pending source-envelope request and stale draft Save review remain with the original editor owners. Unified Documents PRO-03 remains final publisher, and OTZ-PRO-03 owns R2 intake and combination.
