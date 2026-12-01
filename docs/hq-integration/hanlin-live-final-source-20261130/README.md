# Hanlin Live: explicit final source admission

This change prepares the original one-case live fixture to consume a later,
fully admitted current Debug application and XCTest runner. It does not build an
application, produce the final source manifest, read a provider credential, or
execute a native/provider test.

## Why this is needed

The original live runner always compared the four product trees with historical
source `d3da55417a30e9a06b0255e2d0b561955034b260`. The final source generator
`52a384319b551df5868f37988bdad234e782e941178727a9bfbe7c70df5c1df3`
only emits the three existing source binding JSON files; it cannot change that
comparison. As a result, even a qualified current application would have been
refused before its live journey.

The new explicit `--final-product-source` option reads the committed
`final_product_source` reference from the focused build inputs, requires the
canonical manifest path and its frozen digest, then calls the complete unchanged
`final_integration_source.verify`. The verifier's historical source, four roots
and focused-input path must still be the original contract. The selected proof
and verifier hash are retained in `source-before.json` and `source-after.json`.
The exact focused-input bytes are checked against that proof before their use.

The default invocation retains the exact historical four-tree predicate. The
existing retained-build continuation also compares the selected final proof,
so a changed or missing proof cannot be combined with an older built image.
There is no fallback after a final verifier refusal.

## Private execution after the remaining prerequisites

Use the original live CLI in the existing qualified private workspace:

```text
python3 Scripts/CI/runtime27-hanlin-live.py --api-key-stdin --final-product-source
```

An owning process supplies the existing credential through standard input.
No key belongs in the command, launch environment of XCTest, source, receipt or
artifact. This preparation performs no credential transfer. The established
Windows locator is the `GEMINI_API_KEY` value name in `HKCU\Environment`;
the readiness packet records only the verified name's presence.

The selected workspace must contain the original successful
`build/hq-stage2/result.json`, Debug application at
`build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app`, and its real
XCTestRun. `EXPECTED_CHECKOUT_SHA` must be the actual immutable checkout. A local
Mac invocation uses a fresh explicit `OTZARIA_LOCAL_RUN_ID` UUID; a genuine
Actions invocation retains its real run/attempt identity. The original runner
rejects ambiguous ownership. Its SDK route is checked against the actual app
before and after the journey. The original miniature database preparation,
native selector, model, endpoint, assertions, strict one-pass/zero-skip review,
owned simulator cleanup and evidence sanitization remain unchanged.

The current Debug build may be reused only when its source, generated project,
SDK proofs and actual images match the original runner's checks. This option
does not admit Release products as a Debug test build. The legacy
`otzaria-hanlin-live-native.yml` is not dispatched by this change: its public
DerivedData cache route remains unsuitable for the newly private SDK.

Final source binding generation still waits for the genuinely qualified SDK and
root's product/NOTICE freeze. The three final binding files remain untouched.
After that binding, the original real app build is required; these source
controls confer no native or provider acceptance.

## Evidence

`RESULT.json` records 20 passing source controls on Oracle: 15 new controls and
five existing retained-build controls. Twelve new cases use real disposable Git
repositories. The accepted final-verifier result in those new wiring controls
is explicitly a test double; the production call uses the unchanged full
verifier. There are no SDK, Apple, credential or provider executions.

`SOURCE_PRESERVATION.json` compares syntax trees with the original live source.
All original classes and functions except `source_context`, `main` and
`bind_original_build` are unchanged. After removing the new explicit source
flag, `main` is identical; after removing the new final-proof equality field,
`bind_original_build` is identical. The original historical four-tree predicate,
imports, model and selector are identical.

`CURRENT_STALE_PROFILE_REFUSAL.json` is a separate actual invocation of the
unchanged full source verifier against the currently committed stale source
profile. It correctly refused the mismatching current product/XCTest trees.
This observation verifies that the new option does not promote today's pending
inputs into an accepted final profile. It is not an application test failure.
