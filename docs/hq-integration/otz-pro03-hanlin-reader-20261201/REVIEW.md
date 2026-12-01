# OTZ-PRO-03 — current-work Hanlin reader consent

## Result and scope

The downstream Hanlin host now exposes the original ActionCore reader.getSection, reader.getTOC, reader.getNavigationStructures, reader.navigationItems and reader.listVersions only through the explicit native current-work read consent. Search keeps its existing separate context. The original metadata context and all original Core schemas, risk tiers, source ports, budgets and validation remain in place.

Base: cfda7f576b19c4507597c1bd48f36747b3627e81.
Branch: otz/pro03-hanlin-20261201.
Original SDK gitlink: 9bcdecfc829d446a773a78b249e894e204b1bcaa (unchanged).
Test source was read with immutable git show from the original Google checkout /mnt/development/projects/worktrees/hanlin-ai; no SDK reimplementation, pin, package or project change.

## Changes

- OtzariaHanlinHostAdapter.swift: fixed five-action reader mapping; host-issued reader context; same original policy projection; exact identity validation; current-work model instructions.
- MaktabahNativeRoutingComposition.swift: only issueHanlinHostSession's allowed action set and bounded reader context argument. The existing consumed consent, original reader owner, source observation, native scene, configuration and dismissal checks remain the issuer.
- OtzariaHanlinChatView.swift: explicit opt-in describes reading, search, table of contents and editions; displays the exact current work and keeps native revoke/close controls.
- OtzariaHanlinHostAdapterTests.swift: 17 focused reader checks; the original 58 tests remain present.

The original risk-tier-one descriptors stay risk tier one. The grant is exactly one canonical Otzaria book; it does not grant navigation, another work, selected text, notes, package changes or arbitrary model-provided authority. It expires through the existing full source/epoch/workspace/profile/backend/reader/selection/configuration owner. The original host checks that owner before model issuance and again around tool execution.

The same search/reader context reuses one in-call original Core advertisement. It does not create a cross-call cache or consume an additional discovery action from the 20-action budget. Different contexts are separately evaluated by Core.

## Reproduced existing composition failure and repair

The first implementation run passed all 13 then-new reader cases, but failed three existing capability-composition cases (68/71 tests passed). An unmodified cfda adapter and unmodified original composition tests reproduced the same failures: catalog revision changed from 1 to 2 without a semantic change, staleContext blocked original forwarding, and cancellation never reached the original owner.

Cause: makeCatalog used a fresh unordered JSONEncoder for original schema bytes while the existing composed host compares those bytes for catalog identity. The downstream encoder now uses sortedKeys. The schemas, validation and model invocation bytes are unchanged. Existing composition identity, library forwarding and uncertain cancellation receipt tests now pass. A new repeated-discovery check also verifies stable descriptors and schema bytes.

## Executed verification

Toolchain: Swift 6.4.3 RELEASE, x86_64-unknown-linux-gnu, Google Cloud development-server.

Final command, run as ubuntu with the verified Swift directory first in PATH:

    python3 tools/hq-hanlin-host-contracts.py \
      --hanlin-repo /mnt/development/projects/worktrees/hanlin-ai \
      --hanlin-sha 9bcdecfc829d446a773a78b249e894e204b1bcaa \
      --artifacts-dir build/artifacts/otz-pro03-hanlin-reader-attempt2

The unchanged harness ran swift test with -j 1 and -strict-concurrency=complete. It compiled actual ActionCore, the downstream adapter, the original SDK Contracts and complete original HostDispatcher. Backend source data, native authority and receipts are explicit test doubles.

Final: 75/75 PASS, exit 0, zero compiler warnings, 75 source inputs.
Final log SHA-256: e26c065846c0f89a4d5f7e085ca691ef3fe36af9839025d674c7fdfa72b28938.
Adapter SHA-256: 893cd11a9b815efd8205455ef45f2f277e49f4172135f2ad0e92af173457370f.

Original baseline: eight composition tests executed, five passed, three failed (four assertions/errors), exit 1. Baseline log SHA-256: 52458586e0d03dd4537283b8f6e2d23b5c08180978a4417500ca6b8aa366e41d.

Controls cover:
- No implicit grant and no promotion of search-only authority to reader access.
- All five original reader ports and original SDK dispatcher execution.
- Same current work, unchanged risk tiers, separate metadata and original 32 KiB result bound.
- Foreign work, backend, model-injected context and missing content rights rejected before source access.
- Revoked descriptors, in-flight revocation and original Core cancellation.
- Foreign subject, correlation, origin, foreground scene and backend identity.
- Original availability, foreign result rejection, stable catalog schema bytes and no extra discovery budget.
- Existing consumed-once source/configuration/dismissal consent and original composition/navigation/cancellation controls.

The repository mirror emitted existing info/grafts read-permission warnings during immutable SDK reads. No permission changes were made; immutable blobs were read successfully, hashes are retained in inputs.json, and Swift compilation itself reported zero warnings.

## Evidence and limits

This directory retains the final result, input manifest, complete test log and original baseline result/log. The complete original work directories remain under build/artifacts/otz-pro03-hanlin-* in the isolated Google worktree. The integration manager owns final cold-archive custody.

This is portable component acceptance. It does not establish Apple compilation, native UI/device, real production source retrieval, live provider/model, full SDK, signing or TestFlight acceptance. Those checks remain with the integration manager's coordinated native/live gate.

The five additive localization keys in en/he/ar/id were supplied separately to the integration manager, who owns Source/Localizable.xcstrings. No shared catalog is changed by this branch.

## Remaining original interactive integration

At this base, ChatView uses original OpenUIBlock but its PresentationAction callback denies host actions. ChatSession.receive rejects file and structuredPart events. Structured parts use original HanlinChatStructuredPart channel hanlin.chat.part.v1 with textDelta or a2uiMessage payloads; these must be consumed by the original HanlinA2UI/RichChat implementation, not interpreted as OpenUI fenced text.

Existing source buttons accept only an original correlated catalog.resolve-reference receipt. They bind session, run/provider call, result request ID, backend and generation, then use ReaderDestinationResolver and the original public codec. The five newly exposed reader routes return original validated locators but do not yet create native source buttons directly.

Existing navigation is host.open -> owner.queueNavigation -> actual native sheet dismissal -> original Core/orchestrator acknowledgement -> observed successor session. Future user-triggered follow-up must preserve that path. Notes require original notes.prepareDraft and an explicit native continuation; this change issues no note/write grant.

The original test logs are retained byte-for-byte in deterministic .log.gz containers; log-receipts.json binds compressed and raw SHA-256 and byte counts. No original log whitespace was normalized.
