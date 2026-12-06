# Lossless generated-source packaging

The four generated snapshots listed in LOSSLESS-SOURCE-PACKAGING.json are stored as deterministic gzip carriers in this proof-only revision. Their original bytes, including the accepted final blank line, remain exact. No source, assertion, driver, original INPUTS.json, runtime receipt or raw archive was edited. The accepted runs remain bound to their original recorded source and drivers.

Before a future authorized reproduction, materialize each complete input packet into a new owned directory:

    python3 Tests/HQ/unified-editors/unavailable-close/unpack-inputs.py --inputs Tests/HQ/unified-editors/unavailable-close/source-inputs-01 --output /absolute/owned/new-source-inputs
    python3 Tests/HQ/unified-editors/unavailable-close/unpack-inputs.py --inputs Tests/HQ/unified-editors/unavailable-close/observation-inputs-01 --output /absolute/owned/new-observation-inputs

Use those restored directories with the unchanged original drivers' --inputs argument after the original native admission. This helper invokes no compiler and executes no suite. It refuses preexisting output, symlinks, duplicate/nonrelative input names, wrong lengths and wrong original manifest hashes, then reads back every restored file. The lossless packaging verification restored and checked both complete packets only; it did not replay the accepted 46-case or 6-case suites. The existing raw archives continue to contain the original uncompressed snapshots.
