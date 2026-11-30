# R6 integration handoff

Base: `b83924d8b7e59eb35e400f58e8e15a3e218cc8ba`.
Original Hanlin SDK: `9bcdecfc829d446a773a78b249e894e204b1bcaa`.

Apply the reviewed `R6_TARGET_MEMBERSHIP_PROPOSAL.json` with the original project
generator. It adds thirteen app sources, twelve SystemIntents sources, and
twelve sources each to Action/Share. SpotlightPreview and the common engine
list remain unchanged. Add the existing original package products specified
there; do not relax extension API checking or replace a dependency to make the
closure compile. Apply `R6_WORKSPACE_REGISTRATION.patch` to the actual original
adapter's post-attach point. Root owns these project/owner integrations.

## Invocation and user control

`AskMaktabahPassageIntent` is an ordinary discoverable, extension-only
`ProgressReportingIntent` / `CancellableIntent`. Parameters are `question`, the
existing `MaktabahBackgroundLocationEntity` passage, and an explicit
`MaktabahHanlinConnectionEntity`. There is no eleventh automatic shortcut.
Its result explicitly advertises `ShowsSnippetIntent`; the installed iOS 27
SDK protocol is available from iOS 26. The snippet stores plain result/reference
parameters, validates them, and toggles text without loading a provider,
configuration, credential or entity query.

The original connection form's new `system-hanlin-allow-background` opt-in is
off by default. Existing `otzaria-hanlin-service-address`,
`otzaria-hanlin-model`, `otzaria-hanlin-api-key` and `otzaria-hanlin-connect`
controls retain their owners. `system-hanlin-disable-background` clears the
original SDK configuration for future use; immutable SDK Keychain generations
are intentionally not claimed deleted. `system-hanlin-retry-connections` retries
failed original workspace reconciliation. Original HTTPS/model/key validation
is unchanged.

The compact reader action is `system-share-ask-passage`. Its existing native
selection is captured with exact UTF-16 range and source-byte digest, then
revalidated through the original content service. The original Hanlin shell,
Morph composer, native input and Markdown view compose the compact response.
Useful controls are `system-hanlin-{compact,question,connection,send,stop,close}`;
result/error/progress use `system-hanlin-{response,error,progress}`. Connections
are explicitly chosen; opening the view never starts inference.

## Bounded request and cancellation observations

One invocation sends only a question (2,048 UTF-8 bytes), one original passage
(16,384 bytes), its bounded reference, and a fixed instruction. It exposes no
tools or history, requests at most 1,024 output tokens and one SDK step, and
allows at most 24,576 answer bytes, 8,192 reasoning bytes, 4,096 stream events
and 1,048,576 observed transport bytes. One 25-second deadline includes source
preparation. A completed nonblank `stop` finish is required; EOF, `length`,
filtering, cancellation and unsupported events never publish a partial answer.

The caller's one-shot result gate returns cancellation/deadline promptly. Its
owned task is cancelled through the original AsyncThrowingStream termination
and TaskLocal transport control. Original `.request` / `.end` events plus the
fetch call lease conservatively retain busy admission until observed transports
and the consumer end. No private producer-task join is available or claimed.
The real HTTPS fixture must observe peer disconnect / no active requests and
retry behavior, including cancellation before headers and during the body.

## Required genuine acceptance

Use the normal production workspace on a fresh owned runtime and the original
connection form, SDK config/Keychain owners, TLS validation, and real system
dispatch. A trusted HTTPS fixture with a nonsecret test key may exercise the
original transport/parser; that proves transport behavior, not external model
quality. Preserve all R1-R5 cases and the original 134+2 release gates.

Observe complete success versus EOF/length/limits, disabled/missing connection,
original account/profile/group/backend isolation, the three original source
providers, cancellation and retry, Hebrew/RTL, and snippet toggle with no new
request. `system-hanlin-snippet`, `system-hanlin-snippet-text` and
`system-hanlin-snippet-toggle` are ordinary accessibility identifiers. Actual
App Intents testing must keep the containing app terminated; directly calling
`perform()` does not prove extension dispatch. The unchanged four-target set
requires the separately reviewed explicit R6 phase declaration.

All native compilation, signed group access, OS/UI, Keychain and model runtime
acceptance remains `NOT_RUN` at this source handoff.
