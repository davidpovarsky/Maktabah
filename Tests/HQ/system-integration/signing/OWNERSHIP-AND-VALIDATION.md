# Phase-aware native extension signing

Owner: `/root/apple_surface_research`; parent owns cumulative integration/release.
Worktree: `C:\Users\DAVID\Code\Maktabah-system-signing-profiles-20261130`.
Branch: `codex/system-signing-profiles-20261130`.
Clean base: `a23a45e8bf74323b8e7c48824976d65f08faeae5`.
Maintained upstream HEAD, rechecked before edits:
`4203de5fd77beb119e5826e039be1a61325f7be0`.
Merge base: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.

AGENTS.md, PROJECT_AGENT_GUIDANCE.md, UPSTREAM_INTEGRITY_POLICY.md, the relevant
project-board entries, c25 signing skill and its live Windows source were read.
No existing user changes were present in this isolated worktree.

| Path | Classification | Necessary change | Preserved behavior / verification |
| --- | --- | --- | --- |
| `.github/workflows/ios-testflight.yml` | DOWNSTREAM_OWNED, shared release seam; absent at pinned upstream | Add declared-extension profile preparation, explicit profile variables, exact export mappings and per-extension validation | Keep the original main-only automatic/manual flow, main entitlement validation, native/runtime release gates and upload decisions. Verify shell/YAML structure and original-step preservation. |
| `Scripts/CI/app-store-connect-provisioning.py` | DOWNSTREAM_OWNED; absent at pinned upstream | Allow the existing profile creator to accept an explicit role-specific name | Default name, public API client, certificate lookup, main CLI and main capability checks remain unchanged. |
| New `Scripts/CI/system_signing_policy.py`, `system-extension-signing.py` | DOWNSTREAM_OWNED | Derive shipping targets from the existing manifest; validate actual profiles/signatures/settings and create only profiles using the installed certificate | No certificate/AppID/App Group mutations. Reject missing association before a native archive. Reuse original ASC client/profile creation. |
| `Tests/HQ/system-integration/signing/**` | DOWNSTREAM_OWNED | Focused policy controls and source-bound nonsecret evidence | Explicit metadata/test boundaries; no signed archive, OS-runtime or TestFlight claim without real products. |

No application, renderer, engine, target identity, PBX, entitlement or dependency
version is changed. R4 remains frozen separately at product `29d99ad414` and
evidence `7e56c81e0`; parent owns its subsequent shared compiler corrections.

The original workflow asks automatic signing for an Apple Development identity.
The final extension archive/export uses the already imported Distribution
identity and explicit profiles. The original main-only path remains intact.
Separate normal automatic Development provisioning may establish the required
App ID group associations. Parent explicitly permits a necessary Development
identity after reuse inventory, but forbids revocation/replacement of any existing
identity or creation of another Distribution identity. That operation belongs to
the exclusive native lane and needs independent before/after profile evidence;
the release helper does not infer association from the enabled capability.

Actual Apple evidence before implementation: documented GET requests authorize
all three extension IDs and the existing Distribution certificate. Creating one
SystemIntents IOS_APP_STORE profile with that same certificate succeeded (201),
but its App Groups entitlement is empty. It is retained privately and uninstalled.
This proves an association prerequisite; it is not an authentication rejection.
No browser, certificate creation/revocation or group mutation occurred.

Rollback removes the additive helpers and narrow workflow hooks. Existing main
signing behavior and all user content remain owned by their original components.
