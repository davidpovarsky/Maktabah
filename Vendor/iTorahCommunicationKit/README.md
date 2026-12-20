# iTorahCommunicationKit

Original LiveKit Swift SDK 2.21.0 and LiveKitComponents 0.1.7, pinned with SwiftPM. Native SwiftUI calls, one-time invitation exchange, explicit camera/microphone and screen sharing, and opt-in host-led reading positions. No copied Zoom design or proprietary assets.

A host app configures trusted HTTPS broker and WSS signaling URLs and owns MeetingController above reader navigation. Never include a LiveKit signing secret or a static owner ticket in an app. The app requires camera and microphone usage descriptions. Screen sharing uses the original SDK platform capture API and system consent; physical iOS capture and the broadcast-extension path have not been accepted yet. The app is responsible for resolving stable book and location IDs and validating the local data profile. Study controls accept only the issued host identity, only after opt-in.

The private staging broker and server have passed invitation and synthetic-media tests. Production identity integration, TURN/TLS public deployment, physical-device acceptance, recording, and wider multi-app rollout remain separate gates. Apache-2.0 upstream dependencies must retain their notices and licenses.
