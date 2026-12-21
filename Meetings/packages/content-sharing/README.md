# Content-aware resolution and transfer

`resolveSharedContent` is a pure decision function. Input availability must come from trusted content, rights and file adapters. A remote participant's self-declared permissions or mapping are not trusted facts.

Resolution order is:

1. Exact local engine/book/edition/version/hash and location: open the local handle, transfer zero bytes.
2. Verified exact edition/location map: open the mapped local handle and disclose the edition change. A selected range additionally requires an exact matching source selection and verified target selection; never reuse original UTF-16 offsets in another edition.
3. Authorized, unexpired HTTPS source on an approved origin, with exact content and location identity.
4. An unexpired bounded transfer with sender consent, receiver consent and permission to transfer the selected content.
5. An explicit unavailable result.

The resolver does not scan libraries, invent source IDs, substitute editions, fetch full libraries or request public network content.

`downloadSharedContent` receives a URL issued by the canonical authorized file service. It refuses other origins, redirects, expired access, oversized data, length mismatch and SHA-256 mismatch. It supports progress, cancellation and at most two retries for network failures. Server authorization is still required for every request and is not replaced by client validation.

`SharedContentMemoryCache` is bounded and expiring. Create a separate instance per room/access context and call `clear()` on exit or authorization revocation. It uses copied verified bytes, does not persist private content and prevents an in-flight put from restoring content after clear. Caller-held bytes and platform memory reclamation remain the host's responsibility; this is not a secure-erasure guarantee.

The web and native adapters own content rendering and engine-specific location mapping. Unit tests of these decisions are not physical-device, real-edition-map or licensed-corpus acceptance.
