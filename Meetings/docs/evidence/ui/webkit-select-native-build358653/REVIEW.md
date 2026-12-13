# WebKit native select color-scheme inspection

## Observed result and scope

The narrow CSS fixture reproduces the Light defect seen in the actual WebKit room screenshot, and the single downstream declaration resolves that native painted-color mismatch in the fixture. Dark is unchanged. This is an inspection of copied actual control markup and actual CSS, including an overlay of the changed, **unbuilt** downstream source. It is **not** acceptance of a new application build, a room rerun, or physical Safari acceptance. Root review and the next coordinated build remain separate gates.

The original `study-sync-webkit-1797131904292` raw functional result and screenshots are preserved without modification. This inspection does not reclassify any of those functional results.

## Cause and source change

The official stylesheet applies `color-scheme: dark` to `[data-lk-theme=default]`. The actual StudyRoom root is `.room-shell` with that attribute. `MeetingsApp` sets `document.documentElement.dataset.theme` from the selected application theme, then wraps StudyRoom in `RoomContext.Provider`, which contributes no DOM. Thus the correct scheme exists on HTML/body, but the room's explicit upstream scheme prevents it from reaching native selects.

Only `apps/meetings/app/globals.css` changes:

```css
.room-shell { color-scheme: inherit; }
```

This adds exactly 21 bytes to the existing rule; all other CSS is unchanged. No upstream source, dependency, application logic, or compiled artifact was edited.

- Source before: `0e32614140f463e626fd4ec5cfaa150194b3b7718215eb7ea790ab6cddac6ad7`.
- Source after: `64f39c8ad2d245386bc804d89decbf3baafd0b4a765c79076c6486d1ad06daf1`.
- The exact pre-change source is retained at `before/globals.css`.
- `source-change.json` records the bounded change.

## Measured computed styles

The baseline uses build 358653, BUILD_ID `MjVIBoNvwi3t5QJLTngEJ`, and both emitted stylesheet files in their actual HTML order. The after phase adds the real modified downstream globals.css. WebKit reports version 27.2.

| Selected theme | HTML/body scheme | Room and both selects, before | Room and both selects, after | Text/fill, unchanged |
| --- | --- | --- | --- | --- |
| Light | light | dark | light | rgb(38, 60, 52) |
| Dark | dark | dark | dark | rgb(231, 238, 229) |

The reader line-height select's computed author background is `rgb(255, 254, 250)` in Light and `rgb(27, 38, 32)` in Dark. The chat audience select's author background is transparent in both themes. Both keep `appearance: auto`, 10px text, and opacity 1. These author background values do not describe every native-painted pixel, so no numerical contrast ratio is inferred from them or approximated from screenshots.

## Actual screenshots inspected

The actual original room screenshot `../study-sync-webkit-1797131904292/03-shared-study-pointer.png` was viewed and shows both affected selects with dark native surfaces and dark text in Light mode. It has SHA-256 `f5ef4fe5eb17d897e8c8901c22806c1c660d1be573d5892b271bab39a395b7a7`.

The fixture screenshots were then individually viewed:

- `before/light-controls.png`: both native controls have dark painted surfaces and difficult-to-read dark text; SHA-256 `ecfe16e1b4b858b4b732d7013170472a3e5a493f4d03976f0e54d32b0ef46f21`.
- `after/light-controls.png`: both native surfaces are light and their selected text is visibly readable; SHA-256 `0c76d3bcba6dfa73e6e985cd227f73923ba8c6c73281fb835232eb3e3be00d0a`.
- `after/dark-controls.png`: both retain the existing dark surfaces and light text. This screenshot is byte-identical to `before/dark-controls.png`, SHA-256 `96eacd52db3e245f6890caa501a84697fb5321ce2c8c36e1b705c1a0cd9d1913`.

The fixture is labeled as such and contains no room, account, source, or participant data. It is a diagnostic composition, not a full-layout screenshot. No broader layout, popup-menu, keyboard, or assistive-technology gate is claimed here.

## Execution and cleanup

Each phase used one isolated WebKit context and finished in under two seconds. Both contexts and browsers closed. Network was blocked by the driver; zero requests were attempted or allowed. No app JavaScript, room creation, invitation redemption, media request, or authority API call ran. No new build or service was launched.

Raw inspection receipts retain `INSPECTION_COMPLETE`, not a fabricated product PASS:

- `before/result.json`: `f9029f8902bbf923d335472e37cbc522cd42f2f6e420e0a7e0bb01b16733a4ac`.
- `after/result.json`: `a6cb3253e3ca40ac4c5661c9e189d296e32dd277626f43427d5f48004e8d3f48`.

The production source is frozen for root's review. No commit, build, deployment, or public approval is implied.
