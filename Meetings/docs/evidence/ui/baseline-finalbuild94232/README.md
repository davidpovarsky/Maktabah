# Browser-engine visual and accessibility smoke

Unauthenticated home/host/prejoin layout and accessibility smoke only

Started: 2026-12-12T23:47:33.237Z
Finished: 2026-12-12T23:48:49.685Z

## Scope limits

- Browser engine results are not physical Safari/iPhone/iPad, branded Chrome/Edge, screen-reader, media, room or production acceptance.
- Contrast measurement covers visible text on solid opaque backgrounds; automated structural checks are not a complete accessibility audit.
- Layout-only invitation/name strings are unredeemed test inputs, never production content.

## Results

{
  "cases": 108,
  "passed": 42,
  "failed": 66,
  "uniqueFindings": 9,
  "engines": [
    {
      "name": "chromium",
      "version": "160.0.8195.19",
      "status": "completed"
    },
    {
      "name": "firefox",
      "version": "162.0",
      "status": "completed"
    },
    {
      "name": "webkit",
      "version": "27.2",
      "status": "completed"
    }
  ]
}

| Case | Result | Scroll/client width | Screenshot |
|---|---|---|---|
| chromium-he-light-320-home | fail | 320/320 | chromium-he-light-320-home.png |
| chromium-he-light-390-home | fail | 390/390 | chromium-he-light-390-home.png |
| chromium-he-light-768-home | fail | 768/768 | chromium-he-light-768-home.png |
| chromium-he-light-1024-home | fail | 1024/1024 | chromium-he-light-1024-home.png |
| chromium-he-light-1440-home | fail | 1440/1440 | chromium-he-light-1440-home.png |
| chromium-he-light-390-host | fail | 390/390 | chromium-he-light-390-host.png |
| chromium-he-light-390-prejoin | fail | 390/390 | chromium-he-light-390-prejoin.png |
| chromium-he-light-1024-host | fail | 1024/1024 | chromium-he-light-1024-host.png |
| chromium-he-light-1024-prejoin | fail | 1024/1024 | chromium-he-light-1024-prejoin.png |
| chromium-he-dark-320-home | pass | 320/320 | chromium-he-dark-320-home.png |
| chromium-he-dark-390-home | pass | 390/390 | chromium-he-dark-390-home.png |
| chromium-he-dark-768-home | pass | 768/768 | chromium-he-dark-768-home.png |
| chromium-he-dark-1024-home | pass | 1024/1024 | chromium-he-dark-1024-home.png |
| chromium-he-dark-1440-home | pass | 1440/1440 | chromium-he-dark-1440-home.png |
| chromium-he-dark-390-host | pass | 390/390 | chromium-he-dark-390-host.png |
| chromium-he-dark-390-prejoin | fail | 390/390 | chromium-he-dark-390-prejoin.png |
| chromium-he-dark-1024-host | pass | 1024/1024 | chromium-he-dark-1024-host.png |
| chromium-he-dark-1024-prejoin | fail | 1024/1024 | chromium-he-dark-1024-prejoin.png |
| chromium-en-light-320-home | fail | 320/320 | chromium-en-light-320-home.png |
| chromium-en-light-390-home | fail | 390/390 | chromium-en-light-390-home.png |
| chromium-en-light-768-home | fail | 768/768 | chromium-en-light-768-home.png |
| chromium-en-light-1024-home | fail | 1024/1024 | chromium-en-light-1024-home.png |
| chromium-en-light-1440-home | fail | 1440/1440 | chromium-en-light-1440-home.png |
| chromium-en-light-390-host | fail | 390/390 | chromium-en-light-390-host.png |
| chromium-en-light-390-prejoin | fail | 390/390 | chromium-en-light-390-prejoin.png |
| chromium-en-light-1024-host | fail | 1024/1024 | chromium-en-light-1024-host.png |
| chromium-en-light-1024-prejoin | fail | 1024/1024 | chromium-en-light-1024-prejoin.png |
| chromium-en-dark-320-home | pass | 320/320 | chromium-en-dark-320-home.png |
| chromium-en-dark-390-home | pass | 390/390 | chromium-en-dark-390-home.png |
| chromium-en-dark-768-home | pass | 768/768 | chromium-en-dark-768-home.png |
| chromium-en-dark-1024-home | pass | 1024/1024 | chromium-en-dark-1024-home.png |
| chromium-en-dark-1440-home | pass | 1440/1440 | chromium-en-dark-1440-home.png |
| chromium-en-dark-390-host | pass | 390/390 | chromium-en-dark-390-host.png |
| chromium-en-dark-390-prejoin | fail | 390/390 | chromium-en-dark-390-prejoin.png |
| chromium-en-dark-1024-host | pass | 1024/1024 | chromium-en-dark-1024-host.png |
| chromium-en-dark-1024-prejoin | fail | 1024/1024 | chromium-en-dark-1024-prejoin.png |
| firefox-he-light-320-home | fail | 320/320 | firefox-he-light-320-home.png |
| firefox-he-light-390-home | fail | 390/390 | firefox-he-light-390-home.png |
| firefox-he-light-768-home | fail | 768/768 | firefox-he-light-768-home.png |
| firefox-he-light-1024-home | fail | 1024/1024 | firefox-he-light-1024-home.png |
| firefox-he-light-1440-home | fail | 1440/1440 | firefox-he-light-1440-home.png |
| firefox-he-light-390-host | fail | 390/390 | firefox-he-light-390-host.png |
| firefox-he-light-390-prejoin | fail | 390/390 | firefox-he-light-390-prejoin.png |
| firefox-he-light-1024-host | fail | 1024/1024 | firefox-he-light-1024-host.png |
| firefox-he-light-1024-prejoin | fail | 1024/1024 | firefox-he-light-1024-prejoin.png |
| firefox-he-dark-320-home | pass | 320/320 | firefox-he-dark-320-home.png |
| firefox-he-dark-390-home | pass | 390/390 | firefox-he-dark-390-home.png |
| firefox-he-dark-768-home | pass | 768/768 | firefox-he-dark-768-home.png |
| firefox-he-dark-1024-home | pass | 1024/1024 | firefox-he-dark-1024-home.png |
| firefox-he-dark-1440-home | pass | 1440/1440 | firefox-he-dark-1440-home.png |
| firefox-he-dark-390-host | pass | 390/390 | firefox-he-dark-390-host.png |
| firefox-he-dark-390-prejoin | fail | 390/390 | firefox-he-dark-390-prejoin.png |
| firefox-he-dark-1024-host | pass | 1024/1024 | firefox-he-dark-1024-host.png |
| firefox-he-dark-1024-prejoin | fail | 1024/1024 | firefox-he-dark-1024-prejoin.png |
| firefox-en-light-320-home | fail | 320/320 | firefox-en-light-320-home.png |
| firefox-en-light-390-home | fail | 390/390 | firefox-en-light-390-home.png |
| firefox-en-light-768-home | fail | 768/768 | firefox-en-light-768-home.png |
| firefox-en-light-1024-home | fail | 1024/1024 | firefox-en-light-1024-home.png |
| firefox-en-light-1440-home | fail | 1440/1440 | firefox-en-light-1440-home.png |
| firefox-en-light-390-host | fail | 390/390 | firefox-en-light-390-host.png |
| firefox-en-light-390-prejoin | fail | 390/390 | firefox-en-light-390-prejoin.png |
| firefox-en-light-1024-host | fail | 1024/1024 | firefox-en-light-1024-host.png |
| firefox-en-light-1024-prejoin | fail | 1024/1024 | firefox-en-light-1024-prejoin.png |
| firefox-en-dark-320-home | pass | 320/320 | firefox-en-dark-320-home.png |
| firefox-en-dark-390-home | pass | 390/390 | firefox-en-dark-390-home.png |
| firefox-en-dark-768-home | pass | 768/768 | firefox-en-dark-768-home.png |
| firefox-en-dark-1024-home | pass | 1024/1024 | firefox-en-dark-1024-home.png |
| firefox-en-dark-1440-home | pass | 1440/1440 | firefox-en-dark-1440-home.png |
| firefox-en-dark-390-host | pass | 390/390 | firefox-en-dark-390-host.png |
| firefox-en-dark-390-prejoin | fail | 390/390 | firefox-en-dark-390-prejoin.png |
| firefox-en-dark-1024-host | pass | 1024/1024 | firefox-en-dark-1024-host.png |
| firefox-en-dark-1024-prejoin | fail | 1024/1024 | firefox-en-dark-1024-prejoin.png |
| webkit-he-light-320-home | fail | 320/320 | webkit-he-light-320-home.png |
| webkit-he-light-390-home | fail | 390/390 | webkit-he-light-390-home.png |
| webkit-he-light-768-home | fail | 768/768 | webkit-he-light-768-home.png |
| webkit-he-light-1024-home | fail | 1024/1024 | webkit-he-light-1024-home.png |
| webkit-he-light-1440-home | fail | 1440/1440 | webkit-he-light-1440-home.png |
| webkit-he-light-390-host | fail | 390/390 | webkit-he-light-390-host.png |
| webkit-he-light-390-prejoin | fail | 390/390 | webkit-he-light-390-prejoin.png |
| webkit-he-light-1024-host | fail | 1024/1024 | webkit-he-light-1024-host.png |
| webkit-he-light-1024-prejoin | fail | 1024/1024 | webkit-he-light-1024-prejoin.png |
| webkit-he-dark-320-home | pass | 320/320 | webkit-he-dark-320-home.png |
| webkit-he-dark-390-home | pass | 390/390 | webkit-he-dark-390-home.png |
| webkit-he-dark-768-home | pass | 768/768 | webkit-he-dark-768-home.png |
| webkit-he-dark-1024-home | pass | 1024/1024 | webkit-he-dark-1024-home.png |
| webkit-he-dark-1440-home | pass | 1440/1440 | webkit-he-dark-1440-home.png |
| webkit-he-dark-390-host | pass | 390/390 | webkit-he-dark-390-host.png |
| webkit-he-dark-390-prejoin | fail | 390/390 | webkit-he-dark-390-prejoin.png |
| webkit-he-dark-1024-host | pass | 1024/1024 | webkit-he-dark-1024-host.png |
| webkit-he-dark-1024-prejoin | fail | 1024/1024 | webkit-he-dark-1024-prejoin.png |
| webkit-en-light-320-home | fail | 320/320 | webkit-en-light-320-home.png |
| webkit-en-light-390-home | fail | 390/390 | webkit-en-light-390-home.png |
| webkit-en-light-768-home | fail | 768/768 | webkit-en-light-768-home.png |
| webkit-en-light-1024-home | fail | 1024/1024 | webkit-en-light-1024-home.png |
| webkit-en-light-1440-home | fail | 1440/1440 | webkit-en-light-1440-home.png |
| webkit-en-light-390-host | fail | 390/390 | webkit-en-light-390-host.png |
| webkit-en-light-390-prejoin | fail | 390/390 | webkit-en-light-390-prejoin.png |
| webkit-en-light-1024-host | fail | 1024/1024 | webkit-en-light-1024-host.png |
| webkit-en-light-1024-prejoin | fail | 1024/1024 | webkit-en-light-1024-prejoin.png |
| webkit-en-dark-320-home | pass | 320/320 | webkit-en-dark-320-home.png |
| webkit-en-dark-390-home | pass | 390/390 | webkit-en-dark-390-home.png |
| webkit-en-dark-768-home | pass | 768/768 | webkit-en-dark-768-home.png |
| webkit-en-dark-1024-home | pass | 1024/1024 | webkit-en-dark-1024-home.png |
| webkit-en-dark-1440-home | pass | 1440/1440 | webkit-en-dark-1440-home.png |
| webkit-en-dark-390-host | pass | 390/390 | webkit-en-dark-390-host.png |
| webkit-en-dark-390-prejoin | fail | 390/390 | webkit-en-dark-390-prejoin.png |
| webkit-en-dark-1024-host | pass | 1024/1024 | webkit-en-dark-1024-host.png |
| webkit-en-dark-1024-prejoin | fail | 1024/1024 | webkit-en-dark-1024-prejoin.png |

## Proven findings

- **text-contrast**: Visible text is below the WCAG AA contrast threshold; selector p.hero-description; 42 case(s) (contrast 3.798:1; required 4.5:1).
- **text-contrast**: Visible text is below the WCAG AA contrast threshold; selector button; 42 case(s) (contrast 3.584:1; required 4.5:1).
- **text-contrast**: Visible text is below the WCAG AA contrast threshold; selector p.muted; 42 case(s) (contrast 4.108:1; required 4.5:1).
- **text-contrast**: Visible text is below the WCAG AA contrast threshold; selector p.privacy-note; 42 case(s) (contrast 4.108:1; required 4.5:1).
- **text-contrast**: Visible text is below the WCAG AA contrast threshold; selector p; 54 case(s) (contrast 3.798:1; required 4.5:1).
- **text-contrast**: Visible text is below the WCAG AA contrast threshold; selector span; 54 case(s) (contrast 3.798:1; required 4.5:1).
- **null**: Visible interactive control lacks an accessible name; selector button.lk-button.lk-button-menu; 24 case(s).
- **text**: Visible interactive control lacks an accessible name; selector #username; 24 case(s).
- **text-contrast**: Visible text is below the WCAG AA contrast threshold; selector p.privacy-note; 12 case(s) (contrast 3.798:1; required 4.5:1).

