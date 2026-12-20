# Private iTorah Meetings acceptance

The last verified remote integration commit is 1bba1bb8b249d6e73f582c603c8860c31eea5af9 on integration/meetings-pnm-20261220, descended from a4e8bb8396. This is a private namespace fixture. Public release, production identity, physical devices, external TURN and production readiness remain unverified.

## Exact inputs

* Plug-N-Meet client 2.5.6, commit 3f56d49936eebe2a49605878000cdb480c028f96, MIT. The original archive SHA256 was 4f3936a54beaff7f5e4390c63a97d55cba7d18b53f6bcc62da0cbf34ffd722bb. Original TSX, CSS and HTML remain unchanged.
* Server 2.5.7 f84dd8b0144c64543ed0735daf19b6b6ec10c9a8, protocol 1.6.3, LiveKit server 1.13.11. The client lock is checked before applying the separate security overlay. Overlay lock SHA256 ccf98176f9dad7a14a77fc83603f97c5098ef50869c06801540f22c65901ba39. Production dependency audit found one low KaTeX advisory, GHSA-238p-pmpm-9mq7, and zero moderate, high and critical advisories. Full transitive asset and distribution license review remains open.
* PNM client integration 78ea8eeff9, private slot meet-b-20261220/revoke/dist. Index SHA256 44d1da4fe8e0650f71a3e73981d47ef104cc1ca854acf7fbae5f6843ca16b3eb. TypeScript, oxlint, Vite and six transport tests passed.
* Next.js 15.5.29 integration b130beb503, private slot meet-pnm-build6-dec20. The integration increment since this build affects only the separate PNM transport. Pristine baseline LiveKit Meet 489508e43b4a8fb6bce1137b48cd029e20d940b8. Build Koxx0xRN9lKBDNn07BmFd completed with exit 0. build6.log SHA256 29a6581ca537b50756148ab104893d8261d8344c1b644be10777640270a2a209. Next start raised a standalone-mode warning. Use the tested asset paths if migrating to standalone serving.

## Private activation and results

At 03:01:45 UTC nginx reloaded in run-2603172 after the isolated configuration check. The PNM index matched over HTTPS, and /study resolved page-eb31797ae51dd978.js on the private TLS gateway and directly on loopback 4326.

Chromium 160.0.8195.19 with fake devices and an already admitted synthetic QA host verified disabled submission before rights consent, file upload after consent, one canonical message with the expected source and attachment at revision 66, local switch to B and original PNM attachment click reopening the exact text file. The sample observed zero external HTTP(S) or WebSocket origins. A separate GET after browser exit verified exact bytes and SHA256 against the source anchor. Anonymous file access returned 401. This does not certify retention after room end.

Evidence in meet-pnm-private-dec20:

* outbound1.log SHA256 b3f7400af4d4f8a6ba6f048704d9e8864c982618abd70a2c5ab74d931fecfa2f.
* 1797735709437-outbound-file.png SHA256 1bf98ad08c90633f0b97c861425652021ca1dea76e698bbb980567c2cfa0e9c7.

Original PNM generic file input was still present. The consent result covers the reader upload and explicit source-card action only. A separate generic-upload guard requires independent acceptance before deployment.

The retained rollback pair uses nginx-before-chat6.conf with the earlier chat-source/dist and Next 4325 inside the same still-running namespace only. Do not reuse stale run sockets. The automatic launcher references build4 and requires selection of the intended matching Next, broker and PNM client build before a new run. Verify owner, active processes, port binding, private TLS and current filesystem before use. Preserve credentials, local databases, test evidence and old builds.
