# Normal iOS workflow: exact original SDK migration contract

The six affected `WorkflowContract` methods passed against the already prepared PR36 workflow. This changes only `Scripts/CI/test-normal-ios-toolchain.py`; the workflow and its original helpers are unchanged.

## Source and result

The tested local commit is `00accdaf7e3bb946e467212084b1a3b41557f809`, published as `659630128630626c3389de40906b09678d1d7675` on parent `8b9fa36cfa24e657128a67ebd834e27558cf3e64`. Both source trees are exactly `d33429c66cc85cdecddcdc9f4a4ad8567c96d316`. The isolated local parent `66bf937266b232869fa029af927882b66a649e28` and public PR36 parent have the identical base tree `ee4a6ff7a064361579e9395eadd109aa2b0a5c35`; this metadata distinction is retained in the receipts.

The unchanged old tests executed five workflow methods: two passed and three methods produced twelve assertion/subtest failure records, with no errors. The updated tests executed six methods, all passed, with zero failures, errors or skips. All five watched source inputs remained unchanged within each execution. [RED.json](RED.json), [GREEN.json](GREEN.json), and their raw logs are original output; [ACCEPTANCE.json](ACCEPTANCE.json) describes the exact scope.

The workflow preimage is original `d7bf37267f4a26878146a45133292a5352f9ae3d`, blob `5838b3814a6723c76593c3e3f84dbcd004278d62`. The actual PR36 workflow is blob `c01e6f12e31fe611e6b3259010357077e11085ff`. Both hashes were checked against the existing original `SOURCE-REVIEW.json`; only its reviewed twenty-line workflow delta is admitted:

- The literal SDK revision moves from e004 to `73ff7415a09fa4884ac7dc7447e9a76a6b5c8548`.
- Each of the three original SDK preparation calls adds exactly `--mode application-v1` and `--application-contract package-graph-v1`; the original gitlink guard, pin and receipt output stay exact.
- The same original selector moves after checkout and before SDK preparation, so its published toolchain environment is available to the original manifest generator.

The contract compares every other top-level YAML property and the entire jobs structure without dropping selector/cache/preparation rows. It retains the exact five self-hosted labels, permissions, manual trigger, signing settings, conditions, timeouts, commands and unrelated source. The separate ordering method requires exactly the three original preparation jobs and checkout before selector before installer.

## Preserved scope

Historical `BASELINE=2f74...`, all twenty-four `RuntimeSelectionContract` methods, and the original selection functions, `Result` and `main` are byte-identical. Their seven definition hashes are recorded. **No runtime-selection method was rerun.** Only the original `WorkflowContract` class was loaded through the unchanged original `Result`, using real Git source reads and YAML parsing. No selector, installer, Xcode/simctl, App build, signing or release upload ran.

An initial setup attempt could not read a missing historical workflow blob and produced five setup errors before any contract assertion. That output is retained under [baseline-missing](baseline-missing/), separately from the actual regression RED. The exact immutable GitHub blob `99007bb1f7fae7a0326ff4eec39696d4d72e5282` was verified by SHA-256 and Git OID and materialized only in the owned clone's object store; then the original Git read succeeded. No source, ref, permission or guard was altered to resolve it. [STAGING.json](STAGING.json) also retains the unrelated partial-clone public-fetch failure, rather than claiming the local commit metadata was the public SHA.

ROOT retains PR36 and the source/native intake and release decisions. This evidence is source-contract acceptance only; full App, SDK ABI, Simulator/Device and TestFlight acceptance remain separate.
