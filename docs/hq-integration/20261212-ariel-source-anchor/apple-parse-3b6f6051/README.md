# Apple plist parse of the published source-anchor project

The one recorded parse passed on the exact PBX in source commit 3b6f6051ee515c215afccb0bf22b55b0ead8a8d3. RESULT.json and COMMAND.json retain the actual command, tool identity, timestamps, 30-second limit, input hashes before and after, and seven source-membership checks. The raw output and parsed JSON are retained unchanged. METADATA.json binds every raw file by byte count, SHA-256 and Git blob. The source PBX is already committed and is not duplicated here.

This was a new explicitly authorized standard /usr/bin/plutil -convert json invocation. The historical invocation argv could not be recovered; this record does not claim literal reproduction of it.

Acceptance is limited to Apple plist parsing and registration structure. No compiler, Xcode build, package resolution, simulator, seven-target native qualification, app/UI acceptance or release operation ran. The five inherited duplicate definitions were not changed. Historical source-review receipts remain unchanged.
