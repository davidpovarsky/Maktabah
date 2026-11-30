# Original SDK retry: simulator boot timeout and cancellation

The one authorized retry used an empty audit commit with the identical full Git
tree of source65bc46aa. The actual GitHub-hosted job was cancelled after42m28s;
both Release variants were skipped. This is not a qualified SDK distribution.

The retained original command records show the external consumer build and
signature verification passed. Its owned simctl boot returned0, then bootstatus
timed out at the original600-second deadline. The command had no reaped return
code after bounded drain. The final observer also saw ps snapshot timeouts.
17.54GB of disk remained. These observations do not establish why the simulator
or process stalled, or who/what initiated GitHub cancellation.

The240-minute job timeout and cancel-in-progress=false were unchanged. No newer
producer run existed at final inspection. No current-run terminal/private packet
was present in the original private release. Full raw job logs and the exact
official diagnostic artifact are retained here; none grants SDK, app, native UI,
performance, Release or TestFlight acceptance.

No subsequent producer, threshold modification or source repair was launched.
