# Private Debug mirror completion

The single Maktabah draft **465371587** now holds all **11 exact original
assets**, including the unmodified Debug packet, genuine source/runtime
qualification, auxiliary FINAL and complete 492,777,389-byte framework ZIP.
Every uploaded asset was independently read back through authenticated GitHub
transport and matched its original byte count and SHA256. Anonymous access to
the draft returned **404**. No original source asset or producer was replaced.

| Item | Exact identity |
| --- | --- |
| Mirror repository | `davidpovarsky/Maktabah` |
| Draft ID | `465371587` |
| Tag | `otzaria-sdk-debug-job-38d217775b3e-run46588607805` |
| Transport target commit | `1f7d95ee3137284dadfcae9976417673739445e9` |
| Original SDK source | `38d217775b3ef8ec82d76ac82699db339708c265` |
| Original whole workflow | `46588607805`, completed **failure** |
| Original successful Debug job | `142440544804` |
| Framework mirror asset | `819048183`, 492,777,389 bytes |
| Framework SHA256 | `cfef3d006bf1fa2ccd8a0fd90ca5dc97e1b9460dd82617566480695ad7d4e32d` |
| Closure asset | `819053108`, `DEBUG_MIRROR_CLOSURE.json`, 17,902 bytes |
| Closure SHA256 | `c9ed7db8faa77e4e2d60c22e9b5d4cc5987c06e14b7f2aa9453478ae98ca145c` |
| Private audit asset | `819070961`, `DEBUG_CONSUMER_TRANSPORT_AUDIT.zip`, 1,473,667 bytes |
| Audit SHA256 | `904888b25891919c73a31ef7c509cb09e5305f7141f78e180c600a860ae20374` |

The transport target commit identifies the private mirror. It is separate from
the final application source binding; the mirror closure explicitly records
`PENDING_FINAL_PRODUCT_FREEZE` for that later preparation step. The consumer
still requires the actual reviewed final product manifest and original gate.

## Preserved failure and exact recovery

The unchanged original publisher created the draft at `2026-12-01T20:10:59Z`,
then its immediate release-list uniqueness check failed. No asset had been
uploaded. A subsequent authenticated read observed exactly one matching draft,
the correct target, private/unpublished state and zero assets. The continuation
rechecked that identity and uniqueness, then reused the same draft through the
original `Publisher`; it did not call `create_draft` again. Completion was
recorded at `2026-12-01T20:15:50Z`.

The initial failed job remains failed. Its exact log and the unique-draft
recovery observation are retained in the private audit bundle. The subsequent
successful continuation is a separate receipt. The original publisher,
original full-three mirror and original full-three preparer were not modified.

## Exact source and mirror directories

The authenticated Windows source handoff, including the actual original ZIP:

```text
C:\Users\DAVID\Code\otz-pro03-debug38d-intake-20261201\debug-source-handoff
```

The complete private mirror metadata and retained exact Clang/lock members:

```text
C:\Users\DAVID\Code\otz-pro03-debug38d-intake-20261201\debug-private-mirror
```

All 42 metadata/audit files were transferred to Google and independently
verified against the exact bundle manifest at:

```text
/mnt/development/projects/evidence/otz-pro03-debug-sdk-20261201/completed-private-mirror
```

Its `debug-source-handoff` directory also references a regular hard link to the
already verified original framework ZIP on the same filesystem. No duplicate
SDK graph was initialized and no source bytes were changed. The Google
retention receipt SHA256 is
`64291c85afa812bc70a596a8cf186214afcaf2756ad42e3a3e1c8fef1fefea0a`.

The committed companion JSON files preserve the exact closure, source handoff
and final mirror observation. A byte-preserving gzip retains the independent
49-input Git-object source review, including its original Windows CRLF bytes.
The audit bundle contains the full 42-file metadata closure, including the
original raw/ZIP checks and authenticated producer observation. Binaries stay
in the private original and mirror drafts.

## Next exact application preparation

Run the new preparer **from the parent integrator's clean, committed frozen
checkout**, using its exact final manifest digest. The parent owns and verifies
that checkout and source gate. The invocation uses these fixed input paths and
closure digest:

```text
python Scripts/CI/SDKPrivateMirror/prepare_debug_job_admission.py
  --root <exact-committed-frozen-checkout>
  --source-handoff C:\Users\DAVID\Code\otz-pro03-debug38d-intake-20261201\debug-source-handoff
  --mirror C:\Users\DAVID\Code\otz-pro03-debug38d-intake-20261201\debug-private-mirror
  --mirror-closure-sha256 c9ed7db8faa77e4e2d60c22e9b5d4cc5987c06e14b7f2aa9453478ae98ca145c
  --final-manifest-sha256 <parent-reviewed-final-manifest-sha256>
  --output <new-owned-build-directory>
```

The placeholders must identify the actually reviewed checkout, manifest and
fresh output directory; they are not alternate admission modes. The tool
refuses a dirty checkout, changed source/NOTICE, failed original source gate,
changed source assets, changed private mirror or missing genuine qualification.

The generated input and retained producer observation must be reviewed and
committed before the original native consumer selects them. Original Apple
signature/toolchain/binary/module/Clang/source/privacy/native/UI predicates
remain mandatory. This mirror grants **no binary SDK admission, native
application acceptance, Release/device qualification, archive or TestFlight
credit**. No Mac job or build number was allocated by this worker.
