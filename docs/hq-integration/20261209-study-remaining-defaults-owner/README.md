# Remaining Study defaults actions — source and component handoff

Source: 48ec587821fd933f1bff55ce5b93991ad807a7ef
Branch: otz/study-remaining-defaults-owner-05536079
Parent: 819a75c8162498146f2c60360e70a7ee627e2f84
Task: STUDY-10 (1220992695308913).

The existing Save Global and Restore Defaults actions could run after the
rendered source identity had changed. Global Save then persisted the next
reader's values; Restore replaced the next reader's complete live preferences.

Only six guard lines were added to LibraryStudyLayoutControls.swift. They
compare the already captured optional backend/work identity immediately before
the original callbacks. Their original storage calls and status logic remain
byte-exact. Same-work section/category changes, latest values, nil-to-nil,
fresh callbacks and independent readers retain their original semantics. No
store, model, engine, SDK, original gate or first-release source changed.

The same 23 original-callback/Foundation controls actually compiled and ran
on Mac1: baseline 15 PASS / 8 FAIL, candidate 23 PASS / 0 FAIL, 128 assertions.
Both compiles returned 0. All eight failures and all original outputs remain.
The fixture uses the complete original preferences/store, original canonical
identity declarations and exact callback bodies. Only the shared initializer
is reversibly bound to its existing UserDefaults constructor with a fresh
UUID suite. Reader publication, category and localized status are explicit
boundaries. Fresh store reads verify writes; there is no cold-restart claim.

Expected failing baseline processes exit before their defer. The exact
case-owned UUID domains were separately exported when present, retained with
hashes, then cleared with the normal defaults tool. Verified empty case-owned plist
files are removed after their bytes are retained; no other path is removed. No preexisting or user
domain was read or changed. The receipt covers all 46 actual process suites.

Original mode28 and generic40 compiler input closures are re-derived from the
unchanged exact committed projection blocks and match their prior actual
receipts byte-for-byte. They were not rerun; no combined 91-case suite is
claimed. Original full app/Study UI, two-window and restart gates remain open.
The whole Controls file changed outside those tested projections.

Raw archive: 232 files; 295059 bytes;
SHA256 d29f6ec3f2882aa74fdb4b26907ecb5ddbc63809c78c223944c9a42dc184c2f3.
Every raw member was read back and verified. All committed test/source blobs
match the actual candidate inputs. Independent source/component review is
pending. This is an isolated next-wave fix; first release f8cde is unchanged.

## Independent review

Root accepted the exact source/component scope under PEER-REVIEW.json. The
work identity fence does not establish a same-work mount-generation guarantee.
Rendered UI, two-window, restart and composed native qualification remain
separate gates. This documentation successor changes no product/test bytes.
