# Meetings 3D

Use the matching Meetings broker with scene validation and the separate sceneIDs list. Initialize the pinned LiveKit Meet submodule. Install with Node 22 and pnpm 10.18.2 in Meetings.

- Three.js and its declarations are pinned to 0.187.0. See apps/meetings/components/viz/THREE-LICENSE.txt and pnpm-lock.yaml. The browser bundles OrbitControls and SVGRenderer from the official package. No external loader, font service, executable model content or glTF import is used.
- The study toolbar's 3D panel lists authorized scene IDs. Host creation uses the shared iTorah3DKit/Fixtures/mavoy.json, copied as apps/meetings/components/viz/mavoy.json. The existing board routes handle share, snapshot and atomic operations. The editor sends only edited elements plus the scene root for a bound parameter. Extra properties stay attached to their elements. Undo/redo is limited to the latest local edit at its acknowledged revision. Conflicts require explicit discard. A retry uses the original operation ID while mounted.
- The renderer uses a right-handed Y-up scene. Timeline values interpolate linearly between numeric keys, visibility steps, variants override tracks. Openings use two jambs and a lintel. Paths use cylinders with the same diameter rule as RealityKit. Software fallback via Three SVGRenderer is limited to small models. The Web adapter rejects more than 120000 combined mesh indices. No asset fetching is enabled.
- A presenter can opt in to sending UTF-8 JSON packets on itorah.scene.camera.v1 with sceneID, position, target, time, selection and variant. Explicit follow accepts packets from the designated LiveKit presenter for the active scene only. Snapshots poll separately. Camera, timeline cursor and selection do not persist.

## Focused checks

Hosts can import an 8 MiB or smaller canonical JSON scene. The preview stays in memory and uses the same Three renderer. Only the explicit share action submits the model. Sharing starts a new room document at revision zero, keeps the scene elements, and discards the source document's ownership and top-level extensions. Common credential keys cause rejection. Metadata, labels and element extensions are included in the copy, so only import data intended for the room. This is a new room copy, not a live link back to a personal document.

Run with no real room credentials. Start Next on 127.0.0.1:4317 with VIZ_PROOF=1 and pnpm dev. The harness is development-only. Use a second terminal and set BOARD_FIXTURE to the absolute tests/server/board_browser_fixture.py path in the matching broker checkout if separate. Run the two projects sequentially because they use the same loopback port 4318. Set VIZ_RESULTS to retain PNG and JSON output outside test-results.

```sh
pnpm typecheck
node --import tsx --test tests/contracts/viz.test.ts
pnpm exec playwright test tests/viz --browser=chromium --workers=1
pnpm exec playwright test tests/viz --browser=webkit --workers=1
```

Optional SCENE_NATIVE=1 requires the prebuilt SceneExchange in ~/codex-work/viz-8936/Modules/iTorah3DKit/.build/debug on scaleway-mac. The test forwards loopback 54319 to 4318 and sends the temporary presenter session through stdin. Keep traces disabled. The Swift helper updates the marker color. Both browsers must observe revision 3. This checks Swift transport, not a physical RealityKit participant or live media session.

Preview timing starts when the host shares the local preview and ends when the room renderer is visible. The ack interval includes snapshot refresh. Guest latency includes polling. FPS uses requestAnimationFrame callbacks over 850 ms, not GPU frame counters. JS heap is recorded where exposed. These are single-run diagnostics, not production benchmarks. The test checks the WebGL2 version, counts rendered model pixels, and verifies the Swift marker color on screen before saving screenshots. It also simulates a lost operation acknowledgment during a view switch.
