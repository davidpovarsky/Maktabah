# Original Otzaria action identity join

Product commit: `adbdcd4e146ba498124e99ef75f0ed65847e3e3f`.
Parent: `d747e4830a906385e19918bb919c648466ab5d4e`.

The original Otzaria normalizer and relationship provider use numeric
`book:<ID>` aliases, while the original catalog may use an actual file-path
stable key. System action references, related sources and commentary now join
those identities through the original book resolver with
`expectedBookId: 0`, followed by an independent canonical-key round trip.
The original book ID, root, database selection, generation and profile must
remain consistent. No backend, storage engine or editor was changed.

Reference lookup absence remains the original `ActionResolution.notFound`
value, allowing the original named-work fallback. A source mutation or
cancellation takes precedence over absence. Related-source and commentary
lookup failures remain errors. Original metadata and line positions are
retained; returned targets still require the current catalog membership.
The existing d747 text-section window fix is unchanged.

## Verification and limits

| Retained run | Actual outcome | Meaning |
| --- | --- | --- |
| baseline-01 | Harness failure after successful compilation | A duplicate synthetic dictionary key crashed the fixture; no product result credited. Raw failure retained. |
| baseline-02 | 5/12 passed; 7 failed | Exact original d747 functions demonstrate the numeric/catalog identity mismatch. |
| candidate-01 | 12/12 passed | Same corrected fixture and original assertions; subsequent review found missing absence-result semantics. |
| candidate-02 | 15/15 passed | Final source; explicit raw/contextual absence values and mutation/cancellation precedence added. |

The Swift 6.4.3 Linux compiler compiled the actual extracted original function
bodies, original full backend models, original Action identity bridge and
original ActionCore. The Core dependency was compiled once and reused only
after exact source/output hash validation. Each control compilation emitted
no warnings.

Resolver return values and source mutation callbacks are explicit synthetic
boundaries. Coordinator catalog, section, links and readiness are declarations
for these focused controls. Reader destination and relationship classification
are also explicit boundaries. These runs establish neither a production
database/provider journey nor Apple SDK, App Intents, Shortcuts UI or release
acceptance. Those original native gates remain required.

`REPORT.json` binds every retained result to its source hashes and actual
Sentinel job. The evidence directory keeps byte-exact receipts, extracted
functions and logs; complete raw input copies and binaries remain in the
declared Google handoff paths. The initial failed fixture is preserved there
and identified by its original receipt, rather than relabelled as a product
failure.

Root owns publication and integration. Cherry-pick the product commit before
consuming the separately committed controls/report. Source admission,
provisioning and the coordinated Apple queue remain unchanged.
