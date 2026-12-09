# Public search-result identity

SearchResultItem already uses its language/version-aware stableID for
uniqueId, hashing and equality. Its public Identifiable.id separately omitted
the language. The real MaktabahBackendAdapter supplies a locator, edition and
language without a provider ID, so two language variants could be distinct
values with the same public ID.

The one-hunk fix makes id return the existing stableID. It preserves explicit
provider IDs, the persisted Codable schema and the existing stable-ID algorithm.
The public fallback string changes to the already established stable identity;
no persisted id field is migrated because the original schema has none.

## Actual focused verification

The original whole model compiled with Swift 6 and the installed Apple SDK.
The harness uses the exact original CopyableResult protocol and locator
declarations, plus the whole original archive and Arabic-digit helpers.
No stand-in model or rewritten identity implementation is used.

The identical 13 cases produced 9 PASS / 4 FAIL before the patch and
13 PASS / 0 FAIL after it. Before the fix, 125 distinct model values exposed only
63 public IDs. After it, all 125 IDs are distinct. The language failure also
reproduced through the original Codable roundtrip. Controls retain explicit
provider authority, edition/backend/work/position distinctions, old payload
decoding, the encoded schema and snippet-hydration identity.

raw-model-evidence.zip retains both literal results, compiler/runtime logs,
exact compiler input copies, source hashes and patch inverse. Its SHA256 is
cf23c4d0177525d2fdb945ed1f52024974350060f667630e815146a7230b4a67. Both runs used identical compiler/toolchain and dependency/test
bytes; only the model's public-ID body changed.

Run the focused component on a Mac with the same installed Xcode:

    python3 Tests/SearchResultIdentity/run.py --root "$PWD" --output "$PWD/build/public-id-new"

## Scope and ownership

The model is upstream-owned with an existing downstream identity hook.
The actual upstream HEAD was 4203de5fd77beb119e5826e039be1a61325f7be0; merge base
a0ed0df908a6cb38bc459d4baaeb400f447b2fc4. The change is confined to that hook and reuses the
current implementation. OWNERSHIP-AND-RESULT.json records the full source
and artifact identities.

This is next-wave component acceptance. The first release candidate df9e is
unchanged. The current primary iOS grouped list already uses stableID; no
visible grouped-row loss is claimed. Real app UI, native engine pagination and
physical-device behavior remain separate acceptance gates.
