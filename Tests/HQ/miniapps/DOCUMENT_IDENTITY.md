# MiniApps opaque document identity

The original receipt journal and host persistence now compare annotation record IDs
by exact UTF-8 bytes. SQLite record IDs are opaque values; Swift's canonical Unicode
equality must not reuse a successful receipt, saved annotation, or file authority
for another byte-distinct ID.

The original plain-write guard already checks exact record bytes before an UPDATE.
That guard is unchanged. The test executes its verbatim method, including its real
SQLite admission, and confirms the existing safety control. An early harness that
omitted this guard is retained as unqualified setup evidence on the host; its
false-success UPDATE hypothesis and 9/21 count are not product evidence.

## Qualified execution

Base: e6d694a25cddb5683cdca075777ff71071a580f5.

| Original path | Before | After |
| --- | --- | --- |
| Receipt journal, real SQLite and original bridge module | 16 pass / 3 fail | 19 pass / 0 fail |
| Complete original host persistence with original plain-write guard | 15 pass / 15 fail | 30 pass / 0 fail |
| Existing receipt/transaction/new-process recovery checks | Existing accepted source retained | 8 pass / 0 fail |

Both new suites keep the same tests and boundary fixtures before and after the fix.
They cover Latin composition, Hebrew presentation forms, reordered niqqud, exact
replay, replacement rows and original saved-record/file ownership. Production
changes are seven comparisons in two existing files; no schema, engine, queue,
SDK, editor, or project-membership change.

The host suite removes only the outer iOS conditional. The full persistence body,
SQLiteDatabase, receipt journal, document model and original `requirePlainWrite`
method execute. Annotation/repository mapping, absent rich-ledger schema, and the
CloudKit queue are explicit test boundaries. The pending queue fixture writes a
real disposable SQLite table, but does not contact CloudKit. Rich SDK persistence,
UIKit, real provider sessions, full apps and releases are outside this acceptance.

The original HanlinMiniAppsBridge module is reused read-only from the existing
qualified Linux bridge build, with object SHA256
8de39aed258f811557e71c73f2141efb623ca7824f88bec18d094b7df211949c.
No SDK build or package resolution was repeated.

## Reproduce

Use the existing original bridge products and SQLite module map from the normal
MiniApps source preparation, then run:

```sh
python3 Tests/HQ/miniapps/run_document_identity_checks.py \
  --root /path/to/Maktabah \
  --bridge-products /path/to/original/bridge-products \
  --sqlite-module /path/to/sqlite-module \
  --output /path/to/new/output \
  --swiftc /path/to/swiftc
```

Each output must be a new directory. The compiler uses Swift 6 strict concurrency
and warnings as errors. Logs and manifests include source, bridge and extracted
original-method hashes. `document-identity-evidence.json` retains the qualified
raw logs and exact original command receipts from the actual execution.
