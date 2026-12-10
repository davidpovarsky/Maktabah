# Original search-history localization

## Change and scope

The original global search history displayed five Hebrew literals with no matching catalogue entries. Its UIKit header assigned a literal only in makeUIView and its update callback was empty. The allocated correction stays in the existing component and the original app catalogue.

The empty-state title uses **Search Book Text**, preserving the exact original Hebrew full-text scope. The actions reuse **Delete** and **Clear All**. Three new catalogue entries provide the title, **Recent Searches**, and **Enter words and press Search.** in English, Hebrew, Arabic and Indonesian. All 819 existing entries and their raw bytes are preserved. No existing translation is rewritten.

The existing UILabel retains its instance, preferred headline font, Dynamic Type behavior, natural alignment, multiline wrapping, accessibility header trait and identifier, hugging/compression priorities, and original sizeThatFits implementation. Its make and update methods resolve the header through the SwiftUI environment locale and LocalizedStringResource. Both methods assign text on the same UIKit view; there is no replacement view or synthetic locale store.

## Why LocalizedStringResource is used

Apple documents that the locale argument to [String's interpolated localization initializer](https://developer.apple.com/documentation/swift/string/init(localized:table:bundle:locale:comment:)) affects interpolated values, not the lookup language. The [LocalizedStringResource locale](https://developer.apple.com/documentation/foundation/localizedstringresource/locale) chooses lookup language. The original SwiftUI environment is observed and applied to that resource before resolution, so an updated environment can refresh the retained UILabel.

## Ownership and integration

Base: 7ae0460850744de668104ce1116e38974fd490d3. Separate worktree and branch: otz/history-localization-04cf8e1a. Root allocated these two product files; Search explicitly acknowledged no overlap. The same two input blobs were verified in root successor 2d8fedac04e14fe67a3dafe890700ef6b5af6e84 before editing.

Current maintained upstream main was read as 4203de5fd77beb119e5826e039be1a61325f7be0. The history component is downstream-owned; the catalogue is the original shared integration surface. Fifteen open PRs were checked for the two paths. Only the catalogue appears in PR2 and PR4. PR4's actual patch contains none of these five keys. PR2's unavailable patch was resolved by reading both frozen catalogues: the three new keys are absent; the two reused existing entries are not modified here. Its historical incoming upstream omission of Hebrew values is not applied.

## Validation and remaining gate

- Parsed the complete resulting catalogue, confirmed 822 unique entries and all four locales for the three additions.
- Verified all 819 old entries unchanged. Removing the one exact 2444-byte insertion restores the original catalogue byte-for-byte.
- Reviewed the exact two-file diff and ran git diff --check.
- Preserved original action closures, query identity, destructive role, accessibility identifiers, native label styling and layout behavior.
- Independent QA reviews the frozen source patch separately.

No compiler, simulator, compiled-catalogue or UI run is claimed. The original Hebrew/English UI, layout, accessibility and physical-device gates remain with the existing product/release acceptance owners. No historical 55/134/91/88/native7 suite is repeated or counted as acceptance of this new UI patch.

Rollback is the exact two-file commit revert. It touches no user data, history records, engine, settings or persisted workspace.

Root copy review corrected the initial generic book-search title in301d3772. This normal child preserves the original full-text title; it does not change UILabel locale propagation or acceptance scope.
