# Private retention of current MiniApps evidence

`Scripts/CI/retain-current-miniapps-evidence.py` is a separate transport step for
the dedicated Apple job. It preserves observed files and
their original outcomes; its success does not qualify the application, MiniApps,
the SDK, a physical device, or TestFlight.

The step permits actual Maktabah `workflow_dispatch`, or `push` only on
`codex/otzaria-current-miniapps-native-20261129` for initial workflow discovery.
It pins `.github/workflows/otzaria-current-miniapps-native.yml` and requires the
authenticated event and branch to match the actual workflow reference, matching
`EXPECTED_CHECKOUT_SHA`, `GITHUB_SHA`, committed retainer and workflow bytes,
and an authenticated run observation. The runner must be macOS ARM64. Supply
`GH_TOKEN` from the job's existing GitHub token with `contents: write`. The script
does not print credentials, headers, or signed download locations.

Run it after the original MiniApps collector and owned process cleanup, including
when the native execution failed. The native driver remains responsible for
`prepare`, exact built-product export, original producer restoration, execution,
and collection. Preserve the execution/collection exit status independently of
the retention status. No original native acceptance predicate is replaced.

## Exact selection and transport

The archive includes the complete `build/artifacts` tree and only direct
`.json`, `.log`, and `.txt` diagnostic files in `build/hq-stage2`. It does not
descend into general build caches, DerivedData, SourcePackages, source control,
or credential directories. Unsafe external links, credential filenames and
special filesystem objects fail closed. Relative links contained within the
selected artifact root are preserved. Original files are never deleted.

The archive streams into parts of at most 512 MiB in a separate owned
`build/private-miniapps-native-retention` directory. A unique current-source,
run and attempt draft release is created in `davidpovarsky/Maktabah`, targeting
the actual published checkout commit. Existing drafts or asset names are never
replaced. Every part requires exact server asset identity, size and SHA256, an
independent authenticated byte readback, and a fresh check that the release is
still the same unpublished draft. Only that verified closed temporary part can
then be removed; all original output files remain.

After all parts are durable, the original file inventory and committed execution
inputs are checked again. The final closure index is uploaded last. It records
every original file hash, part identity and readback, the actual source/run/job,
and explicit `native_acceptance_inferred: false`. The separate local
`RETENTION.json` records the final index asset identity only after that index has
also passed authenticated readback. A failure before the final closure stage
leaves no final index. Existing partial drafts remain distinguishable and are
not silently adopted or rewritten; all original local output files remain.

The original `FAILED`, `INFRA_ERROR`, `NOT_RUN`, or passing outcomes remain
byte-identical inside the archived files. A release asset ID is always a private
release asset ID; it is never relabelled as an Actions artifact ID. The workflow
must keep binary and raw native evidence out of public artifact publication.

## Validation scope

The focused controls use real temporary filesystem and Git boundaries with an
explicit in-memory GitHub service double. They exercise split archive roundtrip,
complete file hashes, source mutation, external links, credentials, duplicate
and public releases, server/readback mismatch, retained partial files, immutable
Git identity, final-index ordering, and unchanged failed native outcomes. These
controls do not execute a live upload, Apple app, simulator, or CloudKit service.
The real manual job remains necessary to observe actual private retention.
