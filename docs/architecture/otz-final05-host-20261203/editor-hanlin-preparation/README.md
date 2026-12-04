# Original editor Hanlin preparation

The existing editor preparation caller invoked the packages-v1 verification command even when its original HQ preflight authenticated application-v1 and a package-graph-v1 selector. The application reader, managed installation marker and returned/preflight inventory comparisons were therefore bypassed at this caller.

Product commit 90ec3551666a8b84785dfc777f2625c70dbaf1c6 changes only that call boundary. application-v1 delegates to the unchanged original HQ prepare_original_hanlin(config, report) initial flow. That flow already selects the reviewed contract, requires an existing managed installation, adds the original --verify-only CLI flag and publishes the proof only after all original checks. No after-build baseline is preseeded. The default and explicit packages-v1 argv/order remain unchanged.

## Actual focused results

The same eight new caller controls ran against the baseline and candidate. Baseline: eight executed, two legacy checks passed and six application checks failed. Candidate on Google: eight executed and passed, with all twelve staged source inputs unchanged before/after. The two positive cases exercise source-v1 and authenticated package-graph-v1; refusal cases exercise an unknown authenticated selector, missing original managed marker, changed managed inventory and mismatch with authenticated preflight evidence.

The test reuses the existing original HQ fixture and executes the actual original caller, HQ preparation, CLI/parser, Git-backed contract readers and receipt checks. Positive physical SDK inspection/producer proof, Apple preflight/tooling and later Pod/build operations are explicit test doubles. These are Python orchestration controls, not actual SDK installation, Apple compilation, App/native UI, signing or distribution acceptance. No existing eighteen-case HQ suite was rerun.

## Exact source and retained failures

The source snapshot uses immutable public 5ed87d0add155b22e1d8f34a5e8628638e90148c original Git objects plus the two candidate files. An initial Google staging guard detected that the isolated local parent had an older package-graph JSON and stopped before edits or test execution. The admitted run materialized the eleven exact public blobs into its own read-only input snapshot; it did not substitute that older graph or modify another owner's contract. STAGING-REFUSAL.json retains this distinction.

RED and GREEN raw logs, case outcomes, source hashes and the unchanged-source check are retained. The production SDK73ff pin/installer intake, current project generation, full App and release gates remain with their existing owners.
