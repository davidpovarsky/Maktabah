# Entity-query execution target correction

## Source and ownership

- Task owner: ChatGPT /root/apple_surface_research.
- Branch: codex/system-query-targets-20261130.
- Exact starting source: 7efdac55ef04d90dec94aa3aef0442d602b4226e (R2).
- Maintained upstream HEAD rechecked: 4203de5fd77beb119e5826e039be1a61325f7be0.
- Merge base: a0ed0df908a6cb38bc459d4baaeb400f447b2fc4.
- Initial isolated tree was clean.

| File | Ownership and origin | Necessary change | Alternative and verification |
| --- | --- | --- | --- |
| Source/ChavrusaText/SystemIntegration/Background/Intents/MaktabahBackgroundEntities.swift | DOWNSTREAM_OWNED; absent from maintained upstream; introduced by downstream 22b98967b5bc6d7248281ed348ee815858824d15 | Pin both original EntityStringQuery implementations to the App Intents extension | Reuse Apple's existing EntityQuery requirement and the same declaration convention as existing business intents; no new provider, query, entity ID or metadata architecture |
| This note | DOWNSTREAM_OWNED | Retain finding, original SDK declaration and evidence boundary | No application or runtime behavior |

## Concrete finding and correction

The original business intents already set allowedExecutionTargets to
appIntentsExtension. Their two original queries were also compiled into the main
application, but inherited the default query execution target policy. An intent's
process restriction does not independently pin its EntityQuery.

Each of MaktabahBackgroundBookQuery and MaktabahBackgroundLocationQuery now adds
exactly the same extension-only static property used by the business intents.
Entity identities, query methods, original backend selection, service calls,
localization, target membership and existing shortcuts are unchanged.

## Actual primary-source review

The installed Xcode 27.0 (27A266a) iPhoneSimulator27.0 SDK was read directly:
AppIntents.framework/Modules/AppIntents.swiftmodule/arm64-apple-ios-simulator.swiftinterface,
EntityQuery declaration at lines 4199-4209. It declares:

    @available(anyAppleOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { get }

EntityStringQuery inherits EntityQuery. The SDK supplies a default implementation,
so omission compiles but does not express the required process restriction.

Apple describes the independent AppIntent and EntityQuery process choice and its
default allowance in:
https://developer.apple.com/documentation/appintents/intentexecutiontargets

Shared code placement and per-bundle metadata:
https://developer.apple.com/documentation/appintents/configuring-the-runtime-behavior-of-your-app-intents

## Evidence boundary and rollback

This is source/SDK declaration review and an exact two-line product diff.
No compiler, provider substitute, optional unit suite, simulator or native system
invocation was run for this correction. Real installed query resolution with the
containing app terminated remains required by the native system acceptance gate.

Rollback is removal of these two properties only; it restores the previous
default routing policy. No data migration or persistent identity changes occur.
