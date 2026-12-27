# Changes

Every fix, addition or adjustment, newest first: what it was, what changed, why, and what must not be broken.
Search this file for an area before changing it. Major choices are in `docs/FORK_DECISIONS.md`.

## 2026-12-27: Navon, HanlinSDK moves from c5a675bad to 9eafd8d2a
- **Was:** with an account connected, nothing in the chat led to the providers screen, though the text for a refused key sends
  the reader there. Links in answers were blue on dark paper. In the lowest window a waiting quotation was cut once a draft
  was typed.
- **Changed:** the pin only. The options menu has "Model providers", dark links use the app's accent, and the lowest window is
  268 points high instead of 240.
- **Seen on screen, iPhone and iPad:** all three, the low window also with a photo waiting.
- **Keep:** the pin is on `codex/navon-maayanot-20261227`, which leaves out the standalone app's opening (PR #135). That opening
  was never built in Maayanot: build it here before pinning a commit that has it.
- **Test:** `lowWindowHoldsAOneLineQuotation` in the SDK. The menu item and the link colour were checked on screen only.

## 2026-12-27: Navon, HanlinSDK moves from 7819819b2 to c5a675bad
- **Was:** the header of the model picker showed the internal identifier of a provider the reader had added.
- **Changed:** the pin only. The header shows the provider's name.
- **Seen on screen, iPhone and iPad:** the picker, a refused key in plain Hebrew, first questions on erased devices without a
  freeze. On iPhone also: the long chats in the app's colours.
- **Still open in this pin:** in the lowest window the one-line quotation is whole only while the draft is empty. The SDK
  branch has the fix (0f4fc6172, e4040b183).
- **Test:** the SDK's own suites, passed on iPhone and iPad with this commit.
- **Not in this pin:** the "Model providers" item of the options menu and the accent colour of links in the dark (95881578c).
  Both were seen and work, but on the SDK branch they sit above the standalone app's new opening (PR #135), which was never
  built in Maayanot.
- **Keep:** build Maayanot with PR #135 before pinning anything above it.

## 2026-12-27: Navon, HanlinSDK moves from 35d892d06 to 7819819b2
- **Was:** the side column opened empty, a long draft was lost when the chat was closed and reopened, and some errors were
  in English or Chinese. On a new installation the first question could freeze the app.
- **Changed:** the pin only. The reasons and tests of each fix are in the SDK's own `CHANGES.md`.
- **Seen on screen (64f7a7bea):** column, draft, move in the middle of an answer, photo refusal. **Not yet seen:** the one-line
  quotation of a low window, the refusals of OpenAI-compatible providers, and the freeze fix.
- **Keep:** do not go back below 7819819b2, or the freeze returns.

## 2026-12-27: Navon, the long chats keep the app's colours
- **Was:** a pale band stood behind the "long chats" button of the chat list, and a long old chat opened on white.
- **Changed:** both use the app's own background colours (`appBackground`, `appCellBackground`).
- **Keep:** the button's row needs a background, because the list scrolls under it.
- **Test:** none; colours only. To be seen on screen in the next build.

## 2026-12-27: Navon, a tapped source no longer ends in a false alert
- **Was:** the verse opened and was marked, and then "the source is not available" appeared, for every Otzaria source.
- **Changed:** `openNavonSource` asks the reader itself when the shared confirmation is in doubt (`native_effect_uncertain`).
- **Why:** Otzaria loads the whole unit around a line, and the shared confirmation wants the loaded place to equal the asked one.
- **Another book (new tab):** the first fix still gave the alert there. The reader is now asked for its text on screen without
  the tab's saved marker, for up to a second (`readerContentOnScreen`). Seen on iPhone from the same book and from another.
- **Keep:** the shared confirmation stays strict, and the line itself must be on screen (`ActionReaderDestination.isShown`).
- **Test:** `testAVerseShownInsideItsChapterCountsAsOpened`.

## 2026-12-26: Navon, a source from another book opens in its own tab
- **Was:** such a source was always refused (`current_reader_binding_unavailable`).
- **Changed:** the current tab is used only for a source in the open book of the same library (`MaayanotNavonPlace.holds`).
- **Keep:** the routing layer refuses another book in the current tab on purpose. A refusal is logged by its code, never with the link.
- **Test:** `testOnlyASourceInTheOpenBookStaysInItsTab`.

## 2026-12-25: Navon uses the accounts shared by all iTorah apps
- **Changed:** accounts, keys and models come from the shared store (`MaayanotNavonSharedAccounts`).
- **Keep:** keys stay in the shared keychain group only; private keys already saved are never deleted; no silent change of account.
- **Test:** `MaayanotNavonSharedAccountsTests`.

## 2026-12-25: Navon's window has one bar and shows a passage as a quotation
- **Changed:** the chat's own bar holds the name, history and new chat; "Ask" hands over a quotation, not text.
- **Keep:** the full screen is off by default until approved, and the name comes only from `MaayanotName.hanlin`.
- **Test:** the quotation tests in `MaayanotNavonChatTests`.
