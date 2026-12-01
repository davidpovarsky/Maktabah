# Original Notebook editor consumption in Otzaria

Status: source integration; full application compilation, runtime resources and UI acceptance remain open. This file does not grant shared-storage enrollment or qualify a release.

## Immutable dependency

The iOS application consumes the original dynamic NotebookKit product through the Vendor/NotebookEditorSDK Git submodule, from https://github.com/davidpovarsky/notebook-hebrew.git at e7ac497c3a89d38ea57347814bca2dc7a781ba20.

- NotebookKit package tree: 2a25d6bbd4351e7f54b2b477b01b7926827b0f8b.
- Original sibling NotesSyncKit package tree: 76778a5250c82f15027a2c11c8f9edee385c0330.
- The existing 14-check SDK receipt belongs to this graph. A different NotesSyncKit tree requires its own composition evidence even when the NotebookKit tree is unchanged.
- Three remote package pins are imported verbatim from the original SDK lock: BeautifulMermaid 1.0.4, elk-swift 1.0.2 and SwiftMath 1.7.3. Every pre-existing Otzaria pin is preserved.
- Restore the exact submodule with git submodule update --init Vendor/NotebookEditorSDK; use its committed Packages/NotebookKit manifest. Never copy its editor, store or resource implementations into the host.

Only Maktabah-iOS links this product now. The original package requires iOS/macOS 27; this integration does not change the existing macOS target deployment or claim an embedded macOS editor.

## Original resources and signing

The Xcode application target calls the unchanged vendored Config/notebookkit-resources.sh after normal resources and before the original-style framework embed/sign phase. It transfers the generated NotebookKit/SwiftMath resource bundles, copies the original privacy manifest and requires actual generated App Intents metadata. No substitute App Intents metadata or fabricated resource bundle is generated. The dynamic framework is embedded with CodeSignOnCopy.

Runtime acceptance must inspect the actual compiled app for the framework, original editor resources, localization/fonts and generated metadata, and open the genuine Notebook editor. A successful package test does not establish these app-level conditions.

## Host boundaries

The downstream host uses the producer's public NotebookEditorStorage, session and original view. It owns only the Otzaria projection, original annotation lifecycle/CAS, current profile/source validation and editor presentation. The host cannot create an independent Notebook database, flatten unsupported Anytype bodies, grant attachment access or convert a preference change into migration.

Plain text, exact UTF-8 Markdown/AsciiDoc and opaque unsupported native data must be distinguished by their actual saved formats. Unsaved and uncertain writes retain their original operation identity until reconciled. Shared Documents SDK storage enrollment remains a separate explicit contract and acceptance gate.

Owner and handoff: PRO-03, https://app.asana.com/0/0/1221057340293893 . Source and build evidence live with the unified-documents handoffs under /mnt/development/projects/evidence/unified-documents-pro-20261201/.
