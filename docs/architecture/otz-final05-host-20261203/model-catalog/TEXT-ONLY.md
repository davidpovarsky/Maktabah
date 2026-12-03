# Original model tool-capability correction

Product commit: `9fdeb22c48c098a5f19e402ce6bcb3bae77fb3e2` (tree `d474c67b5f1055be15b766b2dce4b996c923ab38`).

The original SDK99 and e09 source agree: `HanlinAgentSession` strips definitions only for `localLLM`, while the original Apple System provider declares no tool support and rejects nonempty definitions. The original shared engine maps the supplied definitions. A catalog model marked without tool support can therefore fail on an otherwise valid message if the consumer exposes its ordinary host catalog.

The existing Otzaria session now freezes actual prepared-model tool capability beside the original connection nonce. It uses a restrictive original-protocol host projection only for a model without tools, original localLLM, or the exact Apple System identity. That projection returns an empty catalog and empty step aliases/skills/instructions, refuses execution and delegates identity, cancellation and navigation to the same original authority. Tool-capable providers retain the original path. Apple provider kind alone does not disable a custom bridge.

Text-only messages skip original assistant tool-source preparation. Book consent is rejected before handoff and checked again at configuration. Model tools, skills and MCP selection are disabled in the existing interface; the user may still open MiniApps and Assistant settings manually. Saved tool attachments remain visible and removable, and prevent Send until removed. No provider selection, engine, conversation, history store, registry, key store or grant authority was duplicated.

## Evidence and exact limits

`text-only.json` binds all nine SDK99/e09 API blobs and four changed consumer files. `TEXT-ONLY-SYNTAX.json` records the single successful syntax parse of all three changed Swift files on Google Swift 6.4.3, targeting arm64 iOS 27, with unchanged before/after hashes and empty logs. The Python harness parsed successfully and Git diff validation passed. These are source checks; no Apple APIs or runtime behavior were qualified by them.

The existing six host-binding controls now have three additional real protocol-fixture cases: empty definitions/instructions without preparing original tools, foreign identity/revocation rejection, and cancellation before owner entry. All nine are authored **NOT_RUN**. The harness compiles the full production declarations byte-for-byte with complete original SDK contract modules. It never substitutes interfaces or reports zero executed cases as PASS.

A fresh Mac1 admission at 22:35:43 UTC on 2026-12-03 observed load 336.19/168.15/212.45, approximately 65.9 MiB of free pages, approximately 4.96 GiB occupied by the compressor, and a process probe timeout. Disk space alone had recovered. No native compilation was launched; no other worker's process or artifacts were changed. See `text-only-native-admission.json`. Mac2 was already under current documented pressure; no redundant probe or compile was launched there.

The next component gate is the first execution of these nine controls after real Apple capacity admission. The current complete App, model picker, SwiftData catalog, protected credentials, actual providers, UI and distribution remain separate gates. Prior native store1/reader19 evidence retains its exact recorded component scope and was not rerun or relabeled.
