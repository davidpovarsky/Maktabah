# Legacy TOC roots and current parent branch

Status: the actual Linux source component passed after an expected failing
baseline:3/7 cases and17/30 assertions →7/7 cases and30/30 assertions.
App build, native UI, physical-device and TestFlight remain NOT_RUN.

Original task: https://app.asana.com/0/0/1219849919983208/f

The original `BookConnection.swift` blob is `85015e1dd74b9b66e79b6eb3b9827df6012f6b0d`,
read byte-exact at PR138 head `c3cabbb31a720868fe12a5182107c61112850159` before
editing. It also matches the native owner's `f63536e4` source. The current
candidate is `4cea3c986f76766709e3e81ba92eb736b800a984`.

## Two source defects in the actual legacy path

`DatabaseManager` constructs legacy `BooksData` with no backend locator. The
original Reader TOC model obtains its tree through `TOCLoaderRefCount`, which
calls `getTOCEntries` and `buildTOCTree`. The original SQL selects `lvl` directly
and orders rows by `id`; these legacy `TOC` values have no explicit parent link.

First, `buildTOCTree` started with an empty root array, while its attachment
helper only visited levels above one. Ordinary level-one roots, with all their
attached descendants, were therefore absent from the returned tree. The change
seeds the existing level-one nodes only in the parentless branch.

Second, the attachment helper stopped at the first available lower level. A
deeper heading from a previous root or closed sibling branch could win over a
newer, shallower heading from the current branch. The change selects the latest
eligible predecessor ID across the original lower-level candidates. It retains
the original multi-pass traversal and candidate order when IDs tie; it does not
introduce sorting, deduplication, a level-zero policy or a corpus uniqueness
claim. Explicit-parent construction and cache behavior remain unchanged.

The earlier root-only candidate `65b936bc` is preserved under
`prepared_root_only_65b936`. It was never compiled or run. Root review of the
original driver exposed the second defect; the correct hierarchy oracle was
retained and the authorized source scope was extended. Asana claim
`1221443743834296` and extension `1221443599094748` were read back.

## Focused acceptance inputs

`acceptance/INPUT_PACKET.json` contains the exact nine inputs. `INPUTS.json`
contains their sizes, SHA256 values, Git blobs and the prepared seven-case,
30-assertion declaration. `assemble_fixture.py` copies five complete original
declarations into a Foundation receiver: the cache, public tree builder,
attachment helper, iOS end-ID helper and cache invalidator. The assembly manifest
binds each declaration to its full original product source. The original TOC,
TOCNode, LibraryBackendModels and digit conversion files compile unmodified.

The driver traverses only nodes returned by the actual builder. It covers a
single root, several roots with deeper descendants, higher-level orphan roots,
closure of an earlier sibling branch, explicit parents with entry IDs distinct
from content IDs, cache object identity and invalidation, and unchanged empty
and level-zero behavior. Each case owns a unique cache key. No separately built
test dictionary stands in for a reachable production tree.

This boundary does not compile the entire database connection or execute its
archive SQLite loader. It does not use the existing lifecycle boundary's empty
BookConnection stub. The iOS-only end-ID body is retained but inactive in both
the prepared macOS component and the Linux component. Existing 69-case UI scroll evidence is neither rerun
nor transferred to this source change. Full native/corpus/device acceptance
remains separate and the task stays open.

Shahar independently reviewed candidate4cea, Driver780bc833, the complete source
extractions and all seven cases. That is a source review, not a runtime result.
Avner owns these source edits; Ariel owns admission and execution; Eitan/Codex
retain the shared native runner, integration and release.

## Linux preparation and original refused entry

The separate Linux controller uses the same nine frozen inputs and seven
cases. It does not alter an import, model or assertion. The existing Swift6.3.3
Ubuntu24.04 toolchain belongs to Maya; her original message
`msg-34de6d6e717943f9a25775002f285e15` permits read-only use. Original acquisition
and closure receipts were read and hash-verified. No download, installation,
maintenance or shared cache write is part of this component.

The Linux budget was declared before any attempt: 1GiB aggregate RSS,
128MiB NEW allocation and 120s total, including a 15s terminal reserve.
Two compiles have 45s limits and two runs have 5s limits. The original Linux
profile preserves 1.5GiB RAM and 4GiB disk for the OS, plus all live named peer
forecasts. The user's opening 40GiB disk measurement was mistakenly described
as a fixed floor in earlier delegation; Ariel explicitly corrected that
interpretation. No independently verified 40GiB admission rule was found, and
the correction does not change any result, fixture, own runtime cap or OS
reserve. It is also preserved in Asana story `1221443746089206`.

The root Python entry drops supplementary groups, uses the existing
`chatgpt-agent` execution group GID1003, then becomes UID999 before staging or
compilation. Both the account's pre-existing membership and the parent
directory's GID1003 are checked. No account, group membership or ACL is changed.
HOME remains inherited. Temp files and module caches stay in the new private
namespace. Physical memory, allocated directory/file blocks, known process
birth identities and process groups are monitored. Actual source/resource
admission remains Ariel's decision. The archived prepared example payload is
explicitly unauthorized; the actual new grant and joined forecasts are in
`acceptance/linux/results/ADMISSION.json`.

The independent verifier ran only after actual terminal output. It
checks the nine inputs against preparation, admission and terminal hashes,
observes the original controller and known PID/birth/PG identities twice,
and preserves raw logs. A successful process closure would not be Apple,
app-build, native UI, physical-device or TestFlight acceptance. A successful
Linux algorithm result would not require rerunning the same component on Mac.

The first transport attempt used the account's primary GID991 after dropping
supplementary groups. Its original receipt records `REFUSED_BEFORE_STAGING`
with no workspace creation, compiler or test execution. Root's original
identity readback then confirmed that UID999 is already a member of the
authorized GID1003 group and the shared projects parent retains that group.
The correction uses this existing authority without changing parent
permissions. The first controller/verifier and the839-byte refusal receipt
are preserved under `acceptance/linux/prepared_before_gid_fix`; source inputs,
assertions and budgets remained unchanged. The actual later attempt used the
new explicit grant `msg-90ea6d57f540466d9b8b446b9beb5448`.

## Actual Linux execution and independent closure

Ariel operated the one actual component execution at07:03:24.253885–
07:03:40.059267UTC on13December2026. Both unchanged variants compiled with
Swift6 strict concurrency and exit0, without diagnostics. The baseline exited1
with the expected failures; the candidate exited0 with all30 assertions.

| Original case | Baseline checks passed | Candidate checks passed |
|---|---:|---:|
| Single level-one root |0/3|3/3|
| Multiple roots and nested branch selection |0/6|6/6|
| Higher-level orphan branches |2/4|4/4|
| Explicit parents and distinct entry IDs |5/5|5/5|
| Cache identity and explicit invalidation |3/3|3/3|
| Empty and level-zero policy |5/5|5/5|
| Later sibling closes earlier deep branch |2/4|4/4|

Avner then performed one independent readback at07:05:37.213636 and
07:05:37.233344UTC. Controller534099/start3474894, all21 observed child
PID/birth identities and19 phase groups were absent in both snapshots. All nine
source inputs matched preparation, admission, terminal and fresh hashes. The
12 raw files,90,136 bytes, were copied locally and checked byte-for-byte. No
fixture was rerun. Future owned RAM/NEW is zero; retained files were not deleted.

The actual result SHA256 is
`08941d0af5ec9b4cd2c8b0a67f39b9232681ee10f42f363a7bcc89a15cf53d13`;
independent closure is
`48f550aa9e4bbb55da8930615064fa10183aa4ba60125202b0d0c9636bf8d41b`.
Controllerfae43d5a and verifier8c44d1a8 used existing UID999/GID1003 authority.
The verified closure wrapperffc91a72 preserved the exact verifier body and HOME.

The sampled aggregate RSS maximum was369,393,664 bytes; the maximum budgeted
NEW allocation was21,729,280 bytes, inside the declared1GiB/128MiB envelope.
These are100ms samples, not a continuous peak or hard quota. The original raw
admission retains an older own-forecast description mentioning review hashes
a8bec/2939. Its actual controller pin, existing-group record and new grant are
fae43/999:1003/90ea; that textual difference is preserved, not rewritten. No
result from the earlier refused transport is presented as an executed test.

`ACTUAL_RESULT.json` and `acceptance/linux/results` hold the exact boundaries,
case counts, owner joins, process observations and raw logs. Historical input
and preparation manifests remain timestamped preparation records. Mac
preparation was not dispatched and should not repeat this same algorithm test.
The task remains open for full-app, actual archive/corpus and native acceptance
under Eitan/Codex ownership.
