# Private edition delta v1

The existing internal folder import accepts a complete folder or a delta folder.
The latter contains exactly `delta.json` and its listed changed files under their
target paths. There is no network fetch, signer, trust grant or automatic retry.

The signed app's current policy entry pins the SHA-256 of the exact manifest in
`deltaSHA256`. The unchanged and new admissions must be separately authorized.
The generation ID is lowercase SHA-256 of the canonical host policy entry
without the transport pin, omitting absent optionals. Encode using sorted keys,
compact UTF-8 JSON, unescaped slashes and standard base64 for data. The optional
`workLinks` object contains `publicKey`, `signature`, `sourceSHA256` and
`payloadSHA256`. Removing the object removes the companion from the target.

Manifest fields are `schema` equal to `maayanot.edition-delta.v1`,
`baseSHA256`, `targetSHA256` and `files`. Each changed file specifies `path`,
`size` in bytes and lowercase `sha256`. Use the same canonical JSON encoding.
No path in the manifest can extend the signed target's inventory. Omitted target
files come from the active generation. Files outside the target never carry over.
A missing compatible delta requires a complete authorized folder. A detected
invalid delta fails closed. Active and previous UUIDs remain in active.json.
An interrupted copy may leave an unreferenced UUID which is never auto-mounted
or removed by another job.

Run `bash Tests/HQ/edition-delta/run.sh` with Swift 6 and CryptoKit. Extra
compiler arguments can supply the portable test module on Linux. The script
extracts the production admission, transport, mounting and activation code.
Doubles isolate the reader, semantic engine and app services. This check
covers transport and publication only. Signed corpus integration and native
device acceptance require separate evidence.
