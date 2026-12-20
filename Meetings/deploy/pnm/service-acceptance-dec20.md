# Recovery and original room moderation, 2026-12-20 UTC

GCP staging sibling only. Parent b37de54da3, recovery 945abb9d31, mediation 3f78a91b0e, persistent denial c1b1097bfe. The pinned LiveKit Meet gitlink was initially absent. A clean independent checkout of 489508e43b passed the upstream verifier. Next 15.5.29 build 4u5KcljtEdXcS1UQugkZ1 used NEXT_PUBLIC_MEETINGS_CLIENT=pnm. Original PNM client assets from sync-denial-dist had index SHA256 8b56a1fa5dac77be9d50c8721b308ab360255d0815c00a93f96e182b1f0dcf31. The private network namespace used the installed staging LiveKit executable with independent configuration, PNM v2.5.7 and the original protocol 1.6.3. No active shared ingress was altered.

## Results

- Run 3965171 on 3f78a91b0e connected two Chromium 160 contexts with synthetic devices and pinned local certificate. After both disconnected at 19:49:52, PNM logged automatic end at 19:50:33. At 19:51:22 both original canonical identities rejoined and established media. This is a passing recovery scenario. The previous 502 lacks sufficient telemetry to infer its exact cause. The upstream creation lock allows 15s and the previous broker allowed 6s. Only transient create calls retry once. Join tokens never retry.
- Run 3971110 on c1b1097bfe repeated both media admissions. From the live browser contexts, original protobuf removeParticipant rejected guest and mismatched room with HTTP 403 each. Host removal returned HTTP 200 and provider status true. Guest media issuance then returned 401 and host issuance still returned 200. Original endRoom returned 200 and provider status true. Host media issuance then returned 410. These were endpoint checks from actual authenticated PNM clients. Menu interactions were not tested.
- The first final relaunch 3970218 failed on a wrong local sidecar dependency path and was shut down. The corrected launch reused its unspent fixture tickets. All three launchers stopped. The shared private broker and LiveKit stayed active.
- 78 Python tests passed including provider-acknowledged revocation surviving a RoomService failure. The isolated nginx test changed native signaling, PNM polls and uploads from 204 to 403 on removal. Both file destination policy checks passed.

## Reproduction and evidence

All paths relative to /mnt/development/projects. Only use the retained private fixtures inside an independent loopback network namespace as described in boundary/README.md. Deploy the updated staging.nginx.conf, pnm-upload-policy.cjs and broker together. The updated sidecar requires Origin for end and remove, forwards only validated protobuf to PNM, then checks the canonical commit before returning success. Do not expose internal broker paths.

- meet-pnm-service-js1220/build3.log, suite2.log, gateway.log and upload.log
- meet-pnm-boundary-private/s1220/mod.log and idle.log, run-3965171/pnm.log (private). The idle script reopens both participant contexts after 90s. Idle log SHA256 7d005031c2f5c02b20b5b88e6341904625325aad402f1862a989ec560aad4d91.
- meet-pnm-boundary-private/s1221/mod2.log SHA256 da77eaaab7c2bfc46d981464d368a659b7526259e7cbbf508c82ddfc1854607b. Launcher s1221/start.py, checks s1221/check.sh and mod.cjs. Reissue authorized test fixtures before rerunning. Previously consumed tickets cannot be reused.

## Remaining shared acceptance

The shared server responded HTTP 200 on its local health endpoint. Services task 1221368123156115 has no subsequent owner handoff after the 02:23 UTC request. Amir's original 13bc911509f8c13d4268b3b7facd9d8a7f3c908a implements consent revisions at admission. It does not activate a Meetings issuer or revoke an ongoing stream. Require the existing owner's tenant, approved issuer, audience, consent and invitation contract, revocation delivery and staging webhook routing. Verify TURN, complete signaling ingress coverage and Web/Swift against that shared target. The provider operation and local commit use separate processes. A crash in between still needs authoritative event reconciliation before production.
