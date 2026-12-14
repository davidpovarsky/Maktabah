# Original notes API binding

The fixture follows the original production source already present at `d0d10e0540553f015df0c5fbdfebebec979d992e`, unchanged through product fix `d3a3534e4161670863ab698b2d488243952fcd9c`. These are source facts, not an additional live acceptance claim. Orly independently reviewed the product delta and this original API binding during V5.

- `server/broker.py`, shares/notes dispatch: GET returns `store.notes`; POST and PATCH return `store.write_note` directly. There is no `{note: ...}` response envelope. SHA-256 `536c76b92d8bf9d8d367ab9cb95f11fce7fbb048c2e8c5429f7766245c4b17fd`.
- `server/store.py`, `notes`: authenticates the bearer and the exact share, selects every `m_notes` row for room/share, orders by created/id, and returns `{notes: rows}`. The query has no deleted filter, so tombstones remain visible to the client.
- `write_note`: preserves exact request keys, authenticated room/share access, author-only edit and expectedVersion CAS. The original transaction increments version and sets deleted for an empty edited body; its return is the direct complete Note row. SHA-256 `a033da0441f1cc1fa8d071024509023aed25a506707028f000b93edf736f0a9e`.
- `packages/communication-web/api.ts`: Note contains id/room/share_id/author/body/version/created/updated/deleted. `request<T>` returns the parsed successful JSON directly. SHA-256 `744ac314d61ec63c93e4f4bdbf2e6310680934d66935b6d01d9769e6a1db329d`.

Therefore `mergeNotes([row])` consumes the original successful write response, and merging GET snapshots by note ID/version preserves deleted rows and prevents older snapshots from restoring a prior version. The component change does not alter the broker, store, API contract, rights or original writer. The component test was not rerun for this source review.
