# PRO-03 Apple target registration

The downstream host files are explicitly registered in the existing Xcode project; no SDK, package pin, database or original build pipeline is replaced.

| Input | Maktabah | Maktabah-Direct | Maktabah-iOS |
|---|---|---|---|
| Preferences, availability, draft handoff | yes | yes | yes |
| Native settings rows and translated catalog | yes | yes | yes |
| Original source-anchor projection | yes | yes | yes |
| Original Pinkha chooser/presentation | no | no | yes |
| Public source navigation adapter | no | no | yes |
| Original Notebook projection/storage/view consumer | no | no | yes |

The two iOS-only files require the existing original editor or public routing products already linked by the iOS target. No product dependency is added to macOS merely to make an unavailable native editor appear supported. Full macOS editor integration remains an acceptance gate with the actual SDK providers.

The preferences are presentation metadata. They neither select a document store nor enroll existing annotations. Original SQLite, CloudKit, consent and CAS ownership remain intact.

The canonical base contained five byte-identical repeated PBX object definitions (CloudKit source/file references and an iOS history build reference). This registration removes only those repeated definition lines; target references, source content and CloudKit behavior are unchanged. Conflicting duplicate definitions are refused.

Validation performed at registration: unique PBX object definitions, exact file existence, explicit target membership, and git diff whitespace checks. Native Xcode project parsing, app compilation and real UI acceptance are separate gates and must be recorded against the final integrated SHA.

The original NotebookKit package graph is pinned separately in docs/unified-documents/NOTEBOOK-EDITOR-CONSUMER.md. The three downstream Notebook consumer Swift sources have explicit iOS-only Sources membership; Maktabah-iOSNativeTests uses its existing synchronized group for the nine new consumer checks. Source registration is not a native test result.
