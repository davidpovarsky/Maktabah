# Existing GitHub identity: exact object publication without a Windows checkout

This bridge uses the existing Windows Primary device's authenticated gh CLI and the existing pinned SSH alias development-server. Node keeps the bounded object transport in memory. Google remains the source owner; this process does not create a Windows clone, bare repository, credential copy or alternate account.

## Verified behavior

The existing unsigned commit 1642d47a25b9ea34d6743b71fad3f046654dcbc4 was recreated through POST git/commits with its exact raw-source message, ordered parents, tree, author and committer identities and dates. GitHub returned the same SHA. The original root tree and a blob also round-tripped to the same SHA through the object APIs.

The real 177-object / 950,609-byte source graph from1642 to98b44 was exported on Google and validated through Windows memory over pinned SSH. The final source graph is always pinned by a complete SHA. Its JSONL transport has a trailing SHA256 and object count.

The fresh GitHub-signed 4a431694f6a6725277a815ab90a97cc513d295d2 merge was reconstructed from its original API verification payload and signature, matching the original Git object SHA. No signature is generated or replaced.

PROOF.json records those observations. Publication/import of additional graphs has separate terminal receipts; an active process is not completion.

## Programs

- export_git_objects.py: read-only local Git source export. Recomputes every object SHA, preserves all immediate tree entries/modes and ordered commit parents, retains exact author/committer offset dates and message bytes. Unsupported custom/signed headers fail closed. --exclude can omit independently verified already-published remote ancestry after a fresh-source merge.
- github_object_bridge.js: Windows memory client using gh and pinned SSH. publish defaults to plan verification; writeObjects:true posts exact immutable objects only and reads the final commit/tree back. UTF8 blob contents can be created inside their parent tree requests, reducing API calls while the full expected tree SHA remains mandatory. Binary blobs use the base64 blob API.
- import_git_objects.py: accepts only verified raw objects and writes them to the existing Google Git object database. Checks complete transport and all object hashes before writing. No refs, index or worktree modifications.
- The client import mode reads the bounded current comparison, reconstructs exact signed/unsigned commit objects, and fetches only changed trees/blobs relative to the known base. Unmatched commit serialization, truncated trees, unsupported histories or size bounds fail without inventing identities.

These programs contain no reference-update, merge, force-push or release-upload operations. The existing owner decides the final branch/ref and ordinary integration after fresh-source comparison.

## Memory execution on the authorized Windows device

Use Remote Desktop Commander Primary device716fa3ba-b863-4996-9856-fd5b54653fe5, PowerShell. The source scripts are in this directory on Google.

~~~powershell
$ErrorActionPreference = 'Stop'
$root = '/mnt/development/projects/worktrees/Maktabah-otz-final03-intents-extensions-20261203'
$publication = $root + '/docs/hq-integration/20261203-final03-intents-extensions/publication'
$bridge = ssh -o BatchMode=yes -o ConnectTimeout=10 development-server ("base64 -w0 " + $publication + "/github_object_bridge.js")
if ($LASTEXITCODE -ne 0) { throw 'Pinned source read failed' }
$code = "eval(Buffer.from('" + $bridge.Trim() + "','base64').toString('utf8'))"
$config = @{
  mode = 'publish'
  repository = $root
  exporter = $publication + '/export_git_objects.py'
  base = 'FULL_ALREADY_PUBLISHED_PREFIX_SHA'
  head = 'FULL_REVIEWED_FINAL_CANDIDATE_SHA'
  knownRemoteHeads = @('FULL_FRESH_SHARED_HEAD_SHA')
  writeObjects = $false
} | ConvertTo-Json -Compress
$cfgB64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($config))
node -e $code $cfgB64
~~~

Set writeObjects:true only for the explicitly authorized immutable source graph. Every excluded ancestor is independently checked through the existing gh API before writing. No ref is updated, even after success.

For inverse import, mode is import, importer is the full import_git_objects.py path, base is the known local/published base, head is the fresh remote SHA, and importObjects:true is required to write Git objects. The current authenticated account stays on Windows. The source object importer never invokes an authenticated remote fetch.

## API references

The official GitHub REST [commit](https://docs.github.com/en/rest/git/commits), [tree](https://docs.github.com/en/rest/git/trees) and [blob](https://docs.github.com/en/rest/git/blobs) interfaces define the explicit identity/date, full tree and base64 content fields used here. Source hashes, not normalized display metadata or inferred filenames, decide whether an object was preserved.

## Completed prefix and fresh history receipts

TERMINAL-03c-4a-579.json records the terminal responses for exact 03c publication and original 4a/579 signed-history imports. The unchanged published prefix SHA is ready for subsequent delta publication, excluding independently verified current remote ancestry. No ref was updated. Transient HTTP 502/503/504 immutable-object responses use bounded retries following readback; permission and authentication failures are not retried.
