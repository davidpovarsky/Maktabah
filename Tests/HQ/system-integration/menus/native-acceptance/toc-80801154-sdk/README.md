# Exact TOC acceptance SDK qualification

These retained outputs qualify the two complete changed XCTest source files at
`80801154ea33a89ee02bc05166f4a70ac3f0ae29`. They do not alter or qualify the R1
application product. The code commit is based on
`ec8a92f5f74d05ce8ac4a17ad8932df66f8e6744`.

| Input | Verified Git blob | SHA-256 of the compiled bytes |
| --- | --- | --- |
| `Maktabah-iOSNativeTests/SystemMenuNativeAcceptanceTests.swift` | `03ce121725c41b60580dce2a65614c2f2235a40d` | `1160ef8be44f8ed8a65e92c2421a63d6edd51ccb74925d2e20b92e654117b8a2` |
| `Maktabah-iOSUITests/SystemMenuBarAcceptanceTests.swift` | `b6e5ed936fe9298cd4a88bcc2925ce855b640912` | `dcf46950d3f321a1fec144aa252091e50164af55aa7b43eae6038b583503bc68` |

`RESULT.json` is the unchanged source-bound Mac receipt. Its SHA-256 is
`aa78a8b03157ee8b39c3fe105fe62dac6d5bdd7dcb120c2396a87fa4999c2cf4`.
It records the actual Xcode, SDK and Swift versions, complete compiler commands,
retained application-contract module identity, every Swift input hash, actual
exit statuses, and the final Git-object comparison. All five referenced logs
are retained byte-for-byte. They are empty because the successful compiler
commands emitted no diagnostics.

The check uses the actual Apple SDK and the earlier menu gate's explicit
application-contract boundaries. In particular, its `Maktabah.swiftmodule` is
the retained contract module, and `UIBaseContracts.swift` substitutes only the
test-base declarations for this SDK signature check. These boundaries are not
genuine app, provider, renderer or UI runtime evidence. They are never injected
into the actual native tests or the application product.

**Application built: false. Native XCTest cases executed: 0.**
The original app/test products, installed original corpus, hosted execution,
visible iPad system-menu interactions and zero-skip verification remain required.
All four hosted and four visible menu cases remain **NOT_RUN**.
