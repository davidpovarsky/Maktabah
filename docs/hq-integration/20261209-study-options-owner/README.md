# Study option ownership across reader work changes

The existing generic options Binding writes through the current Reader view model. A retained native control could therefore change the preferences of a different work after publication switched the Reader. This affects columns, commentary size, source synchronization and side width.

The narrow change captures backend and work identity when the Binding is created. Its setter proceeds only while those two values match. A same-work section change still accepts an update against the latest preferences. The existing nil-to-nil behavior remains available; transitions into or out of a work reject a stale setter. The getter continues to read the current value. Other Reader instances remain independent.

Actual Apple SwiftUI.Binding controls compiled and executed on Mac2. The baseline produced 24 passing and 16 failing cases; the same fixture against the fix passed all 40 cases and 200 assertions. Compiler, complete preferences input, original canonical identity declarations, fixture and runner match between runs. Compile and runtime diagnostics are retained.

This is a component result. The exact generic production method is inserted unchanged into a probe using an explicit Reader publication boundary. The original options view is not rendered, persistence is not invoked, and full application acceptance is not claimed. The complete original preferences source and exact canonical declaration prefix are preserved in the raw evidence. No original acceptance assertion or guard was changed.

The case matrix covers the four actual controls over current state, latest preferences, same work/new section, different work, different backend, identity removal, identity appearance, unchanged absent identity, a freshly created control after a work change and an independent Reader. Both rejected and accepted writes compare the entire preference value, setter count and getter behavior.

The isolated source commit is recorded in COMMITTED-SOURCE-BINDING.json. It is based on first-release63ca and remains a next-wave component. The current critical R5/SDK carrier is not modified. Study task1220992695308913 and the master remain open for independent review and composed/native acceptance.

Raw evidence is preserved in RAW-CONTROLS.tar.gz with per-member hashes and read-back verification. The approximately95MB compiler module cache is reproducible and is not included. No data or other worktree was deleted. Initial Mac1 fixture setup had two command-shape failures before source mutation: no-checkout required populating the index, and sparse-checkout add does not accept --no-cone; these were resolved without changing product code. Native execution occurred only in the separately owned Mac2 worktree.
