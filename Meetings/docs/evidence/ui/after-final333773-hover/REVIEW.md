# Focused hover and keyboard acceptance — build 333773

## Exact result

Six original failing cases were rerun: Chromium 160.0.8195.19, Firefox 162.0 and WebKit 27.2, each in English/LTR at width 390, light and dark. Each case measured normal pointer-away, explicit hover and keyboard focus reached with an actual Tab key from the name input.

- Normal states: **6/6 PASS**. Text contrast: 6.4475121253:1 light, 9.3072605749:1 dark.
- Keyboard-focus states: **6/6 PASS**. The join button was focused and matched :focus-visible, with a solid 3px outline; text contrast remained above 4.5:1.
- Hover states: **0/6 PASS, 6/6 FAIL**. Background became transparent, foreground matched the paper beneath, ratio 1:1; computed --lk-control-hover-bg was empty.
- Overall cases: **0 PASS / 6 FAIL** because each case includes hover.
- 18 actual screenshots; no browser page error, attempted room API call, room redemption or media activation.
- Build ID: cs4hQ39elNJpy4OI3dSMV. Recorded code/CSS/compiled-page hashes remained stable.
- Run: 2026-12-13T01:03:25Z–01:03:44Z. Times are observations, not an isolated performance baseline.

The already accepted 24 visible-label cases and earlier 108 layout cases were not rerun.

## Independent image inspection

Actual chromium-light-hover.png visibly lacks the join button below the name. Actual webkit-dark-keyboard-focus.png shows the join button and its clear focus outline. These are screenshots from the running browser, not simulations.

Each image SHA-256 is retained in report.json. Earlier failed images remain in after-final315923-label; the new report does not erase or relabel them.

## Proven cascade cause

served-css.json records the stylesheet URLs fetched from the live frontend, their SHA-256 values and the matching built files. Both HTTP assets match their built bytes exactly. The failure is not caused by an old static asset or stale server.

The iTorah CSS does contain:

`.prejoin-wrap { --lk-control-hover-bg: var(--accent-strong); }`

However the official component sets a custom property directly on the join button:

`.lk-prejoin .lk-join-button { --lk-control-hover-bg: var(--lk-accent2); }`

An element's own property shadows the inherited wrapper property. The default LiveKit theme is not applied here, so --lk-accent2 is unresolved. The resulting hover background is transparent.

The correction must stay in the iTorah layer: provide the local property on the actual button, or supply the required scoped accent values. The official upstream source remains unchanged. Only the still-failing hover gate requires another acceptance after the coordinated fix; normal and Tab-focus results above remain bounded to this artifact.

## Scope limits

This browser-engine check is not physical Safari/iPhone/iPad, branded Chrome/Edge, VoiceOver, native UI, public-network, media or complete accessibility acceptance. It does not replace the independent room/lifecycle tests.
