# Changed-area acceptance after build 149491

Build ID: `8E-Qbs_zpVWEAim7IIoqO`. Run completed 2026-12-12 23:58:30 UTC. Build/source hashes were stable across execution. The shared server was restarted by the integration owner, not by the smoke worker.

## Executed scope

48 cases: Chromium 160.0.8195.19, Firefox 162.0, WebKit 27.2 × Hebrew/RTL and English/LTR × light/dark × home390/1440 and prejoin390/1024. There are 57 screenshots including the keyboard and preference checks. The 108-case baseline remains the broader layout evidence; untouched room/gallery/content tests were not repeated here.

| Changed gate | Result | Evidence |
|---|---|---|
| Ordinary text contrast | PASS | No under-threshold text in 48 rendered cases |
| Placeholder contrast, including alpha | PASS | Explicit placeholder colors checked in all three engines |
| Device menu accessible names | PASS | Original audio/video menu controls have localized accessible names |
| Username programmatic label/name | PASS | Original input is associated with the downstream label |
| Username visible persistent label | FAIL | Label remains `sr-only`, measured 1 × 1 px; not visible when input is filled |
| Join/create pressed state | PASS | Guest→host→guest assertions match both buttons' `aria-pressed` values |
| Layout and keyboard | PASS within this scope | No overflow/clipping/page errors; keyboard order and indicators retained |
| Language/theme persistence | PASS | Real keyboard toggles followed by reload in every engine |

Every home case passed. Every prejoin case failed solely on the same remaining visible-label defect: 24 pass/24 fail, not 24 distinct defects. No room API request was attempted by the guarded matrix.

## Actual screenshot review and comparison

The reviewer directly viewed:

- `chromium-he-light-390-home.png`: secondary text is darker; layout and wrapping match the baseline.
- `firefox-he-light-1440-home.png`: desktop RTL form and source-focused hierarchy remain intact with improved secondary text.
- `chromium-he-light-390-prejoin.png`: full prejoin layout fits; the filled username still has no visible label.
- `chromium-en-dark-390-prejoin.png`: same missing visible label in English/dark.

`before-after.json` records exact original PNG paths and SHA-256 values. The English/dark 390 prejoin PNG is **byte-identical** before and after (`b44ab29858b114d30ec1b2877b437b27024f8382e05a409800a544a9a36e404c`), confirming that the accessibility-only label did not add a visible cue. The Hebrew/light home screenshot changed while keeping the layout intact.

## Remaining action and boundaries

The wrapper owner received the proven label finding and the completed-run boundary. The requested fix is a visible, localized persistent label associated with the original input, without editing the official LiveKit source. After that change, only the 24 prejoin combinations require revalidation. Home contrast and the broader 108-case baseline should not be rerun without another concrete risk.

The recorded 53.3-second test elapsed time is an execution diagnostic, **not** an isolated product performance baseline; functional integration tests ran concurrently. No physical Safari/iPhone/iPad, branded Edge, screen reader, media, native app, corpus or public-network PASS is implied.
