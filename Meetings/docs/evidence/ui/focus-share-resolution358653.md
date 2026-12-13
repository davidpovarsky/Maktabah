# Final handoff: keyboard focus, sharing and participant tiles

## Frozen result

Build 358653 is the accepted artifact for this wave, with BUILD_ID
MjVIBoNvwi3t5QJLTngEJ. Its build returned 0, sourceUnchanged is true, all 38 source inputs
remained stable, 20 dependency metadata records were captured, and the pinned upstream
remained pristine. No further product-source or artifact changes were made for the color probe.

The two completed UI runs provide different evidence and are not added together as
interchangeable feature tests:

- Four focused scenarios passed in focus-share-ui-1797127460486: participant tiles; keyboard
  focus containment and return; explicit cancellation of a delayed committed share response;
  replacement-opener restoration and room-unmount fencing.
- Twelve stable color states passed in room-control-contrast-1797127750243: two actions
  (Invite and Share), two themes, and normal, hover and actual Tab-focus states.
- Both runs recorded zero page errors, zero device acquisition calls and an unchanged build.
  Browser contexts closed in their finally handlers. No build or test runner remains active.

The scenario driver used the private owner ticket supplied by the integration owner.
Its narrowly scoped OWNER_CODE_FILE addition was a harness change only and is documented
in focus-share-driver-owner-file.json. Product inputs and BUILD_ID did not change.

## Resolved visual observation

The first immediate Dark-theme screenshot was retained unchanged. It showed Invite and
Share with intermediate colors just after the theme switched. The buttons define a 150 ms
background transition, so that screenshot alone did not establish a persistent defect.

A separate real-room probe then waited until each button had no running animation and its
computed colors stayed stable for at least 250 ms. It used actual pointer hover and keyboard
Tab focus. All twelve measurements passed:

| Action | Light normal / focus | Light hover | Dark normal / focus | Dark hover |
| --- | --- | --- | --- | --- |
| Invite | 11.809:1 | 11.809:1 | 12.124:1 | 12.124:1 |
| Share | 6.448:1 | 8.750:1 | 8.350:1 | 10.317:1 |

The stable computed values and screenshots support the transition-frame explanation.
A persistent failure was not reproduced. No CSS change or rebuild was warranted.

The integration owner (root / אורלי) independently viewed dark-invite-normal.png with
SHA-256 e0db2dd59cd7b8d5ae74589a794fc333a8af6e04368531610dd42b923611f38b and confirmed
that Invite and Share are readable in the settled Dark state. This is a visual review of the
existing evidence, not a new test PASS and not a replacement of any raw result.

## Source changes delivered

Share keeps the original React Aria focus scope. Escape is disabled while sharing is busy,
matching the disabled Close action; explicit Cancel remains reachable. Abort, mount and
generation guards fence late progress, response and cache callbacks. Cancelling a client
response does not claim to undo an already committed server POST.

Panel Close and Escape return focus to the matching rail action. When a Share opener was
replaced, success falls back to the reader heading and cancellation to the Share rail.
Targets must still be connected to the current mounted room and session.

The participant UI composes official LiveKit ParticipantTile, VideoTrack, TrackMutedIndicator
and ConnectionQualityIndicator components. Canonical public names, visible initials and
camera-off state replace empty tiles and opaque identity captions. Measured tile text
contrast is 14.845:1 for names, 7.871:1 for camera-off state and 7.997:1 for initials, in both
themes. The backend owner separately supplied the stored display name in fresh media JWTs;
both fresh tokens were verified during the real-room run.

## Evidence locations

All paths below are relative to Meetings:

- docs/evidence/build/final358653/next-build-result.json
- docs/evidence/build/final358653/build-source.json
- docs/evidence/build/final358653/build-source-after.json
- docs/evidence/build/final358653/build-artifact.json
- docs/evidence/ui/focus-share-ui-1797127460486/result.json
- docs/evidence/ui/focus-share-ui-1797127460486/REVIEW.md
- docs/evidence/ui/focus-share-ui-1797127460486/comparison.json
- docs/evidence/ui/room-control-contrast-1797127750243/result.json
- docs/evidence/ui/focus-share-comparison358653.json

The artifact binding includes 2,394 standalone entries, 52 static entries and explicit public
directory absence. Its first capture refusal was retained in capture-attempt-1.json. The
reviewed packager correction distinguished directory group inheritance from privileged
regular-file mode bits; no input permissions, ownership or bytes were changed to pass it.

The comparison refers to real before and after screenshots. Scene titles and test identities
differ, so it is a contextual visual comparison, not a pixel-equality assertion. Original
results and images remain unchanged.

## Acceptance scope

This wave is desktop Chromium 160.0.8195.19 evidence on the isolated loopback stack with a
test TLS certificate. It does not claim physical-device, public-internet, full native-app or
production-deployment acceptance. Existing lifecycle, content and native/browser evidence
was not rerun or counted again here. Native/browser acceptance on the new UI and candidate
assembly remain under the integration owner's coordination.
