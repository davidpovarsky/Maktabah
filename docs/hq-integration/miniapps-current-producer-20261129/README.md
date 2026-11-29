# Current MiniApps producer intake

The existing original standalone MiniApps product was built from Hanlin source
`9565a9e4775901a4cee6f0402d7fd2978fab6612`. The current Maktabah consumer uses
`9bcdecfc829d446a773a78b249e894e204b1bcaa`. These identities remain distinct.
The existing committed source-equivalence review covers the exact shared bridge
and the explicitly reviewed native picker row content shape. It does not assert
that both complete applications have identical source.

## Observed original product

The unchanged original `miniapps-local-producer.py` validator passed on the Mac
at consumer-controls source `beee9af23a5b1b12ed0a91cdca6b8118ff506a22`:

- All 7,693 declared producer source files match the exact reconstructed prepared
  tree `b3260a080d700cbc16631baf647e4918fff4d418`.
- The four reviewed modifications affect only retained generated documentation
  and source-audit outputs. Their historical `sourceCommit` label is preserved;
  it is not substituted for the actual producer source proof.
- The original successful Apple build receipt, build log and preparation diff
  match their original manifest hashes.
- The original ZIP is 281,861,728 bytes with SHA256
  `15bbc7ded911655dda536ac2ac56a695400f54b4773ad17fa1d17c6ef67ff3de`.
- A separate streaming readback matched all 6,825 original built-app inventory
  entries: 5,722 regular files and 1,103 directories. It expanded no product.

The manifest's original native outcome remains `INFRA_ERROR`. A separate
historical follow-up xcresult was reread and its original selector validator
confirmed 15 passed, zero failed and zero skipped tests. Those historical tests
are not the three current Maktabah acceptance cases. The old xctestrun and
DerivedData expansion are no longer present; no fresh native execution is
claimed by this readback.

The exact app Info.plist declares `MinimumOSVersion=27.0`, SDK
`iphonesimulator27.0`, SDK build `24A430`, and Xcode build `27A266a`. Its original
main executable and debug dylib declare iOS Simulator platform 7, minimum 27.0
and SDK 27.0. The original manifest's `sdk: 27.2` field is preserved separately;
it does not replace the observed binary provenance. Actual current-runtime
compatibility is still determined by the original native journeys.

## Private transport

The existing input bytes are retained in unpublished Maktabah draft release
`462373913`, tag `otzaria-miniapps-private-inputs-9565-20261129`. Maktabah is a
public repository; this release and its assets remain private because the
release is a draft. Authenticated complete downloads of all five inputs matched
their original bytes. Unauthenticated release and asset requests returned 404.
The release was rechecked as draft after upload. It must remain unpublished.

The immutable transport manifest is asset `808502755`, 5,283 bytes, SHA256
`5ab552f63603babf80d013743144a62b60e7f8c36be8cbf77ce5fae830e7d7e3`.
`PRIVATE_MIRROR_OBSERVATION.json` is an explicitly normalized observation of that
asset; download the original asset to validate its exact CRLF bytes and digest.

The download-only adapter validates the exact committed input, current private
draft and each immutable asset ID, filename, size and digest. It writes only to
`/Users/runner/otzaria-miniapps-local-origin-9565` on the genuine hosted Apple
consumer. It neither extracts an app nor replaces the original source,
archive, file-inventory, executable or code-signing validators.

## Integration

For the existing hosted current-app native workflow, select:

```text
OTZARIA_MINIAPPS_PRODUCER_INPUTS=Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-hosted.inputs.json
```

Also select the actual final hosted Debug SDK through
`ORIGINAL_EDITOR_HOSTED_ADMISSION`, with its committed source-bound input.
Run `python3 Scripts/CI/restore-miniapps-private-producer.py` before the normal
MiniApps producer restoration. `HEAD`, `EXPECTED_CHECKOUT_SHA`, and `GITHUB_SHA`
must identify the real current app checkout.

Keep the original `miniTest10` profile embedded during the single actual app and
UI-target build. The original MiniApps driver then restores the standalone app,
checks all 6,825 extracted members and runs `codesign --verify --deep --strict`.
Its original three selectors cover text return and durable relaunch, native-file
round trip and cold replay, and the iPhone Hebrew/RTL picker with persisted
preferences. Their original SQLite, callback, loaded-image and visual assertions
are unchanged. All three remain `NOT_RUN` for the final current app source.

The original local-Mac input remains separately selectable. The historical 86a6
input, manifest, tests and all original validation modules are unchanged.

## Evidence scope

`EXPORT_VALIDATION.json`, `ARCHIVE_MEMBER_READBACK.json`, and
`HISTORICAL_FOLLOWUP_READBACK.json` retain the actual bounded observations.
`APPLE_PLATFORM_OBSERVATION.json` records the immutable ZIP's plist and thin
Mach-O headers. Portable routing and transport counterexamples establish only
the new control behavior; they confer no Apple build, native UI, physical
signing, CloudKit or TestFlight acceptance.
