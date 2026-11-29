# Maktabah shared-account candidate — 30 November 2026

## Exact inputs and ownership

- Isolated branch: `codex/itorah-shared-accounts-20261130`.
- Base: `394bf069865ee358b54b8b9e7445d61e3e895842`, from the active branch at inspection. The active product/release branch is not modified or merged.
- Upstream HEAD observed: `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0`; merge base with this fork input: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
- Shared SDK: `davidpovarsky/Settings-iOS@43824c32b71f11fa0f4052f57c745a78d3030baa`, an exact remote revision containing the root package manifest. Both products reference the existing SDK implementation.
- Original Hanlin SDK gitlink stays `9bcdecfc829d446a773a78b249e894e204b1bcaa`. No `Vendor` file, gitlink, engine, SDK implementation, existing package revision, workflow or source-acceptance verifier is modified.

| File | Ownership | Necessary change |
| --- | --- | --- |
| `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift` | Downstream adapter; absent from pinned upstream | Native source switch and shared-picker composition inside the original connection form; existing manual input and configure action preserved |
| `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinSharedAccountConnection.swift` | New downstream adapter | Explicit metadata selection, local capability observation, destination-bound read, native picker rows |
| `Source/ChavrusaText/HanlinHostAdapter/ITorahSharedAccounts.xcstrings` | New downstream resource | English source strings and Hebrew translations for the new controls and errors |
| `Source/ChavrusaText-iOS.entitlements` | Downstream iOS target; absent from pinned upstream | Preserve all App Groups; append shared Keychain access after the former implicit application default |
| `Source/iOS-Info.plist` | Shared integration seam; tracked upstream | One SDK configuration key using the build-expanded signing prefix |
| `Maktabah.xcodeproj/project.pbxproj` | Shared integration seam; tracked upstream | One revision-pinned remote package; two products in iOS host/tests; new source/resource membership |
| `Maktabah-iOSNativeTests/OtzariaHanlinSharedAccountConnectionTests.swift` | New downstream tests | Eight focused selection/host-dispatch regressions using the actual SDK store |
| `PROJECT_BOARD.md` | Shared project bookkeeping | Preserve the adoption and source-gate follow-up |

The shared project and Info.plist changes are unavoidable dependency/configuration hooks. All behavior remains in the existing downstream adapter namespace. Rollback is the inverse of this candidate commit; it does not delete or migrate any user's key or modify existing provider generations.

## Resulting behavior

The original manual-key path remains the initial choice. Enabling **Use a shared iTorah account** verifies this signed host's local App Group and Keychain access through `SharedAppClient.connect`, then lists metadata. That SDK check creates/deletes a unique diagnostic probe and records the actual host receipt. It does not copy a user's credential or prove a second app's access.

Neither provider nor account is automatically selected. A refresh invalidates the prior account choice. The explicit Connect action re-reads metadata for the same reference and rejects a changed endpoint, including a changed path on the same origin, before resolving the credential. It then passes the returned endpoint/model/key together into the existing `session.configure(endpoint:modelID:credential:allowCurrentWorkRead:)`. Missing, deleted, changed-origin, expired, unavailable and legacy records cannot fall back to another account or the manual key. Secrets are never copied into view state, defaults, CloudKit, analytics or logs by this adapter.

The existing immutable `OtzariaHanlinConnectionRequest`, actual presentation owner, current-work source, saved-conversation behavior, engine and network lifecycle are preserved. Switching source/provider/account or changing the shared-mode model resets the form's book-read toggle. Resolution alone never grants book access or sends a message. The original session owns asynchronous configuration success/failure and retains its normal transient key lifetime until the chat closes.

## Explicit protocol boundary

At the pinned host source, `OtzariaHanlinChatSession.configuration` sets `company: "OPENAI"`, `apiType: "OpenAI"`. This candidate therefore supports the existing OpenAI-compatible protocol, not every registry login type:

- OpenAI API accounts.
- User-created custom providers explicitly selected in the compatible-account form.
- Gemini accounts only when their approved URL is the existing compatible API path `/v1beta/openai` (optionally ending `/chat/completions`) on `generativelanguage.googleapis.com`.

Native Gemini, Anthropic, OAuth and unrelated app identities are not silently transformed. Unsupported/legacy account rows stay disabled; no approved endpoint is rewritten. Broader native-provider adoption requires an explicit configuration mapping and its own regression evidence.

The pinned original SDK already prevents credential forwarding through redirects. At `hanlin-ai@9bcdecfc829d446a773a78b249e894e204b1bcaa`, `Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinChatProviderSession.swift` (Git blob `b67b7a4d99f84be2e0cc3df7863d5b263b66aef7`) installs `NoRedirects: URLSessionTaskDelegate`, which returns `nil` for every HTTP redirection. `HanlinAISDKProviderFactory.makeFetch` uses that session owner. No replacement transport is introduced.

## Signing and original-key preservation

The actual iOS target is `com.davidpovarsky.chavrusatext`; it uses `Source/ChavrusaText-iOS.entitlements`, which already includes `group.com.itorah.shared`. `Source/Maktabah.entitlements` belongs to the distinct macOS target and is untouched.

The new explicit Keychain array first lists `$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER)` to preserve the application's former default address, then `$(AppIdentifierPrefix)com.itorah.shared.credentials`. The Info value `SharedKeychainAccessGroup` names only the latter. All prefixes must be expanded by the actual build/signing configuration and authorized by the installed profile. No team prefix is hardcoded. Widgets/macOS and existing CloudKit containers are unchanged.

## Evidence and open gates

Root reports the SDK's 45 core and 19 adapter tests passed on Mac/Xcode 27 at integrated Settings source `d016266`. Those are SDK results; they do not establish this consumer's app acceptance.

This candidate adds **eight authored native tests**, covering deliberate selection, exact host dispatch, refresh/provider invalidation, deletion without fallback, changed origin, same-origin API-path changes, compatible versus native Gemini, and legacy nonmigration. They inject test storage and skip the actual signed-capability probe; they are not OS entitlement proof. Independent source review identified the same-origin path freshness case; this implementation and the eighth regression address it. That review is not native/UI acceptance.

The following remain OPEN until the native/release owner records exact-source evidence:

1. Resolve the new pinned remote Swift package through the actual Xcode project and retain the resulting `Package.resolved`; this candidate does not fabricate a resolver-produced lockfile.
2. Compile the actual iOS host and run `OtzariaHanlinSharedAccountConnectionTests` in `Maktabah-iOSNativeTests`.
3. Test the genuine form in English/Hebrew, iPhone/iPad and the existing original/manual path. Verify the book-read toggle resets and the original owner rejects stale/replaced sessions. Account-list errors must remain distinct from an empty list.
4. Refresh the repository's source-bound input/ownership acceptance for this new diff using its existing process. The active owner's previous final-source receipt cannot be reused as though these files were its inputs. No verifier or protected vendor tree was relaxed to admit the candidate.
5. Inspect expanded entitlements and provisioning for the actual iOS archive. Install Settings and this consumer separately; prove account read/update/delete, unavailable/locked errors, selection freshness, original-key preservation and real App Group receipt observation.
6. No merge into the active release branch, sibling archive, upload or TestFlight delivery is claimed by this source candidate.
