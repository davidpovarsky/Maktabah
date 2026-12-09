# Original FTS deletion failure recovery

## Verified change

The existing `appendBookToUnifiedFTS` discarded the error from deleting the old `archive_fts` rows. It then deleted the old `archive_index` mapping, inserted replacement rows and published current FTS metadata. A later retry could no longer find the orphaned old token rows through `archive_index`.

Source f35b67136d0e04fbb12e287e0a22a5b8dfbcf5f8 removes only the question mark from the existing optional `try`. The original transaction, SQLite helper, source reader, normalizers, insertions and metadata producer remain byte-for-byte unchanged otherwise. The real native error now reaches the original rollback and caller. No replacement engine or schema is introduced.

## Actual paired native evidence

- Baseline source: c89bb1edfc9fe37750e91ca406be127ba905eea7; 1 PASS / 4 FAIL, compiler exit 0.
- Fixed source: f35b67136d0e04fbb12e287e0a22a5b8dfbcf5f8; 5 PASS / 0 FAIL, compiler and runtime exit 0.
- Same five cases, runner, genuine SQLite 3.54.0, original qualified Zstd library and toolchain. Compiler/runtime stderr are empty in both runs.
- Cases: connection-scoped native deletion refusal; original contentless FTS5 schema refusal without an injected fault; WAL reopen; original outer transaction rollback; same-connection retry; ordinary replacement preserving the other book.
- The original contentless schema test uses SQLite's actual unsupported DELETE behavior. It is not proof that an installed current Otzaria production corpus has that schema.

The raw ZIP contains 63 read-back verified files, 960030 bytes, SHA-256 `a6bee11e8ea8bf538a6e8191bd0ce3b942b9fc348b10ef6a281f7db58b267538`. It retains both terminal results, the genuine binaries, complete compiled source inputs and disposable WAL fixtures. Original working evidence remains protected under this worktree's build directory.

## Current-release applicability and required next wave

Frozen first-release source `5b4958cf0f411c6ab93b241fac67f14b637f6942` has the original ArchiveDatabaseTools blob `a5ac1b81adb4820e298868cddbfb313bbd62572e`, identical to approved base157729 and pinned upstreama0ed. It contains this defect and the earlier read-status/text-binding defects. This branch includes both existing tested fixes `2b48854fe570943cd3135c0de5e9778d45a5a001` and `5cb6a69bee58492064efa6cc71eeadc51a98b340` as ancestors; preserve them as one coherent next-wave source.

Current full Otzaria database/index installation composes its original OtzariaDatabaseInstaller and Zayit installer, without ArchiveDatabaseTools. MaktabahBookUpdateSafety rejects all three registered backend IDs before original book-update writes. Normal loaded Otzaria iOS reading/bulk actions return through OtzariaNavigationAdapter/OtzariaLibraryPolicy; both Sefaria backends have their original offlineWork providers. The separate legacy BookArchiveIntegrator fallback is not globally backend-guarded; unsupported/uninitialized-bridge legacy routes remain a reachability limitation. No supported full-Otzaria installation gate failure was demonstrated by this component pair, and no blanket unreachability is asserted.

The coordinating root explicitly retained the existing first-candidate boundary after this review. These are REQUIRED next-wave data-safety repairs, not optional work. Integrate and complete source/native/installer/full-product acceptance immediately after the first release. The earlier 9/9 read and 9/9 binding results remain attributed to their exact original inputs; they were not relabelled as reruns of this commit.

## Owner and integration boundaries

ArchiveDatabaseTools was unchanged from pinned upstream in the existing119-path owner packet, so it is absent from that packet. Integrating these changes adds a new protected upstream path and requires a genuine owner attestation; no existing F816 signature covers it, and no signing/gate change was made. TestFlight, full corpus, signed-app UI, physical-device and broader soak acceptance remain separate and open.

Tasks: 1219613714507780 and 1221095673623390. Reporter: conv-05536079ea71494bb9862d9f36d2bbcd / agent-c3d94d7ca8294af6924a8b4cb0199d79.
