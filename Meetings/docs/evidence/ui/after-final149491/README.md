# Browser-engine visual and accessibility smoke

Changed-area acceptance: home390/1440 and prejoin390/1024, with pressed-state roundtrip

Started: 2026-12-12T23:57:38.120Z
Finished: 2026-12-12T23:58:30.591Z

## Scope limits

- Browser engine results are not physical Safari/iPhone/iPad, branded Chrome/Edge, screen-reader, media, room or production acceptance.
- Contrast measurement covers visible text on solid opaque backgrounds; automated structural checks are not a complete accessibility audit.
- Layout-only invitation/name strings are unredeemed test inputs, never production content.

## Results

{
  "cases": 48,
  "passed": 24,
  "failed": 24,
  "uniqueFindings": 1,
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
| chromium-he-light-390-home | pass | 390/390 | chromium-he-light-390-home.png |
| chromium-he-light-1440-home | pass | 1440/1440 | chromium-he-light-1440-home.png |
| chromium-he-light-390-prejoin | fail | 390/390 | chromium-he-light-390-prejoin.png |
| chromium-he-light-1024-prejoin | fail | 1024/1024 | chromium-he-light-1024-prejoin.png |
| chromium-he-dark-390-home | pass | 390/390 | chromium-he-dark-390-home.png |
| chromium-he-dark-1440-home | pass | 1440/1440 | chromium-he-dark-1440-home.png |
| chromium-he-dark-390-prejoin | fail | 390/390 | chromium-he-dark-390-prejoin.png |
| chromium-he-dark-1024-prejoin | fail | 1024/1024 | chromium-he-dark-1024-prejoin.png |
| chromium-en-light-390-home | pass | 390/390 | chromium-en-light-390-home.png |
| chromium-en-light-1440-home | pass | 1440/1440 | chromium-en-light-1440-home.png |
| chromium-en-light-390-prejoin | fail | 390/390 | chromium-en-light-390-prejoin.png |
| chromium-en-light-1024-prejoin | fail | 1024/1024 | chromium-en-light-1024-prejoin.png |
| chromium-en-dark-390-home | pass | 390/390 | chromium-en-dark-390-home.png |
| chromium-en-dark-1440-home | pass | 1440/1440 | chromium-en-dark-1440-home.png |
| chromium-en-dark-390-prejoin | fail | 390/390 | chromium-en-dark-390-prejoin.png |
| chromium-en-dark-1024-prejoin | fail | 1024/1024 | chromium-en-dark-1024-prejoin.png |
| firefox-he-light-390-home | pass | 390/390 | firefox-he-light-390-home.png |
| firefox-he-light-1440-home | pass | 1440/1440 | firefox-he-light-1440-home.png |
| firefox-he-light-390-prejoin | fail | 390/390 | firefox-he-light-390-prejoin.png |
| firefox-he-light-1024-prejoin | fail | 1024/1024 | firefox-he-light-1024-prejoin.png |
| firefox-he-dark-390-home | pass | 390/390 | firefox-he-dark-390-home.png |
| firefox-he-dark-1440-home | pass | 1440/1440 | firefox-he-dark-1440-home.png |
| firefox-he-dark-390-prejoin | fail | 390/390 | firefox-he-dark-390-prejoin.png |
| firefox-he-dark-1024-prejoin | fail | 1024/1024 | firefox-he-dark-1024-prejoin.png |
| firefox-en-light-390-home | pass | 390/390 | firefox-en-light-390-home.png |
| firefox-en-light-1440-home | pass | 1440/1440 | firefox-en-light-1440-home.png |
| firefox-en-light-390-prejoin | fail | 390/390 | firefox-en-light-390-prejoin.png |
| firefox-en-light-1024-prejoin | fail | 1024/1024 | firefox-en-light-1024-prejoin.png |
| firefox-en-dark-390-home | pass | 390/390 | firefox-en-dark-390-home.png |
| firefox-en-dark-1440-home | pass | 1440/1440 | firefox-en-dark-1440-home.png |
| firefox-en-dark-390-prejoin | fail | 390/390 | firefox-en-dark-390-prejoin.png |
| firefox-en-dark-1024-prejoin | fail | 1024/1024 | firefox-en-dark-1024-prejoin.png |
| webkit-he-light-390-home | pass | 390/390 | webkit-he-light-390-home.png |
| webkit-he-light-1440-home | pass | 1440/1440 | webkit-he-light-1440-home.png |
| webkit-he-light-390-prejoin | fail | 390/390 | webkit-he-light-390-prejoin.png |
| webkit-he-light-1024-prejoin | fail | 1024/1024 | webkit-he-light-1024-prejoin.png |
| webkit-he-dark-390-home | pass | 390/390 | webkit-he-dark-390-home.png |
| webkit-he-dark-1440-home | pass | 1440/1440 | webkit-he-dark-1440-home.png |
| webkit-he-dark-390-prejoin | fail | 390/390 | webkit-he-dark-390-prejoin.png |
| webkit-he-dark-1024-prejoin | fail | 1024/1024 | webkit-he-dark-1024-prejoin.png |
| webkit-en-light-390-home | pass | 390/390 | webkit-en-light-390-home.png |
| webkit-en-light-1440-home | pass | 1440/1440 | webkit-en-light-1440-home.png |
| webkit-en-light-390-prejoin | fail | 390/390 | webkit-en-light-390-prejoin.png |
| webkit-en-light-1024-prejoin | fail | 1024/1024 | webkit-en-light-1024-prejoin.png |
| webkit-en-dark-390-home | pass | 390/390 | webkit-en-dark-390-home.png |
| webkit-en-dark-1440-home | pass | 1440/1440 | webkit-en-dark-1440-home.png |
| webkit-en-dark-390-prejoin | fail | 390/390 | webkit-en-dark-390-prejoin.png |
| webkit-en-dark-1024-prejoin | fail | 1024/1024 | webkit-en-dark-1024-prejoin.png |

## Proven findings

- **persistent-label**: Form control has no visible persistent label; its placeholder disappears when filled; selector #username; 24 case(s).

