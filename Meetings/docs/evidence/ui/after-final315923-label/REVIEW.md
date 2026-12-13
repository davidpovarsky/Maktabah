# Visible prejoin label acceptance — build315923

## Result and exact scope

The visible name-label gate passes in all 24 combinations: Chromium160.0.8195.19, Firefox162.0 and WebKit27.2; Hebrew/RTL and English/LTR; light/dark; widths390 and1024. The name remains visible when the input is filled. The localized audio/video menus remain programmatically named. No horizontal overflow, clipped text, duplicate IDs, page errors or attempted room API requests were observed.

The overall automated report remains **18 PASS /6 FAIL**. The six failures are a distinct, real hover-state defect affecting the join button. They are preserved in report.json and are not recategorized as PASS because the primary label objective passed.

This is a focused follow-up to the108-case baseline and48-case changed-accessibility run. Home/pressed-state/persistence, room, media, chat and content tests were not repeated here.

- Artifact: pIDvknSfB4Dqyxif8-msH, source/compiled hashes unchanged throughout.
- Execution:2026-12-13T00:23:56.127Z–00:24:29.540Z.
- Driver:tests/e2e/smoke-visual.mjs --focus=prejoin-label.
- Local frontend only:127.0.0.1:4317.
-24 matrix screenshots,12 accessibility snapshots;8 additional focused hover screenshots.
- No media enabled, invitation redeemed, room created or backend operation attempted.

## Independent visual inspection

The actual Chromium English/light390 screenshot shows the persistent “Your name” label and filled input, but its join button is invisible. The actual WebKit Hebrew/dark1024 screenshot shows the normal-flow Hebrew label, filled input and visible join control. A third actual screenshot, hover-probe-light-pointer-away.png, confirms the English390 button is visible once the pointer leaves its bounds.

Comparisons in before-after-label.json retain SHA-256 values for the same screenshots from build149491 and315923. Raw baseline images remain unchanged. Screenshots are evidence from the running browser, not rendered mockups.

## Proven hover cause

In all three engines, English390/light and English390/dark happened to leave the pointer over the join control after navigation. In those six cases the enabled button has foreground equal to the paper beneath it, a measured1:1 ratio against the4.5:1 ordinary-text threshold.

A focused Chromium probe independently captured both themes in four states: after navigation, pointer away, explicit hover, and programmatic focus with pointer away. The button rectangle remains296×46 at(47,699). It is not disabled.

- Pointer away:light background rgb(46,104,85), dark rgb(166,210,182).
- Hover:computed background rgba(0,0,0,0) in both themes.
- Foreground remains light rgb(255,254,250) or dark rgb(27,38,32), identical to underlying paper.
- Matched official rule: `.lk-button:not(:disabled):hover { background-color: var(--lk-control-hover-bg); }`.
- This rule has greater specificity than the downstream `.prejoin-wrap .lk-button` override; the missing locally scoped hover variable resolves the background to transparent.
- Moving the pointer away restores the button, and explicit hover reproduces disappearance. This is a product CSS state defect, not a screenshot observer artifact.

The newly visible label shifts the button into the pointer's location and exposes the existing hover cascade. The correction belongs in the separate iTorah style layer; the official LiveKit source must stay unchanged. Keyboard focus in the probe was programmatic and is not claimed as a new physical Tab or screen-reader acceptance.

## Remaining acceptance

Only the hover-state correction needs a new focused acceptance. Labels are accepted24/24 and the earlier108-case layout baseline remains bounded to its recorded artifact. A browser-engine result is not physical Safari/iPhone/iPad, branded Chrome/Edge, public-network, native-app or complete accessibility certification.

Reference criteria: [WCAG contrast minimum](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) and [labels or instructions](https://www.w3.org/WAI/WCAG22/Understanding/labels-or-instructions.html).
