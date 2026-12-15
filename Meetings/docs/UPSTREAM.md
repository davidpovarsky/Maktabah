# Upstream and dependency decisions

## Clean original source

The existing Maktabah delivery at 86588c64 is the base. CommunicationKit stays in its original Vendor directory; new web/server extensions are under Meetings. Native release branches and application UI are not changed by this web layer.

LiveKit Meet is a Git submodule at upstream/livekit-meet. The initial exact upstream commit/tree and original manifest, lockfile and license SHA-256 values are in upstream.lock.json. The source is never patched by the application. verify-upstream.mjs checks revision, tree, tracked changes, untracked additions and those files.

The separate iTorah adapter keeps explicit camera/microphone choices, room authority, the shared reader and persistent history outside the upstream source. It reuses original Meet modules and the official SDK and React components. The unmodified upstream demo token route and automatically enabled media are not exposed. Original Meet SettingsMenu auto-enables a Krisp filter; this paid-service integration is not enabled. Recording is absent by default.

## Reproducible baseline

The web baseline uses original Meet's exact Next 15.5.29, React 18.3.1, TypeScript 5.9.3, LiveKit components2.9.25 and JS client2.25.0. Current stable release audits were performed; larger Next16/React19/TypeScript7 updates are intentionally separate compatibility work. pnpm10.18.2 is pinned to the upstream toolchain; downstream pnpm-lock.yaml is separate from the unchanged original pnpm lock.

The dependency inventory is generated from the installed pinned tree, including actual license metadata and license-file hashes. Keep upstream Apache2 notices, bundled fonts' OFL notices, and PDF.js Apache2 notice with distributions. Lucide's ISC and inherited icon notices remain with its package.

React Aria owns accessible interaction primitives; React Virtuoso MIT owns long chat lists. The commercial Virtuoso Message List is not used. CSS transitions respect reduced-motion rather than adding another animation runtime. PDF.js renders actual selected PDF bytes; it is not a screenshot stream.

Exyte Chat was evaluated but is not added: current main raises the iOS floor and introduces Giphy plus additional media dependencies; published2.1.4 and main have different baselines. Native UI remains the original CommunicationKit until that independent privacy/compatibility review passes. Yjs was evaluated (stable13.6.33 MIT) but concurrent document editing needs the Unified Documents owner contract; the source book must never become a writable collaboration document.

## Reviewed updates

Run scripts/prepare-upstream-update.mjs with one verified full upstream SHA on an isolated update branch. It refuses dirty upstream source, fetches that exact commit, records candidate hashes and retains the prior pin in Git history. This is an explicit manual preparation command, not a scheduler or autonomous updater. Before promotion review upstream diff, licenses, dependency changes and consent/authorization seams; run affected contract, adapter, browser, actual media and native gates. Restore the previously accepted app artifact and its matching pin for rollback; never mutate a running upstream checkout.

## Server compatibility

Existing public AWS LiveKit was observed at1.13.11. Official1.14.0 archive and tag provenance were verified in docs/livekit-server-release.json for isolated compatibility tests only. Production replacement requires original owner approval and actual invite/media/reconnect/TURN acceptance. No existing public service was changed by the download.

Primary sources:
- https://github.com/livekit-examples/meet/commit/489508e43b4a8fb6bce1137b48cd029e20d940b8
- https://github.com/livekit/livekit/releases/tag/v1.14.0
- https://github.com/livekit/client-sdk-swift/releases/tag/2.21.0
- https://github.com/livekit/components-swift/releases/tag/0.1.7
- https://docs.livekit.io/transport/data/text-streams/
- https://docs.livekit.io/transport/data/byte-streams/
- https://github.com/exyte/Chat/blob/main/Package.swift
- https://github.com/yjs/yjs/blob/v13.6.33/LICENSE

This document records source/dependency decisions. It does not imply physical-device or production acceptance.
