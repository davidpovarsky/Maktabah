# Restored original production CI inputs

Six original controller inputs were missing from the R1 repository tree. They are restored without changing their bytes, contracts, or admission rules.

The settings receipt helper is the exact 42,922-byte Git snapshot already preserved under the original prerequisite controls. The other five files are clean tracked blobs from Oracle source 2c23de7138c002cfa4476c40303d4d6973b4b6d5; every length and SHA-256 independently matches the original source inventory already committed in this branch. RESTORED_INPUTS.json records both provenance routes and the complete controller input closure.

The preserved original admission controls were run against the current original controller and prerequisite validator on macOS. The canonical-path run executed 18 cases: 16 passed, while two historical fixture cases fail because the fixture has no later-required v40 natural-inspector receipt. Raw results and logs are retained unchanged. The first invocation also remains recorded: macOS supplied /var through an alias, which the original guard rejected; the next invocation used the resolved /private path. Neither original verifier was changed to accept missing or noncanonical evidence.

These are source and parser controls only. No Simulator, application, offline denial, Settings update, native acceptance, SDK qualification, signing, or upload was executed by this recovery. Original full-v40 phase order, prerequisite gates and pending PERF01-03 requirements remain intact. The separate R1 menu and StudyLayout native acceptance work remains NOT_RUN until genuine source-bound results exist.
