# G5 — retry the retained native revision's local history close

Status: source and focused controls prepared; no new native execution yet.

The source on baseline 7972b2499ced3dc80b8339a8dba8ab280a6776a2 retained a failed
RevisionHistory Task forever. Receive's explicit retry-close did not forward retry
intent. A real native drain followed by a failed result-file/linked-completion write
could therefore retain the account owner indefinitely after storage recovered.

The two downstream product files retain exactly the original post-drain writer and
pass explicit retry through Receive, Attempt and History. One observed failed
generation admits at most one successor, shared by concurrent callers. No normal
await retries automatically, and no native invocation, new attempt, new owner,
current source or replacement receipt is acquired. Original immutable file/path
guards and captured SQLite completion/lifetime guards are unchanged.

The new 14-case baseline/candidate gate executes the exact full History and
RevisionFile declarations and exact Attempt drain / Receive close methods with real
owned filesystem permission failures and immutable readback. SDK DTOs, original
invocation/account-close handles, UI container and linked-completion are explicitly
declared boundaries. Their counters are not an SQLite transaction/ACK or a sealed
native receipt. No old G4, ImportHistory or native-revision acceptance suite is run.

The baseline must fail exactly the eight recovery scenarios and pass six controls.
The candidate must pass all fourteen. Controls include ordinary no-retry,
immutable collision, missing witness, retained unverified/conflict results,
uncertainty at the completion boundary, late callbacks and concurrent close retry.
The original linked completion and transactional idempotency source are reviewed
separately without claiming a new SQLite/SDK/device/AppGroup/UI/App acceptance.
