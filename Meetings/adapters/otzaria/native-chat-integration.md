# Optional native Meetings chat component

## Delivered boundary

`MeetingChatPanel` is an additive SwiftUI component in the existing
`iTorahCommunicationKit` package. It consumes `MeetingChatController` and the
same canonical chat service used by the website. It does not modify
`CommunicationRoomPanel`, `CommunicationSession`, the original reader,
Maktabah navigation or the app's account flow.

Minimum deployment targets remain iOS 16, macOS 13 and Mac Catalyst 16. There are
no new package dependencies, commercial chat services, embedded web views or
upstream modifications. The existing host supplies the controller above its
navigation hierarchy.

This is an SDK component handoff. Integration into the original application's
reader or call panel remains with that active owner. Source completion and a
successful SDK build do not by themselves establish physical-device UI or
production service acceptance.

## Public component inputs

| Input | Responsibility |
|---|---|
| `controller` | Existing `MeetingChatController` for one canonical room and identity. Retain it above the visible panel. |
| `peers` | Actual admitted room roster, mapped to `MeetingChatPeer(identity:displayName:)`. No private-library lookup. |
| `automaticallyStart` | Defaults to true. Starts chat only when inactive and not already loading; it never starts media. Set false when the host owns startup. |
| `chooseFiles` | Optional async host picker. Receives the explicit `MeetingChatAudience` and returns up to eight `MeetingChatFileSelection` values from authorized selected uploads. |
| `chooseSource` | Optional async host picker. Receives that audience and returns a `MeetingChatSourceSelection?` containing the real shared source and canonical expiry. |
| `openFile` | Optional async callback receiving a typed `MeetingChatFileOpenRequest`. Recheck access and integrity, then use the original viewer. |
| `openSource` | Optional async callback receiving a typed `MeetingChatSourceOpenRequest`. Resolve exact identity and location through the existing source adapter. |
| `fileTitle`, `sourceTitle` | Optional display metadata from the host's already-authorized selected shares. No directory enumeration or network operation from SwiftUI body. |
| `mayCopy` | Host content-rights decision. Default permits ordinary text-only messages; source and file content is never copied directly by this component. |

The source and file open requests contain room ID, message ID, sender and private
recipient, plus the selected source or canonical upload file ID. They contain
no access URL, credential or arbitrary filesystem path. An opener must honor
task cancellation and must not present a stale result after its room access is
revoked.

The component has no ID-entry or URL-entry form. Omitting a picker hides that
picker action. Omitting an opener disables that content card. It does not invent
a fallback viewer, title, book identifier or content body.

## Source and file selection

`MeetingChatAudience(roomID:recipientIdentity:)` is the explicit target of a
choice. A nil recipient means the authorized room group. A non-nil recipient
means the selected private conversation.

Return a `MeetingChatFileSelection(fileID:title:audience:expiresAt:)` only after
the original picker and canonical API have approved that chosen file.
`fileID` is the upload's canonical file ID, not its share ID or a URL.

Return a `MeetingChatSourceSelection(source:title:audience:expiresAt:)` only
after the host resolves the real source, rights and availability.
`MeetingChatSource` contains a canonical share ID and a validated
`StudyShareAnchor`. Its anchor is not a replacement for server authorization.

`MeetingChatSelectionPolicy` revalidates selections after an async picker and
at the send action. It rejects another room, a changed recipient, expiry at or
before the current time, nonfinite dates, invalid references or metadata, more
than eight files, and duplicate file selections. The source must pass the
existing contract validator. It returns only the unchanged canonical IDs and
source value.

These are UI boundary checks. They are not proof that a public initializer's
caller is authorized. The host must supply canonical values, and the canonical
server still checks every significant operation.

A picker response that arrives after the view disappears or its audience changes
is discarded. Explicit recipient switching clears local reply/edit/file/source
context; text drafts remain scoped by the controller to room, identity and
recipient. Selected file/source consent is deliberately not persisted across
view disappearance or process restart. Reopening the picker rechecks current
rights and expiry.

## User behavior

- Native lazy message history and an explicit earlier-history action. Loading
  older messages preserves the previous first row rather than forcing the user
  to the newest message.
- Smart scrolling follows new messages while at the bottom. A visible unread
  action returns to current history; scrolling up does not force a jump.
- Search is debounced and cancellable; pinned filtering is separate from search.
- Reply context uses only the current authorized conversation. An unloaded
  quoted message is represented as an earlier reply, without fetching another
  private conversation.
- Text editing uses separate local state. Cancelling or saving an edit preserves
  an unrelated composition draft owned by the controller.
- Explicit deletion confirmation, reactions, pin/unpin and copy actions use
  canonical role affordances. Server validation remains authoritative.
- A private-recipient picker uses admitted peers. A disappeared peer is not
  silently replaced with the room group; sending is disabled until the user
  chooses an available recipient.
- File and source selections remain visible with remove actions before send.
  Source cards and file cards call the original host resolver.
- Sending failures remain in the controller's pending queue and retry the same
  client ID. The UI does not generate a replacement message for retry.
- Group typing is stopped after inactivity or panel disappearance. The
  controller suppresses typing publication for private composition.
- Normal message text has explicit copy only when `mayCopy` allows it.
  Source text, PDF bytes, attachments and notes always stay behind their original
  authorization and copy policy.
- HE/EN strings follow the host locale; layout direction, light/dark appearance,
  Dynamic Type and accessibility settings remain native environment values.
  Important controls have labels and identifiers. The composer is anchored
  above the keyboard using the system safe area; Command-Return sends.
- Reduced Motion removes the explicit scroll animation. No glow, gradients or
  independent global theme override is introduced.

All message data comes from the canonical controller. There is no fixture,
sample Torah text, fabricated message history or account fallback in the
production component.

## Lifecycle and credentials

The host creates `MeetingChatAPIClient` with its existing canonical broker and
an injected session provider. The provider returns the scoped canonical session
credential, not a LiveKit media JWT. Do not log it or put it in URLs.

Retain the controller independently of the optional panel. Closing or
minimizing the panel cancels its view work and typing indication, preserves the
text draft and leaves the controller and original LiveKit room alive.

The host explicitly calls `await controller.stop()` when it no longer needs
chat, and `await controller.revoke()` when membership or account access ends.
Revocation clears controller history, pending messages and local drafts. The
panel also clears its ephemeral selected content when the controller becomes
inactive. No panel action invokes `Room.disconnect`.

The model owner controls polling, durable history, revisions, reconnect,
pending retries, bounded Text Stream refresh hints and the attached handler's
lifecycle. The panel does not add another poll loop, RTC history channel or
scheduled background agent.

## Verification record

Ten focused XCTest methods in `MeetingChatPanelSelectionTests.swift` cover
chosen IDs/order; private-to-group and private-recipient changes; room changes;
expiry after picker time; maximum count and duplicates; invalid references,
metadata and dates; valid source preservation; source expiry/invalid share IDs;
and empty selection behavior. They reuse the already-packaged canonical source
fixture through `StudyFixtureResources`, including its existing hash check.

At source handoff these ten tests and the SwiftUI component are **not yet
reported as compiled or executed**. The integration owner coordinates one
Mac SDK compile and focused test run against the exact file hashes.
No previously accepted wire fixtures, Node contract suite, native RTC suite or
browser content acceptance was rerun for this UI file.

Further acceptance belongs to the host integration: original-reader opening,
real authorized picker/upload, HE/EN and RTL/LTR visuals, long text and large
Dynamic Type, keyboard focus, VoiceOver, iPad split view, rotation, small screens,
panel collapse during in-flight operations, and physical-device behavior. These
are open gates until actually performed.

## Implementation references

The component uses the existing SDK's SwiftUI composition and platform targets.
Apple's primary API references:

- [TextField multiline axis](https://developer.apple.com/documentation/swiftui/textfield/init(_:text:axis:))
- [Safe area inset](https://developer.apple.com/documentation/swiftui/view/safeareainset(edge:alignment:spacing:content:))
- [Change observation](https://developer.apple.com/documentation/swiftui/view/onchange(of:perform:))

The older `onChange(of:perform:)` form is retained for the package's iOS 16 and
macOS 13 deployment targets. The component is not raising those targets.
