# Unsigned final owner-review preparation — PREVIEW

This is an unsigned review preview for the already published immutable source `b1e3cc800af281747d0655cafee2a1a495934548`. It is not final release approval. Root must regenerate and review the scope after the genuine qualified SDK source and NOTICE are adopted.

The helper reads exact Git objects and hash-pins the three unchanged canonical tools before import. The original generator selects the complete protected scope and renders the original full-index patches. Only manifest patch IDs are remapped: existing path IDs remain stable; new paths receive deterministic IDs above all active and historical reserved numeric IDs. Canonical patch filenames, bytes, blobs and digests remain unchanged.

The actual preview contains 77 protected paths. All 55 existing path IDs are preserved. The 26 reuse candidates passed the original public Ed25519, expiration, source and identity checks. The 51 rows requiring future review consist of 29 changed approved paths and 22 newly protected paths. Five informational entries and 19 historical proposals remain unchanged. `REVIEW_SCOPE_PREVIEW.md` is the concise full path/ID/classification inventory; its JSON also records exact blob and patch digests.

`REVIEWED_DELTA_PREVIEW.json` deliberately retains the strict eight-field schema consumed by the separately reviewed owner helper. Its `signed_count` is the planned number of future signatures, not an observation that signing occurred. `PREVIEW.json` and `RESULT.json` explicitly record zero signatures and no release authorization.

Twelve actual Oracle controls passed using this immutable source and the existing public attestations. Negative cases rejected changed signature bytes, expiration, signed source/identity conflicts, a wrong public identity, duplicate paths/IDs, aliased paths, incorrect canonical contracts and reserved historical-ID collisions. No private key was created, read or used. The canonical signer module is imported only after its hash is checked and only its pure manifest/registry precondition functions are called. Its main/signing/key-loading functions are never called.

Reproduce on a clean exact-source checkout, with a new output directory outside it:

```sh
python3 Scripts/CI/prepare-final-owner-review.py --repo /absolute/exact-checkout --source FULL_IMMUTABLE_SHA --out-dir /absolute/new-preview-directory
python3 Scripts/CI/test-prepare-final-owner-review.py --repo /absolute/exact-checkout --preview /absolute/new-preview-directory
```

The original registry and all canonical tools remain unchanged. The external preview directory retains the canonical full-index patch files and exact original registry; the committed manifest and hashes identify them without duplicating the patch closure. These receipts do not claim native app acceptance, signing, or TestFlight delivery.
