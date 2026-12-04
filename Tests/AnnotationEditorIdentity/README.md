# Original annotation editor identity acceptance

This focused executable compiles the production preference scope, session key and asynchronous draft-switch implementation directly. Test sessions model only the external SDK boundary. It does not replace any production editor, SDK, storage or UI.

## Reproduction and fix

The accepted identifier inputs allow distinct UTF-8 encodings that Swift considers canonically equivalent strings. Synthesized `Equatable`/`Hashable` therefore allowed a different document, account or space through either original draft-handoff identity guard. Document preference lookup and removal also treated two distinct opaque document IDs as one entry.

The two identity structs now compare opaque string fields byte-for-byte and hash the same UTF-8 bytes. The existing UUID profile identity remains part of equality and hashing. Validation, Codable fields, preference schema/version, draft handling and original editor APIs are unchanged; no migration or canonicalization is performed.

## Run

```sh
python3 Tests/AnnotationEditorIdentity/run.py --swiftc /path/to/swiftc --output-dir /tmp/otz-annotation-identity
```

The runner compiles in a unique temporary directory, applies Swift 6 mode and warnings-as-errors, and uses a unique disposable UserDefaults domain. The test source is unchanged between the recorded baseline and fixed runs.

## Verified evidence

Base: `e6d694a25cddb5683cdca075777ff71071a580f5`. Toolchain: Swift 6.4.3, x86_64 Linux.

| Source | Compile | Focused checks |
| --- | --- | --- |
| Original production files at base | exit 0 | 7 passed, 14 failed; exit 1 |
| Two identity structs with this fix | exit 0 | 21 passed, 0 failed; exit 0 |

The 21 checks include exact-byte equality/hash lookup, independently varied document/account/space/profile identities, Codable round trip, preference set/read/remove/reload isolation, optional scope/editor fallback, both original handoff identity guards, retained opaque draft bytes and a successful same-identity handoff.

`evidence/baseline.json` and `evidence/fixed.json` record exact input SHA-256 values and toolchain. Their Git HEAD field identifies the common base: the fixed run occurred before committing the production edits. The input hashes identify the tested source unambiguously. The test source hash in both is `d5bb44eab5b7faa222204baa0532bb3e4bb527d30607be414cbcbe2b07f2f60b`.

These portable checks establish the changed host behavior. Original SDK UI, Apple app builds, physical device, three-app synchronization, signing and release acceptance remain separate gates. No shared native run was started or replaced.
