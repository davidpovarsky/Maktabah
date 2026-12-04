# OTZ-FINAL-03 — restore original native Spotlight preview source

The integrated source at 1642d47a25b9ea34d6743b71fad3f046654dcbc4 already includes the exact original Spotlight router, indexer, lifecycle and category navigation. Its declared native targets still contain only SystemIntents. The original Quick Look principal, view, Info plist and display-name localization are absent.

This commit imports those four original files, byte-for-byte, from published R4 donor 1797f7d56183f23fe547af6aba5c331508c038e7. They total 8,785 bytes; INTAKE.json records every blob and SHA-256. All files are downstream-owned. No original renderer, provider, database, router, editor or action engine is copied or changed.

The controller is the actual QLPreviewingController principal. It obtains the exact indexed identity from the shared read-only projection, uses MaktabahBackgroundLibraryService for a bounded original text preview and preserves cancellation, source checking and metadata when text is unavailable. The view reuses LibraryCompactTextView. That single shared renderer is imported by the Action/Share owner; it is not duplicated here.

## Required integration

The root of OTZ-FINAL-03 owns targets.json, project generation and native acceptance. INTAKE.json contains the exact original MaktabahSpotlightPreview target object, including the unchanged Bundle ID com.davidpovarsky.chavrusatext.SpotlightPreview, SPOTLIGHT_PREVIEW profile key, original sources, resources and existing packages. Adopt that target alongside the other staged system targets and run the existing project generator. Preserve the existing App Group policy and source-bound release gates. The containing app already declares the original library content UTI from source73.

The current background service, public source identities, canonical category binding and main-app Spotlight activation remain unchanged. The shared original compact renderer, original iOS text model/render closure and existing engineSources are required dependencies. Source intake does not establish successful Apple compilation or system invocation.

## Observed verification and outstanding gates

The four imported byte streams match the original Git blobs. Python parsed the Info plist and localization JSON, checked the original com.apple.quicklook.preview extension point, QLSupportsSearchableItems=true and ar/en/he/id display names. These are configuration checks only.

No portable18 rerun, Xcode invocation, simulator run, signing, archive or upload was performed by this worker. The existing eighteen caller controls retain their synthetic-native boundary and original scope. Native Quick Look activation from actual Spotlight, cold main-app preview, current provider and receiving-window delivery, cancellation/RTL/accessibility, all required target/profile/App Group checks and the existing coordinated release remain open.

Reporter: agent-7957304d7b314604a3672a79fbc88d0f. Conversation: conv-a17972e58b3f4b00815952b2d4f3f805. Worktree: /mnt/development/projects/worktrees/Maktabah-otz-final03-spotlight-20261203. Branch: otz/final03-spotlight-20261203.
