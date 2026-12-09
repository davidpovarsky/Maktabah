# Abort failed compressed book-text conversion

## Ready for a later product wave

This isolated change extends ab852cc313efd786b92780c8d512f7cc0c0696df on
otz/book-nass-492f9042, at /Users/m1/builds/otz-book-nass-492f9042 on Mac2.
It does not modify the frozen first-recovery release, SDK, or owner-signing packet.

The original private bindCompressedNass treated an undecodable non-NULL value
or compression failure as SQL NULL and ignored SQLite binding return codes.
The actual native baseline committed TEXT bytes 61FF0062 as NULL. A later
malformed row committed earlier compressed rows plus NULL. Binding a real
1,387-byte original Zstd result under an actual SQLite length limit also
committed NULL because SQLITE_TOOBIG was discarded.

Only the existing binder and its sole caller change. The binder throws on
decoding/compression failure, checks the size conversion and every binding
result, and explicitly retains empty BLOB storage through sqlite3_bind_zeroblob.
Genuine SQL NULL remains SQL NULL. The caller propagates the error through
the existing original transaction. Compression, decoding, schema, provider
admission and all other importer behavior remain original.

## Actual native evidence

The same eight frozen cases produced **2 PASS / 6 FAIL before** and
**8 PASS / 0 FAIL / 0 SKIP after**. Both compilations exited 0.

| Phase | Native job | Runtime exit | RESULT SHA256 |
|---|---|---:|---|
| Original | job_e4d2008ba9b3 | 1 | 79ac58e2b0182378033f4b8d1c73159bc1250f50d4962420ec99a83f793e5361 |
| Corrected | job_d9d5f7eb25d2 | 0 | 401d5bae8adf1acb82f7ffa94a075859266a04e4c6f6bd27c7b1983300539cf0 |

Apple Swift 6.4.2 from Xcode 27.2 compiled the complete original private
copy/binder and transaction members with the whole original SQLiteDatabase,
ZstdDecompressor, ZSTDContextWrapper, ZstdShim and AppLogger files. The native
runtime used SQLite 3.54.0.

Cases cover original Unicode/NUL compression and decompression, empty TEXT versus
SQL NULL, malformed TEXT at the first and a later row, actual SQLITE_RANGE for
nonempty/empty/NULL bindings, actual SQLITE_TOOBIG with original rollback,
and WAL close plus read-only reopen. The two valid control results are
byte-identical across both executions. Failed conversions now leave zero
copied/audit rows and preserve source value bytes.

No compressor was mocked. The authentic existing 1.5.7 native archive was reused:
source pin f8745da6ff1ad1e7bab384bd1f9d742439278e99,
archive SHA256 3a40f92afbff0a767a4300e59cee3836e2ae891f27502f33297e90d990c7f790.
The original result and all 74 manifest source members were verified. This
archive retains its original Xcode 27.0 producer provenance; no dependency
rebuild or claim of reproducing an app binary is made.

The fixture receiver and direct accessors invoke complete original private
members. They do not authenticate or enable a provider and do not claim a full
convertBookDatabase entry-point run. No production library or user DB was opened.
Existing backend/schema/digest/migration admission stays unchanged.

## Source and raw custody

Only the importer changes among 14 frozen input files. The harness/oracles,
compiler and native dependency match. Of 15 original member extractions, only
the binder and its copy-loop caller differ. Removing those two exact hunks
recovers the complete preimage.

- Product before SHA256: c103f2e2e819e2c8e93d03f5de29e2f5e13f5f537e117271ce28a3d4d2a43e3d.
- Product after SHA256: 6c1bd51e7dda66e7a611f4fddfe49033e509941dae733eec943c105e8b1b4c1a.
- Product after Git blob: 2771267c05ba4ee93b7384c9b9bb5488fb0a1cd4.
- Frozen test SHA256: 1445c7b8872fc70ae9f761e480921a474b35d13bdb32313a49094586010cb57b.
- Qualification SHA256: de1d3c09a7b6418a5ce6bd8dfdca5de7b0615320d871f128c3e76df7d231cbac.
- Raw archive: 83 members, 950,296 bytes, SHA256
  72209e01cf77c942aedb86f30980ea75a0f8565b842ee74bcf2ef728ede8d857.
  Every member was read back and matched its byte count and SHA256.

The readable directory contains the original results, input inventories and
compiler/runtime logs. RAW-EVIDENCE.tar.gz retains all inputs, generated original
member sources, real binaries, owned SQLite fixtures, actual commands, resource
admission and terminal receipts. The first capacity check job_f4c15f333b64
stopped before compilation on an unrelated GSD xcodebuild. That preparation
failure remains distinct. Read-only ownership and memory/disk checks then allowed
this small serial fixture at reduced priority; the other owner was not interrupted.

The independent /root/product_native_backlog source review passed for the exact
corrected source: sole caller, binding lifetimes, NULL/empty distinction and
original transaction propagation. The reviewer made no edits or test executions.

## Upstream and remaining scope

Live upstream HEAD was 4203de5fd77beb119e5826e039be1a61325f7be0; merge base is
a0ed0df908a6cb38bc459d4baaeb400f447b2fc4. The original compressed binder was
byte-identical to that upstream before correction. OWNERSHIP_AND_BASELINE.json
records why the original private error boundary requires a narrow fix rather
than a duplicate importer. PRODUCT.patch contains the exact protected-file delta.

The prior 13 scalar-copy cases from ab852 remain historical evidence; they were
not replayed or relabelled. This suite qualifies the changed compressed path.
Full provider update, cross-file recovery, app UI, physical devices and release
acceptance remain open. Compressor allocation failure, nil-statement misuse
and multi-GiB compressed output were not injected.

This branch depends on ab852. When composing it with the separate FTS-NEAR
e09e9696 branch, preserve both branches' suite additions in the existing
tools/hq-sqlite-acceptance.py. The FTS production parser does not overlap.

Source task https://app.asana.com/0/0/1220539610434045 remains open.
