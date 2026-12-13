# Preserve newer legacy identities during delayed persistence

The original Registry captures a snapshot separately from its persistence lock. A delayed snapshot could overwrite a newer public flush, and a mutation admitted during flush could lose its queued persistence callback. The change admits and acknowledges snapshot generations under the existing recursive write lock and reschedules any newer mutation after flush. CrossBackendBookIdentityIndex is unchanged by this commit.

## Actual component regression

On 13 December 2026, Mac2, Apple Swift 6.4 / macOS SDK27, the same seven cases and 29 assertions executed against the whole original Registry and Models source:

- Baseline e10c5af8654ce64b7a382323e993f4b373fb46e6: 2 passed, 5 failed; 15 failed assertions; runtime exit1.
- Candidate 4d29fff1a26c4aea3f3ec9258d4a1e655944fd2f: 7 passed, 0 failed; 29/29 assertions; runtime exit0.
- Both Swift6 strict-concurrency compiles exited0 with empty diagnostics. Original RESULT SHA256 278cbeb7bdf3f2a0bae638c78db5d5236929d7cf177ff3d32a5334422593dd74.

The fixtures call actual product persistence methods through a same-file private extension to force legal snapshot interleavings. They use real Foundation UserDefaults and reload the public Registry. Unused shared-database ports trap if invoked. No persistence algorithm is reimplemented. Append the Driver to the whole Registry file and compile it with the unchanged LibraryBackendModels and CompileOnlyPorts; exact compiler argv is preserved in RESULT.json and the executed bounded controller is retained here.

This is Apple Foundation component evidence. It does not establish full application BUILD, NATIVE UI, PHYSICAL or TestFlight acceptance; those remain NOT_RUN. Shared SQLite authority and existing historical suites were not rerun.

## Resource evidence boundary

The raw controller field observed_peak_aggregate_rss_bytes is preserved unchanged for provenance, but its monitor selected the current process group plus controller. It did not independently enumerate every descendant group. Treat its value only as the observed scoped sample; an aggregate-RSS budget PASS is not claimed. Admission retained the declared foreign reservations and measured pressure1. The independent terminal read found the controller, all recorded child PIDs/groups and all compilers absent. The next distinct check uses descendant-aware monitoring; no accepted component test is repeated to relabel this limitation.

Ariel owns integration in PR138. Eitan/Codex retain current app validation and release.