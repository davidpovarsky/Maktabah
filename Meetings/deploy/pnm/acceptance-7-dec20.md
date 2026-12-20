# MEET-F · Chromium acceptance on 20 December 2026

Source d848d9005b, Next KbrCkfTD9306jucNVBCWe, Plug-N-Meet entry SHA-256 96972746243388af68ac0bcf03add737f53daffeeab53376b9da404304ef825c. Run 2669057 used the isolated GCP network namespace with loopback only and Chromium 160.0.8195.19. Separate contexts used QA host and participant identities, canonical broker credentials, authenticated PNM bootstrap and the original meeting controls. Synthetic media and controlled text excerpts were used. No public service changes.

## Web evidence

- **2D PASS.** Host drew a rectangle in Excalidraw. Operation HTTP 200 revision 1. Host and read-only guest received board 0a4ae512-f516-4644-981d-bb2a541c6d7e with a rectangle. Both fresh browser contexts reopened it at the same revision. Guest screenshot visually checked. Chromium reported an unload permissions-policy warning.
- **3D PASS.** Host toggled floor visibility from enabled to disabled in the alley model. Operation HTTP 200 revision 1. Both sides observed scene f82f26db-1669-46f8-8424-d0049b08dedf, guest read-only. Guest reopened the same revision. Guest screenshot shows the scene rendered with no floor.
- **Independent reading PASS.** One chat message received. Guest followed A, detached and opened B, remained on B when host opened C, then returned to C. The two Web clients recorded nonzero audio and video RTP counts in both directions. Guest screenshot shows C in the PNM content pane with the original chat and media visible.
- **Post-end API PASS.** After authenticated end, both host and guest retrieved both documents with full object equality to the pre-end snapshots and canEdit false. This checks stored state through the broker, without an app restart or a native client.

## Listener scale

- 2 attendees. 2 connected. 1 of 1 listeners had inbound audio and video at sample time.
- 5 attendees. 5 connected. 4 of 4 listeners had inbound audio and video at sample time.
- 10 attendees. 10 connected. 9 of 9 listeners had inbound audio and video at sample time.

One publisher and separate listener contexts joined sequentially. Successful setup times in milliseconds, sorted, were [4704, 6038, 8088, 8408, 9963, 11212, 12553, 22438, 26323, 29216]. Nearest-rank p50 9963 ms and p95 29216 ms. Times include browser context creation, admission, prejoin automation and waiting for a connected peer. These observations do not establish production capacity.

## Remaining scope

These runs do not establish normal user sign-in, a complete licensed library, edition matching, simultaneous editors, native or physical-device equivalence, full assistive technology coverage, TURN across networks, all upstream tools or public deployment readiness. Earlier candidate results remain separate.

## Private artifact SHA-256

Files retained in the development host QA directory. Logs and screenshots stay private.

```text
602835c52158604e19907b64d768dececaa550eb50352d49a9d7220bd9cd0ed6  board7.log
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797736484658-pre0.png
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797736484658-pre1.png
3e9a92f1bb08d299deaebf342e165cf1247ba6c538184b619a77eef3df8d6d4d  1797736484658-rectangle-0.png
13006f5cd4fabd9186eb917aeb98b3517f632513135a9565eeddfc1b40fb8a1e  1797736484658-rectangle-1.png
e5eb6ddebe52fef1cd3cf203c1aacdd428fe1da1c6add7cd0ed35c41e6d805a3  1797736484658-room0.png
7e8c9d598acc35e97331d9fbcf5cf938aeb7570cf49a2f23ce9fbb35e3a748e0  1797736484658-room1.png
af69b1b2abeec2a00401ea248ec964da6177cf37db2a24ccfd98e815ab5bb864  edit7.log
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797736544308-pre0.png
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797736544308-pre1.png
c16cdf1e9044db78d266babacd5c93ac3c77c11437ebd1a91727d69c3431f9ad  1797736544308-room0.png
7e8c9d598acc35e97331d9fbcf5cf938aeb7570cf49a2f23ce9fbb35e3a748e0  1797736544308-room1.png
303e22884808de7a1966799acd95c169c0ba45da54333fa78997df392ce5a87a  1797736544308-scene-0.png
f3efbd3b391613b7f6feb0cc2a2a4acf53408ac47f97f564f1fe93c2e5fa9e6b  1797736544308-scene-1.png
fca67ece645001cbf4d91a2f2a739cd3f552bb0e114ee7613cb598542aa3f1e3  abc7.log
bdc6e2d347d4eb7c290c1ece350f5498de246b6037cab0607bbe839897421beb  1797736633993-chat.png
c3db61a2e496fb7168157903352ad1059461fb618d7362499ce1325a40e9932c  1797736633993-guest-return-C.png
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797736633993-pre0.png
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797736633993-pre1.png
1a631bbf618f3460fdae51ce4251756f6e716f859e44599e4bf54378c158c069  1797736633993-room0.png
66e80c352981450ab3edc3dfec03549f5360750f0c24faceebb5f9aa4f6b1ee2  1797736633993-room1.png
87bbcea90160e8c6220f622de98933fd94a3fb8eda5c904d9610f7bc43978196  1797736633993-sourceA0.png
9b5fc09d17ecccb3f6704216507c9da02cfe209e251ffcbb851a161a8f892a76  1797736633993-sourceA1.png
361d90ea235e9a44db18d78743702755d341976beac498d686ed9dd39d1f2ee9  1797736633993-sourceB0.png
f26f32eaef87e0f95c66acc04a7db14473071f8d3c30b5ffd827d42ec32dacc4  1797736633993-sourceB1.png
99cb2d9647ef7f587a41c48d9558cdd8798daed80610d80d191c5dff9a03bb3d  1797736633993-sourceC0.png
4ae29c35b792d159e0a7cfa78250f388921ceb9ae26be43ba2a5ba3dcd37236c  1797736633993-sourceC1.png
a0acc6ff8b84b2383916d5fa0ef6a69a83f8bef3eef60e431160c1df7d50677a  1797736633993-study0.png
98a1d352f820b7856587beface9b8d48d7e031077038b093a62dd13a6837dc5f  1797736633993-study1.png
245cb2447b46b816ef7effaf16d24540b0b0c03cb68acca968b1166595f10530  archive7.log
7279af377f182e90a0075d9bb17b83a8698ff50312e9427976aadfd7083228ac  ten7.log
87b201d30f61bd9d5183f7ca213e08a7c47edfa005977f8a8bb3bc16b672c64e  1797736702393-pre0.png
969773528cd2c3f2db569ee7641692d44934a11c2771583c845156cd3c05b811  1797736702393-room10.png
888514a624fc1ce24f04b33aa2a8913697691b86350be99b2c8e38b4c54ceb21  1797736702393-room2.png
a2ebf529974d53155f4ef9b4b0c3663ed1bee06050d370dcf574007087fd8d87  1797736702393-room5.png
```
