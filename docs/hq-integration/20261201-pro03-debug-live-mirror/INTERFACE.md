# Exact Debug mirror: fresh authenticated metadata transport

## Scope and ownership

This change is based on `78cd0ade81bafd5c014d14b97615942dc441c23f`.
It preserves the accepted product source
`2593318783a129a209feeb1b3acf718a7df90dbf` and the generated admission input
SHA256 `08f6aef8ae1af23c486b9992b3cd6a4aa65404a9d4ff15d9cb9c022e0a137fae`.
The original producer observation remains the exact 861,468-byte CRLF file,
SHA256 `bcffb356b5d0ff79e9d387ee3f116031cb2816102fa0c82a3dd8a8457eb6370d`.
Original preparation and its initial failure are retained in the parent
carrier; this change does not repeat preparation or relabel its result.

OTZ-PRO-03 SDK owns only these new transport/control files and the explicit
branch inside `original_editor_hosted_admission.current_mirror`. The separate
MiniApps worker owns the Debug native orchestration. OTZ-PRO-01 retains the
original all-variant SDK producer; its no-overlap ACK is Asana story
`1221074349141664` on execution task `1221074135293128`. The OTZ root owns
integration; Unified Documents owns final combined publication.

There has been **no actual Mac/Windows relay, native build, signature or upload**
under this new adapter. The tests use explicitly synthetic responses. Source
review, a common published and staged execution carrier, and actual fresh relay
evidence remain necessary before using it for original admission.

## Selection and unchanged contracts

With `OTZARIA_DEBUG_MIRROR_TRANSPORT` absent, the original function still calls:

```text
gh api repos/<original configured repository>/releases/<original configured release>
gh api repos/<original configured repository>/releases/<original configured release>/assets?per_page=100 --paginate --slurp
```

Both retain the original 90-second timeout. The existing
`validate_mirror_metadata` and original current-private-mirror receipt writer
are unchanged. All source, ownership, package, binary, toolchain, resource,
signature and native gates remain separate and unchanged.

Only the exact explicit value below selects the new adapter:

```text
OTZARIA_DEBUG_MIRROR_TRANSPORT=sentinel-fresh-get-v1
```

Empty or unknown values refuse. The selected route requires the already
reviewed `successful_debug_job_scope` for original SDK
`38d217775b3ef8ec82d76ac82699db339708c265`, workflow run `46588607805`
attempt 1, and successful Debug Simulator job `142440544804`. Actual workflow
conclusion remains `failure`. Unmarked inputs, full-three scope, Release,
device, signing and archive inputs cannot use this selector.

The only two allowed metadata operations are:

```text
gh api repos/davidpovarsky/Maktabah/releases/465371587
gh api repos/davidpovarsky/Maktabah/releases/465371587/assets?per_page=100 --paginate --slurp
```

Each operation may issue the original pagination GETs. No command, endpoint,
repository, method or timeout can be supplied by a request. The known mirror
must remain the exact private unpublished draft. This adapter does not
download assets; all original SDK byte restoration checks still apply.

## Fresh request and immutable consumer binding

Every call creates a new cryptographic 32-byte nonce and a new directory:

```text
<original admission evidence>/live-mirror/<nonce>/REQUEST.json
```

The directory must be within this consumer checkout's `build` tree, without
linked ancestors or traversal. The request binds the exact consumer HEAD and
the byte counts and SHA256 values of six committed inputs:

1. `Scripts/CI/original_editor_debug_live_mirror.py`
2. `Scripts/CI/original_editor_hosted_admission.py`
3. `Scripts/CI/original_editor_debug_job_admission.py`
4. `Scripts/CI/original_editor_current_hosted_ownership.py`
5. `Scripts/CI/current-hosted-sdk-ownership-review-38d21777.json`
6. `Scripts/CI/original-editor-hosted-debug-job-38d21777.inputs.json`

Physical bytes must equal `git show HEAD:<path>`. The executing helper bytes
must equal the helper at that checkout. The actual configuration object must
equal the committed admission JSON. The controller must stage the same exact
execution carrier on Windows and Mac before invoking the route.

The consumer checks those bindings before requesting and again before
consumption. It intentionally does not require the entire Mac checkout to be
clean after CocoaPods: the original generated-project and current-app-source
validators retain their ownership of legitimate generated changes. The
Windows GET-only worker requires a clean exact consumer checkout before and
after both operations.

The request has a fixed 600-second UTC window. The active consumer additionally
uses a local monotonic deadline. No clock-skew exception is inferred; a host
clock discrepancy that violates ordering is an actual failure to diagnose.
The waiting original process is dispatched in the background, leaving chat
and the authorized controller responsive.

## Authorized controller protocol

The trust boundary is the existing authenticated Sentinel controller. The
controller must retain **actual, unmodified structured fields** returned by
the tool. A JSON document fabricated from a remembered job or a fixture is
not an authenticated transport. No credentials are transferred to the Mac.

1. Start the authorized original Debug admission process on the reviewed Mac
   execution carrier, with the explicit selector set for that invocation.
   Its output identifies the exact new request path, nonce, hash and deadline.
   Read those request bytes through the existing authorized Mac transport.
2. On Windows `host_7ec8382e82747448`, link
   `link_6aefae9b293081918ad9ab56a057a2e4`, use genuine Sentinel `script_run`,
   `background=true`, for the same published clean execution carrier. Invoke
   the unchanged committed helper with the existing Python interpreter:

   ```text
   C:\ProgramData\SentinelX\.venv\Scripts\python.exe -B <windows checkout>\Scripts\CI\original_editor_debug_live_mirror.py worker --root <windows checkout> --request-base64 <base64 of exact REQUEST.json bytes>
   ```

   Use an argument array, never shell interpolation. A thin transport wrapper
   must forward the child's actual stdout/stderr and exit with its actual
   return code. The helper uses the existing authenticated `gh` account,
   executes only the two fixed GET operations, and retains raw response bytes
   and actual timestamps under
   `build/debug-live-mirror-worker/<nonce>`. It does not print credentials or
   environment variables. Each `gh` operation has a 90-second bound; a
   240-second background Sentinel job is sufficient for the finite worker.
3. Retain the real `script_run` launch response. Once that exact job has
   completed, obtain its real `notifications_get` response. Transfer their
   complete structured fields into the same owned Mac request directory as
   `LAUNCH_REPLY.json` and `TERMINAL_NOTIFICATION.json`. Preserve actual values
   and encode them as UTF-8 JSON. Do not infer terminal status from a wrapper's
   successful transport call or from a previous observation.
4. Invoke the committed helper on the Mac:

   ```text
   <original approved Mac Python> -B Scripts/CI/original_editor_debug_live_mirror.py record --root <mac checkout> --request <exact REQUEST.json path>
   ```

   The helper binds the request again, validates the actual replies, hashes
   the retained raw JSON files, and atomically publishes `TERMINAL.json`.
   A failed or unknown outcome writes `UNKNOWN.json`, preserves the actual
   replies, and refuses the request. No terminal file is published as success.
5. The waiting consumer independently validates the terminal fields, both raw
   custody files, their hashes, both bounded GH bodies and source bindings.
   It atomically publishes `CONSUMED.json` once, then passes the original
   release and asset pages to the unchanged metadata validator.

All new records use exclusive atomic publication without overwriting prior
records. Nonce directories, raw replies, failure receipts and consumed records
are retained. A timeout, refusal or consumption ends that nonce; a subsequent
authorized read needs a genuinely new consumer request and new worker job.

## Required terminal and response facts

The launch must be the actual `running` Sentinel `script_run` response for
the fixed Windows host and a real job identifier. The notification must refer
to the same job, host, tool, source and job-result type. It must report
`status=succeeded`, integer `exit_code=0`, no error, and
`output_truncated=false` explicitly. Missing, null or true truncation flags
refuse. Any explicit tool-level truncation metadata must also be demonstrably
false.

The observed original producer timeout form remains refused:

```json
{"status":"timeout","exit_code":-1,"tool":"script_run","output_truncated":false}
```

The actual job creation/start/finish, worker start/finish and both GET
start/finish timestamps must be ordered within the new request and terminal
window. The returned nonce, request hash and complete consumer binding must
match exactly. Both GH operations must have integer return code zero and
empty stderr. Raw response length and SHA256 must match the transported
bounded compressed bytes. Truncated/concatenated compressed streams, oversized
bodies, duplicate JSON keys, non-finite JSON, missing pages and changed
pagination are refused.

The helper limits each raw body to 1 MiB and its complete Sentinel output to
60,000 bytes, below the observed tool response cap. The response contains only
metadata. It never substitutes a previous mirror observation. The unchanged
common validator still requires the exact draft identity and every configured
asset ID, name, size, digest and uploaded state, including duplicate refusal.

## Evidence and acceptance limits

`CONSUMED.json` means `FRESH_AUTHENTICATED_RESPONSES_ONLY`. It explicitly keeps
SDK admission, application native acceptance and release acceptance false.
The common mirror metadata receipt and original restoration/admission gates
must independently complete. No physical device, UI test, signature, archive,
TestFlight or full-three SDK acceptance follows from this transport.

Focused controls cover the original default path, selected path, byte-bound
temporary Git repositories, exact two-operation worker execution with fixture
GH responses, atomic consumption, failed and timed-out workers, stale/unknown
terminal states, altered source/control/admission/nonce, raw custody tampering,
wrong endpoints/pagination, compression bounds and variant refusal. The
baseline-red dispatch control failed before the explicit hook was applied.
Control logs and a digest manifest are retained alongside this interface.
