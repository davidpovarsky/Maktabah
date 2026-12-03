# Original Hanlin model catalog in the existing Otzaria conversation

Product commit: `5007c50f4b284ee090201bd4d636f061bc8a2d96`
Product tree: `03031a522c08d959e4ebf9dab41fa015d76c2b88`

The two existing host Swift files now expose the original Hanlin saved-model picker and original Models/Providers settings. Selecting or connecting a model sends no conversation turn. The existing temporary connection form and its native acceptance selectors remain available. Changing the connection kind or selected model clears the book-access toggle.

## Ownership and original API

The app retains one private original `HanlinApplicationContext`, selected by its actual bundle identifier and explicit local provider-catalog scope. It uses the original application-support storage and protected credential writer. It does not open Hanlin's CloudKit, sibling App Group, or original app database. It does not call `createConversation`, mount a second conversation renderer, or create a second transcript/history writer.

The context is installed before the current `HanlinAssistantServices.sharedRuntime` call. This ordering satisfies the original SDK's one-model-container process contract. The existing MiniApps catalog borrows that same services object.

`prepareModelForHost` supplies the original engine, original model reference and preset instructions to the existing `HanlinAgentSession`. The SDK captures and revalidates its actual model, provider and protected credential generation. The host does not read or copy the credential.

For a book-read handoff, the original model is prepared before the existing native owner issues consent. Its current-host callback is suspended during actual dismissal. After the original owner accepts the exact connection nonce, one successor with the same conversation UUID and namespace may activate that callback. Synchronous session revocation clears the callback before the existing async cancellation/drain. Provider preferences remain private app settings; a study profile UUID is not treated as an authenticated shared-account identity.

The original model/components/runtime API source blobs and exact99/e09 identities are recorded in `integration.json`. The original `HanlinApplicationContext` file differs between99 ande09, including later native-fixture preload; no whole-file equivalence is claimed.

## Verification and exact remaining gate

Root ran one Google Swift6.4.3 iOS-target syntax parse of both exact product files. Its preserved `ROOT-SYNTAX.json`, stdout and stderr identify that check. Python syntax and Git whitespace checks passed. These checks do not load Apple APIs or typecheck the application.

Six regression methods are authored in `Tests/HQ/hanlin-consumer/OtzariaHanlinCatalogHostBindingTests.swift`. They cover a fresh original host callback, one-time direct activation, refusal while suspended, same-UUID successor activation, rejection of foreign conversation/namespace, synchronous reentrant revocation, and actual Task cancellation. Their status is **NOT_RUN / 0 executed**.

The existing `tools/hq-hanlin-consumer-store.py` supports opt-in `--catalog-binding`. It compiles the complete production declaration byte-for-byte with its original imports and complete original SDK contract modules. It uses the original strict XCTest verifier and filters only this six-method suite. Default existing store behavior is preserved. No new SDK interface, engine or test outcome is synthesized.

Mac1's bounded fresh capacity/version probe timed out. On Mac2, memory and disk readbacks completed, but the active-process probe timed out and reported `left_running:true`. No Apple compile was launched and no existing job was interrupted. The Google runtime combination is already known to lack CryptoKit for the unchanged original PlatformContracts module; that failure was not repeated or worked around. Exact observations are preserved in `capacity.json`.

A usable Apple slot must run these six controls once, then the current complete app must typecheck and exercise the actual original picker/provider settings, SwiftData/Keychain generation invalidation, saved-model book-consent reopen and cancellation. Live model, native UI, physical-device, ABI and TestFlight acceptance remain separate gates. The earlier 20 native store/reader component tests were not rerun or expanded to cover this change.

Authenticated shared-conversation cutover and deployed External MCP still require their original account/issuer/installation bindings. This private model catalog does not assert either capability.
