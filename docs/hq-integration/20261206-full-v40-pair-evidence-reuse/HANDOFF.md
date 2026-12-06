# Reuse of original full-v40 paired-publication evidence

This is an evidence/source audit, not a new test run. `SOURCE-EQUIVALENCE.json` records `freshPass:false` and zero new runtime invocations. The actual original5December full-v40 service receipts are copied byte-exact, with logs, harness and source inputs.

All31 compiled Source/Vendor input files were checked against their original input hashes and against source `bc106ebfed763bcb28a5b2c57456c116d7929754` (product base08452d5).30 are byte-identical. The remaining file, ZayitSearchDistribution.swift, differs only in the later UI data controller. Its entire928-line prefix, containing the actual artifact types, validation/storage and actor service exercised by the original proof, is byte-identical; the complete controller diff is retained.

The method-specific reuse ledger covers original74-part extraction, grouped full DB/index publication and rollback, pending/expired read admission, managed cold restore, offline index-ready status, and native read-only canonical book reads. This audit does not inherit UI-controller acceptance or claim a fresh compilation of the whole current application.

The original proof retained the4,355,063,808-byte v40 database (SHA8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01) and4,108,856,448-byte native Zayit package from74 parts. Original publication tested activation-failure rollback to the previous inodes and sidecars and rejection from a separate process while publication was pending. A fresh process with networking denied restored the managed DB and original ready index, reading8259 canonical books.

Signed App Group, actual application first-run/update UI, app-owned native engine opening and device/release gates stay separate. The retained corpus was not copied, downloaded, extracted or reindexed for this audit. The currently changed UI controller is explicitly outside the reused executed methods.
