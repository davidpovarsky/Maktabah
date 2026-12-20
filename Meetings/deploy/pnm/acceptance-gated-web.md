# Independent Web verification · 20 December 2026 UTC

Private fixture run 2700132, application source e78e2ccb87b751312e2408ee4d4f6cb73a60b302, Next build KbrCkfTD9306jucNVBCWe. The served PNM entry SHA-256 was 8b56a1fa5dac77be9d50c8721b308ab360255d0815c00a93f96e182b1f0dcf31. All 297 paths and file digests in the deployed client directory matched [the inventory](inventory/client-files.tsv). Chromium 160.0.8195.19 ran in an isolated namespace with loopback and a temporary 192.0.2.18/32 dummy interface, no external route. Browser contexts used authenticated broker bootstrap and PNM controls. This does not cover normal invitation entry or public infrastructure.

## Open failures

* Live presenter transfer failed. The authenticated host changed presenter via the canonical API with the current epoch and received HTTP 200. The guest lost its media signal connection, the LiveKit validation path responded 403 origin_required and NATS reconnects failed. The study frame detached before the new presenter could draw. The host restored its own presenter role with HTTP 200. The gateway binds grants to the exact role. No authorization check was bypassed. A subsequent fresh bootstrap returned 502 pnm_unavailable before another transfer could be attempted.
* A separate first board attempt showed a meeting-ended message and timed out entering as listener even though the broker later showed both sessions admitted and the canonical room open. Retry succeeded. A later board-list selector timed out after returning from 3D. A new pair of contexts independently reopened the correct board. The browser also logged an unload permissions-policy warning.
* The Hebrew room carried English control labels including Fullscreen and Picture in picture. No full visual, accessibility, native-device, simultaneous editor, external TURN, long-session or production acceptance is inferred.

## Observed passes

* **Reading and chat.** Run 1797738369379 used two synthetic A/V publishers. Both received inbound audio and video. One new host message appeared once for the guest. The guest followed the host to a newly shared A excerpt, detached to B, remained on B while the host presented C and returned to C. The checks used QA-owned text, separate from the previous cohort.
* **Guest removal.** Run 1797738433118 used a newly admitted listener. Host removal returned 200. The guest's peer closed, host remained connected and replay of the old credential returned 403. One socket retry and one chat 401 were observed in 13.5 seconds. The guest saw the Hebrew removal message.
* **Board and 3D.** In 1797738549046 the host drew a rectangle on the live canvas, board 62b0babf-5961-40bc-99f3-4a4cdb603194. Both contexts saw revision 1 with the guest read-only. The same pair edited the alley model by toggling the floor off on scene f90f845d-7191-4688-b5c0-c46a0d5ad906. Both saw revision 1. The guest reopened the same scene. Guest screenshots of the rendered rectangle, alley and return to C were inspected. In 1797738628925 both fresh contexts retrieved the same board revision with the rectangle. No end-of-room retention test on this candidate.
* **Scale.** Run 1797738178578 used a single synthetic media publisher and additional listener contexts. At 2, 5 and 10 attendees all peers were connected and all 1, 4 and 9 listeners respectively received nonzero audio and video bytes. This was sequential admission, not ten publishers. Setup time includes context creation, authentication, prejoin and connection. The controller waited between launches for available memory. These waits are excluded from individual setup times.

Sorted successful setup milliseconds [4051, 5536, 6369, 6601, 7595, 9721, 10508, 15655, 23844, 26504]. Nearest-rank p50 7595 ms and p95 26504 ms. These observations describe one shared development machine.

## Private artifact digests

Only SHA-256 values and filenames are published. Raw browser logs and screenshots remain in the private QA directory.

```text
f2f9695bb7feb91f965c3632b98ef3f2f08b53fab8eb51a69e730a17b100dc54  ten7b.log
87b201d30f61bd9d5183f7ca213e08a7c47edfa005977f8a8bb3bc16b672c64e  1797738178578-pre0.png
62d51e5e692fc812ebb7452ebaff6c51ceb760061eeb4af6dea512764ba441cf  1797738178578-room10.png
e21f3a254b0e7ddd6af1ed7def99a1a8ebf66bb4ca33595a6f5ecaeb102bc7a2  1797738178578-room2.png
23f7e3fb4aa02d841d70a97e1e0fbc6163896f006fb7f63851d70a1bc25ca8d0  1797738178578-room5.png
08ca1fb34a5f03bd48c80bb4dc906a24fc8e33cf5b5593a651f379abd41852ca  abc7b.log
51738ce387f7999c1bd98f80fb9c4e47cf99c9d6833a487ebb66a6686a97bb7e  1797738369379-chat.png
bb52961547c9aba00871e4d91e919109fd5f815e09e41bd8a3868e8ca9750f12  1797738369379-guest-return-C.png
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797738369379-pre0.png
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797738369379-pre1.png
567cdd18523c7d2652b3cbd4d11e9771e8338d8f1400dd90337e9ce8509560ad  1797738369379-room0.png
56158edaff1ec46300bc4b4b632ce9b267384c130f22f1c047b598c167d717fd  1797738369379-room1.png
523f5abdf8f275203ef3eef204d9f7966583259112a1db26f2e19224b95ad624  1797738369379-sourceA0.png
31f8ea126767cbf62eb9c9bc9599e70fb564a0ccdefb84402017d8964c29dd50  1797738369379-sourceA1.png
bf8e4af32b1188cc9fc88ed010bd71bd11acc4ab6230bd855ee4d3a69acb0cb3  1797738369379-sourceB0.png
1b416f24a919b9ed25f3835a93cac9825b1e8c5014e723d6631af6bec5a7161e  1797738369379-sourceB1.png
f7a832c4283425abbccb692d45e31e0deae6665f8c528b11d00d0c3de179a969  1797738369379-sourceC0.png
5431ab7c668acc9e566d8ddfc3ba5dcc67193ab7356f5b15fe28a67074e185a9  1797738369379-sourceC1.png
13f5191a3bdcfa940d1903183bf64361a13f966e0b0b7ed2a5855aeee35a30a2  1797738369379-study0.png
7331ba6fea76de97e424e0a965091666258b26f3604df6fdcbb96e792b233ebd  1797738369379-study1.png
c8f8ce99c9124f65d77e9305632f40616e2928075a5e3f2f564e34101c969513  recheckb.log
09a25129237bd29825e6d23420bc63bd3e764ef8f7defd2ca5f40aadb9fae127  1797738433118-pre0.png
09a25129237bd29825e6d23420bc63bd3e764ef8f7defd2ca5f40aadb9fae127  1797738433118-pre1.png
c185e9f6594aa69540a8bb50a84e10db4c3404568d2a2d405a50c1d33897e870  1797738433118-removed.png
23d72372898d5dea5562b1eeae880a0b6c589303bff5b6d6f8284ede7a426ce8  1797738433118-room2.png
9d80a0735eaa7e07d03bfa845e0917aa38b539d8ccdb749eabecb65a9813b91c  board7b.log
9e6115a83dcf91f3a83e1c93daac4f3f9f2d4600b63c3a49272077c9b4fe4097  1797738462942-pre0.png
11feabc49ee29e79ff82e96c160bc5ec54ab7a0f355f97bc2efedbfc836c0df4  together.log
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797738549046-pre0.png
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797738549046-pre1.png
36c61e34de0aea63544133f288746f34c7cc6f2b79697b584361870fd30b051c  1797738549046-rectangle-0.png
0b16ae2755bbd15a5178fd51f8b7a9154eb61af773b6e66a24a45b97fb680975  1797738549046-rectangle-1.png
161fb4b9ee21646ecd8139b5bb53ab8e8040ec59188669b9059e754ac36dc851  1797738549046-room0.png
f000cc6ca896a50cb96a0e8d81b9906596c88005bbf0b763baef446a11acdc36  1797738549046-room1.png
580dd8708432b74d34253a43fd61ca02150543d6b4fb741b8d3f40ff8c2bacce  1797738549046-scene-0.png
3033512de3582a8a421b35f6de198081c86da03055e8126b93a3dc0340ea8956  1797738549046-scene-1.png
6feb0276f21c48f84d2a4b0ea2dfbb124b6f9213dfbdb3776fe359b0080512f8  fresh.log
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797738628925-pre0.png
5257a5ab6a711b94deea503afd8d7c055613b3dd838b2b767654d90691f441e3  1797738628925-pre1.png
c0447113f346868ec9cb392ea5ea3c8d245ce9b9cafbe5d5b8e8c3462f6aef34  1797738628925-reopened-0.png
0f27f4ce502b9098fc50cbcd3a60b17963e8533b6954e4ef1105690de28c05f5  1797738628925-reopened-1.png
9459f2627d1d2d147aa30a7b6b7849ef5818cf58e06442627b421f061f5f2e73  1797738628925-room0.png
f000cc6ca896a50cb96a0e8d81b9906596c88005bbf0b763baef446a11acdc36  1797738628925-room1.png
9e7ee650222771e5386f89775c6d810fe827c680e4e73209aac647993898df94  handoff.log
4721299f8c90c45f0f4eb6e7b0cc78f043d3cbbdfbf728a2fecabbf00bd91d4d  freshpresenter.log
```
