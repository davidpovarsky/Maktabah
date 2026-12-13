# Share, keyboard focus and participant tiles — build 358653

## Accepted scope

Four focused gates passed in full Chromium 160.0.8195.19 against the isolated real
LiveKit/broker stack. The run used one new room and two fresh test identities. Camera and
microphone acquisition stayed at zero. Both newly issued media tokens carried the
server-stored display names. The room ended and both browser contexts closed.

This receipt covers the new Share/focus/tiles changes only. The previously accepted six
lifecycle cases, native/browser interoperation, content transfer and prejoin hover matrix
were not repeated.

| Gate | Observed result |
| --- | --- |
| Two camera-off participants, Light and Dark | Public names, visible initials, camera-off state and connection-quality components; no opaque identity captions |
| Settings and panels with actual keyboard input | 24 Tab / Shift+Tab presses stayed inside Settings; Escape returned to its opener; all three panels returned to their own rail on keyboard Close and Escape |
| Busy Share and cancellation | Escape kept the busy dialog open; Cancel remained reachable by Tab; a real already-committed response was delayed and then delivered, without opening a reader or publishing a study event |
| Replaced opener and room unmount | Successful Share focused the reader heading; a real canonical source update replaced the guest's opener and cancellation focused the Share rail; a late response after room end caused no study publish or stale focus |

The cancellation test observed the source in the canonical server before cancellation and
confirmed that it remained stored afterward. It then explicitly deleted that test source.
This is evidence for aborting/fencing the client action, not a claim that cancellation rolls
back an already committed server POST.

## Measured tile contrast

The same explicit media-overlay colors were observed in both themes:

| Element | Foreground / background | Ratio |
| --- | --- | --- |
| Public display name | rgb(244,248,241) / rgb(22,37,29) | 14.845:1 |
| Camera-off text | rgb(196,209,198) / rgb(38,56,46) | 7.871:1 |
| Initials | rgb(244,248,241) / rgb(59,81,67) | 7.997:1 |
| Local participant suffix | rgb(196,209,198) / rgb(22,37,29) | 10.090:1 |

All measured text used opacity 1. Actual screenshots were read visually: both new tile
images show readable public names and visible camera-off placeholders. The Share cancellation
image shows the retained dialog, visible Cancel focus ring and the accurate committed-state
notice. Existing before evidence was also visually read; it shows the former empty tiles and
low-contrast opaque identity captions.

The comparison links actual screenshots, rather than generating a mockup or claiming a
pixel-identical scene: room titles and participant names differ between the existing baseline
and the new room.

## Evidence and binding

- Runtime report: result.json in this directory. Four PASS; zero page errors.
- Final build: docs/evidence/build/final358653.
- BUILD_ID: MjVIBoNvwi3t5QJLTngEJ.
- Build exit 0; sourceUnchanged true; 38 source inputs; 20 direct dependency metadata records;
  pinned upstream pristine.
- Full standalone/static/public binding: final358653/build-artifact.json.
- Browser run confirmed unchanged BUILD_ID, compiled page and build-source receipt.
- Source was not edited after the accepted build. The driver-only OWNER_CODE_FILE addition
  was recorded separately in docs/evidence/ui/focus-share-driver-owner-file.json, to consume
  the private ticket already supplied by the integration owner.

This is desktop Chromium loopback evidence with an isolated test TLS certificate. It does
not claim a physical-device, public internet, full native application or deployment result.

## Additional visual observation pending classification

The immediate Dark-theme screenshot shows low-contrast Invite and primary Share colors.
The driver took that screenshot immediately after theme selection, and buttons have a
150 ms background transition. The screenshot may therefore contain an intermediate color
frame. This observation is outside the four accepted gates above. No product source change
or full Dark-theme acceptance claim is made from it; stable computed-color observation is
needed before classifying it as a persistent product defect.
