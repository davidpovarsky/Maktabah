# Independent visual and accessibility review — baseline

Owner: עמית · Meetings Content & SDK / smoke-layout acceptance. Scope excludes room, chat, content, PDF, permissions, media and production acceptance owned by the integration lead.

## Executed artifact and coverage

- Production build ID: `SotTXzwz_AWeCPDYrAOSa` (coordinated final build 94232).
- Existing frontend only: `http://127.0.0.1:4317/`. No server or build was launched by this driver.
- Run: 2026-12-12 23:47:33–23:48:49 UTC. The build ID, compiled page and UI source hashes remained identical before/after.
- Chromium 160.0.8195.19, Firefox 162.0 and WebKit 27.2: 36 cases each, 108 total.
- Home: Hebrew/RTL and English/LTR, light/dark, widths 320, 390, 768, 1024 and 1440.
- Host form and prejoin: both languages/themes, widths 390 and 1024.
- Six keyboard walks verified forward/reverse focus order and visible focus indicators. Three additional runs verified language/theme changes by keyboard and persistence after reload.
- 117 real screenshots: 108 matrix cases, six keyboard focus captures, three preference persistence captures.

## Results

All 108 cases completed without horizontal document overflow, visible elements exceeding the viewport, detected clipped text, duplicate visible IDs, or unhandled page errors. The guarded matrix attempted no room API requests. Fonts loaded, headings/landmarks and document direction matched the selected language. The driver never redeemed its layout-only form inputs or clicked a media control.

The baseline is **not an accessibility PASS**. Raw machine counts are 42 passing / 66 failing cases, with failures below. These counts are screen combinations, not 66 independent defects.

### 1. Light-theme secondary text contrast

`--muted: #718079` produces insufficient contrast for 11–19px ordinary text in all three engines:

| Background | Actual ratio | Required ratio | Examples |
|---|---:|---:|---|
| `#f6f5f0` | 3.798:1 | 4.5:1 | Hero description, feature descriptions, footer policy |
| `#fffefa` | 4.108:1 | 4.5:1 | Join instructions, privacy note |
| `#eeefe9` | 3.584:1 | 4.5:1 | Unselected join/create action |

The raw reporter also flagged a brand-name span; logotypes are exempt and that row is **not** treated as a normative defect in this review. The after-fix driver excludes these logotypes explicitly and compares unrounded ratios against the threshold.

### 2. Browser-default placeholder contrast

A focused follow-up inspected actual `::placeholder` computed styles on the same running build. `placeholder-styles.json` preserves the colors, alpha, background and unrounded calculations.

| Engine | Light | Dark |
|---|---:|---:|
| Chromium | 4.566:1 — pass | 3.389:1 — fail |
| Firefox | 3.065:1 — fail | 4.869:1 — pass |
| WebKit | 2.329:1 — fail | 6.645:1 — pass |

The initial ordinary-text scan did not cover placeholder pseudo-elements. The driver now includes them, including Firefox's `color(srgb … / alpha)` representation. A local explicit placeholder color and opacity should remove this engine-dependent default.

### 3. Prejoin device menu controls lack accessible names

The actual accessibility snapshot contains two `button [disabled]` entries next to the named Microphone and Camera controls. They correspond to the original LiveKit device menus. Supply localized names from the downstream adapter without changing upstream or activating devices.

### 4. Prejoin username lacks a persistent label

The filled username field has no persistent visible label. **Correction to the first raw classifier:** its placeholder supplies an accessible name in the browser tree, so the field is not unnamed. `chromium-en-dark-390-prejoin.aria.txt` reports `textbox "Your name"`. The defect concerns the disappearing visible label, not absence of the accessible name. The driver now reports this separately as `persistent-label`.

### 5. Join/create selected state

The home accessibility tree exposes two ordinary buttons without a pressed/selected state while CSS indicates one is selected. A downstream `aria-pressed` state would make the current mode explicit. This is a manual follow-up finding, not included as an additional machine failure count.

## Independently viewed real screenshots

The reviewer directly inspected these original screenshots (not generated illustrations):

- `chromium-he-light-390-home.png`: complete Hebrew mobile layout; low-contrast secondary text confirmed visually.
- `chromium-en-dark-390-prejoin.png`: original prejoin rendered; mixed-language username fits; label is absent when populated.
- `firefox-he-dark-320-home.png`: narrow RTL layout remains complete without horizontal cropping.
- `webkit-en-light-768-home.png`: tablet-width two-column layout, readable hierarchy and retained input focus indicator.
- `firefox-en-light-1440-home.png`: desktop layout, wrapping and spacing remain intact.
- `webkit-he-dark-1024-host.png`: RTL host form, approval checkbox and dark layout remain intact.

The remaining screenshots were captured and measured automatically; they are not claimed as individually reviewed by a person or model. `screenshots.sha256.json` records original PNG hashes for before/after comparisons.

## Standards and limits

Thresholds and distinctions follow the W3C explanations for [WCAG 2.2 contrast minimum](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) and [labels or instructions](https://www.w3.org/WAI/WCAG22/Understanding/labels-or-instructions.html), checked during this review. This solid-background scan is not a full accessibility audit, and no assistive-technology session was performed.

Headless browser-engine results do not establish physical Safari/iPhone/iPad, installed branded Chrome/Edge, camera/microphone, public-network or native app acceptance. No such PASS is recorded here.

## Handoff

Proven findings and the completed baseline boundary were sent to אביגיל and אורלי. UI changes remain owned by אביגיל, and build/server boundaries remain owned by אורלי. After-fix acceptance waits for the next coordinated ready signal.
