# Browser-engine visual and accessibility smoke

Visible-prejoin-label acceptance only:390/1024

Started: 2026-12-13T00:23:56.127Z
Finished: 2026-12-13T00:24:29.540Z

## Scope limits

- Browser engine results are not physical Safari/iPhone/iPad, branded Chrome/Edge, screen-reader, media, room or production acceptance.
- Contrast measurement covers visible text on solid opaque backgrounds; automated structural checks are not a complete accessibility audit.
- Layout-only invitation/name strings are unredeemed test inputs, never production content.

## Results

{
  "cases": 24,
  "passed": 18,
  "failed": 6,
  "uniqueFindings": 2,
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
| chromium-he-light-390-prejoin | pass | 390/390 | chromium-he-light-390-prejoin.png |
| chromium-he-light-1024-prejoin | pass | 1024/1024 | chromium-he-light-1024-prejoin.png |
| chromium-he-dark-390-prejoin | pass | 390/390 | chromium-he-dark-390-prejoin.png |
| chromium-he-dark-1024-prejoin | pass | 1024/1024 | chromium-he-dark-1024-prejoin.png |
| chromium-en-light-390-prejoin | fail | 390/390 | chromium-en-light-390-prejoin.png |
| chromium-en-light-1024-prejoin | pass | 1024/1024 | chromium-en-light-1024-prejoin.png |
| chromium-en-dark-390-prejoin | fail | 390/390 | chromium-en-dark-390-prejoin.png |
| chromium-en-dark-1024-prejoin | pass | 1024/1024 | chromium-en-dark-1024-prejoin.png |
| firefox-he-light-390-prejoin | pass | 390/390 | firefox-he-light-390-prejoin.png |
| firefox-he-light-1024-prejoin | pass | 1024/1024 | firefox-he-light-1024-prejoin.png |
| firefox-he-dark-390-prejoin | pass | 390/390 | firefox-he-dark-390-prejoin.png |
| firefox-he-dark-1024-prejoin | pass | 1024/1024 | firefox-he-dark-1024-prejoin.png |
| firefox-en-light-390-prejoin | fail | 390/390 | firefox-en-light-390-prejoin.png |
| firefox-en-light-1024-prejoin | pass | 1024/1024 | firefox-en-light-1024-prejoin.png |
| firefox-en-dark-390-prejoin | fail | 390/390 | firefox-en-dark-390-prejoin.png |
| firefox-en-dark-1024-prejoin | pass | 1024/1024 | firefox-en-dark-1024-prejoin.png |
| webkit-he-light-390-prejoin | pass | 390/390 | webkit-he-light-390-prejoin.png |
| webkit-he-light-1024-prejoin | pass | 1024/1024 | webkit-he-light-1024-prejoin.png |
| webkit-he-dark-390-prejoin | pass | 390/390 | webkit-he-dark-390-prejoin.png |
| webkit-he-dark-1024-prejoin | pass | 1024/1024 | webkit-he-dark-1024-prejoin.png |
| webkit-en-light-390-prejoin | fail | 390/390 | webkit-en-light-390-prejoin.png |
| webkit-en-light-1024-prejoin | pass | 1024/1024 | webkit-en-light-1024-prejoin.png |
| webkit-en-dark-390-prejoin | fail | 390/390 | webkit-en-dark-390-prejoin.png |
| webkit-en-dark-1024-prejoin | pass | 1024/1024 | webkit-en-dark-1024-prejoin.png |

## Proven findings

- **text-contrast**: Visible text is below the WCAG AA contrast threshold; selector button.lk-button.lk-join-button; 3 case(s) (contrast 1:1; required 4.5:1).
- **text-contrast**: Visible text is below the WCAG AA contrast threshold; selector button.lk-button.lk-join-button; 3 case(s) (contrast 1:1; required 4.5:1).

