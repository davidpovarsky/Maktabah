# Targeted prejoin hover and keyboard-focus acceptance

**PASS: 6 of 6 targeted cases; 12 of 12 states.** Artifact `LCMKa2cujcI1HZzPDaN42` (build339531), executed 2026-12-13 01:10:42.663–01:10:55.870 UTC. Recorded artifact hashes are unchanged from start to end. The compiled page JavaScript hash is also unchanged from build333773; the corrected downstream CSS is the relevant input.

## Scope and results

Only the six previously failing English/LTR, 390 px prejoin cases were rerun: Chromium 160.0.8195.19, Firefox 162.0 and WebKit 27.2, each in light and dark modes. Each case explicitly places the pointer over the join button, then moves it away and uses an actual Tab key from the name field to the join button. The existing 24 label cases, 108 layout cases and functional room lifecycle cases were not repeated.

| State | Light contrast | Dark contrast | Result across engines |
| --- | ---: | ---: | --- |
| Pointer hover | 8.749590:1 | 11.499959:1 | 6/6 PASS |
| Actual Tab keyboard focus | 6.447512:1 | 9.307261:1 | 6/6 PASS, visible solid 3 px outline |

The button-level `--lk-control-hover-bg` resolves to `#215341` in light mode and `#c8e4d0` in dark mode. In the preserved build333773 result, the same six hover states had an empty variable, transparent button background and 1:1 contrast. All six keyboard-focus screenshots remain byte-identical to that earlier accepted focus state. `comparison.json` pairs all 12 before/after images by SHA-256; every on-disk image was checked against its report hash.

## Actual screenshot review

The reviewer separately opened `chromium-light-hover.png`, `webkit-dark-hover.png`, and `firefox-light-keyboard-focus.png` through the remote image reader. The join action is visible and legible in both hover representatives. The keyboard-focus representative has a clear enclosing focus ring. The visible name label remains present and the observed content fits the 390 px viewport. These are actual browser captures, not design mockups.

## Boundaries

No room was redeemed, no camera or microphone was activated, and no functional room or performance acceptance is inferred. Test-owned contexts closed at completion. This is an installed browser-engine gate; it does not establish physical Safari, iPhone, iPad, branded Chrome/Edge, VoiceOver or public-network acceptance. Earlier raw failures remain preserved, and earlier accepted label/layout/lifecycle evidence retains its original scope.
