#!/usr/bin/env python3
"""Prepare the two-file History candidate and exact-source fixture, without execution."""
import difflib
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DB_PATH = "Source/Features/History/Database/HistoryDatabaseManager.swift"
CORE_PATH = "Source/Features/History/ViewModel/Extensions/History+Core.swift"
BASE_COMMIT = "64ce67d7df3d448a235f6d6be78d5f4569b6b389"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def replace_once(text, before, after):
    assert text.count(before) == 1, before
    return text.replace(before, after, 1)


db_before = (ROOT / "baseline/HistoryDatabaseManager.swift").read_text()
assert sha(db_before.encode()) == "baa35dc98dca4f4e9acc3c1762ed09bc5bd556cb62b2e15c6105fcdcd7065cb4"
callsites = json.loads((ROOT / "ORIGINAL-CALL-SITES.json").read_text())
core_record = next(item for item in callsites["files"] if item["path"] == CORE_PATH)
core_before = core_record["content"]
assert sha(core_before.encode()) == "0817a8eaf8eb3a2d48ff587e2454e05745a8c0a8da327cbfc11fa96c60abaf0a"

db_after = replace_once(db_before, '''    func replaceHistoryOrder(_ order: [Int]) throws {
        try exec("DELETE FROM history_order;")
        for (position, bookId) in order.enumerated() {
            try exec("INSERT INTO history_order (position, book_id) VALUES (?, ?);", parameters: [position, bookId])
        }
    }
''', '''    func replaceHistoryOrder(_ order: [Int]) throws {
        guard let database = _db else { return }
        try replaceHistoryOrder(order, database: database)
    }

    private func replaceHistoryOrder(_ order: [Int], database: SQLiteDatabase) throws {
        try database.execute(query: "DELETE FROM history_order;")
        for (position, bookId) in order.enumerated() {
            try database.execute(query: "INSERT INTO history_order (position, book_id) VALUES (?, ?);", parameters: [position, bookId])
        }
    }
''')
db_after = replace_once(db_after, '''    func upsertEntries(_ entries: [ReadingEntry], trackPending: Bool = true) throws {
        guard let database = _db, !entries.isEmpty else { return }
        let pendingStore = SyncPendingStore(database: database)
''', '''    func upsertEntries(_ entries: [ReadingEntry], trackPending: Bool = true) throws {
        guard let database = _db else { return }
        try upsertEntries(entries, trackPending: trackPending, database: database)
    }

    private func upsertEntries(_ entries: [ReadingEntry], trackPending: Bool, database: SQLiteDatabase) throws {
        guard !entries.isEmpty else { return }
        let pendingStore = SyncPendingStore(database: database)
''')
db_after = replace_once(db_after, '''    func deleteEntries(bookIds: [Int], trackPending: Bool = true) throws {
        guard let database = _db, !bookIds.isEmpty else { return }
        let pendingStore = SyncPendingStore(database: database)
''', '''    func deleteEntries(bookIds: [Int], trackPending: Bool = true) throws {
        guard let database = _db else { return }
        try deleteEntries(bookIds: bookIds, trackPending: trackPending, database: database)
    }

    /// A local removal keeps its pending delete and final order on the same
    /// captured connection, even if another store is published during the write.
    func deleteEntries(bookIds: [Int], replacingHistoryOrder order: [Int]) throws {
        guard let database = _db else { return }
        try database.transaction {
            try deleteEntries(bookIds: bookIds, trackPending: true, database: database)
            try replaceHistoryOrder(order, database: database)
        }
    }

    private func deleteEntries(bookIds: [Int], trackPending: Bool, database: SQLiteDatabase) throws {
        guard !bookIds.isEmpty else { return }
        let pendingStore = SyncPendingStore(database: database)
''')
db_after = replace_once(db_after, '''    func saveHistoryOrder(_ order: [Int]) {
        do {
            try transaction {
                try replaceHistoryOrder(order)
''', '''    func saveHistoryOrder(_ order: [Int]) {
        guard let database = _db else { return }
        do {
            try database.transaction {
                try replaceHistoryOrder(order, database: database)
''')
db_after = replace_once(db_after, '''    func saveCloudKitChanges(deletedIds: [Int], upsertedEntries: [ReadingEntry], finalOrder: [Int]) throws {
        try transaction {
            try deleteEntries(bookIds: deletedIds, trackPending: false)
            try upsertEntries(upsertedEntries, trackPending: false)
            try replaceHistoryOrder(finalOrder)
        }
    }

    func saveMigrationChanges(newEntries: [ReadingEntry], finalOrder: [Int]) throws {
        try transaction {
            try upsertEntries(newEntries)
            try replaceHistoryOrder(finalOrder)
        }
    }

    func saveUpsertedEntries(_ entries: [ReadingEntry]) throws {
        try transaction {
            try upsertEntries(entries)
        }
    }
''', '''    func saveCloudKitChanges(deletedIds: [Int], upsertedEntries: [ReadingEntry], finalOrder: [Int]) throws {
        guard let database = _db else { return }
        try database.transaction {
            try deleteEntries(bookIds: deletedIds, trackPending: false, database: database)
            try upsertEntries(upsertedEntries, trackPending: false, database: database)
            try replaceHistoryOrder(finalOrder, database: database)
        }
    }

    func saveMigrationChanges(newEntries: [ReadingEntry], finalOrder: [Int]) throws {
        guard let database = _db else { return }
        try database.transaction {
            try upsertEntries(newEntries, trackPending: true, database: database)
            try replaceHistoryOrder(finalOrder, database: database)
        }
    }

    func saveUpsertedEntries(_ entries: [ReadingEntry]) throws {
        guard let database = _db else { return }
        try database.transaction {
            try upsertEntries(entries, trackPending: true, database: database)
        }
    }
''')

caller_before = '''                try HistoryDatabaseManager.shared.transaction {
                    try HistoryDatabaseManager.shared.deleteEntries(bookIds: deletedIds)
                    try HistoryDatabaseManager.shared.replaceHistoryOrder(order)
                }
'''
caller_after = '''                try HistoryDatabaseManager.shared.deleteEntries(bookIds: deletedIds, replacingHistoryOrder: order)
'''
core_after = replace_once(core_before, caller_before, caller_after)

legacy_marker = "    // MARK: - Migration: UserDefaults → SQLite\n"
assert db_before.split(legacy_marker, 1)[1] == db_after.split(legacy_marker, 1)[1]
# The former CRUD implementations (SQL, pending behavior, chunking, nested
# transaction and error propagation) remain exactly inside the private helpers.
for start, end in [
    ("        let pendingStore = SyncPendingStore(database: database)\n        try database.transaction {\n            try writeEntries", "    /// The caller owns the transaction"),
    ("        let pendingStore = SyncPendingStore(database: database)\n        try database.transaction {\n            for chunk", "    private func entryParams"),
]:
    assert db_before.split(start, 1)[1].split(end, 1)[0] == db_after.split(start, 1)[1].split(end, 1)[0]

records = []
patch = ""
for path, before, after in [(DB_PATH, db_before, db_after), (CORE_PATH, core_before, core_after)]:
    (ROOT / "baseline" / path).parent.mkdir(parents=True, exist_ok=True)
    (ROOT / "baseline" / path).write_text(before)
    (ROOT / "candidate" / path).parent.mkdir(parents=True, exist_ok=True)
    (ROOT / "candidate" / path).write_text(after)
    patch += "".join(difflib.unified_diff(before.splitlines(keepends=True), after.splitlines(keepends=True), fromfile="a/" + path, tofile="b/" + path))
    records.append({"path": path, "baseline_blob": blob(before.encode()), "baseline_sha256": sha(before.encode()), "candidate_blob": blob(after.encode()), "candidate_sha256": sha(after.encode()), "candidate_bytes": len(after.encode())})
(ROOT / "SOURCE.patch").write_text(patch)

# Append the same test-only accessor used by the already executed CRUD9 fixture.
old_fixture_source = (ROOT / "original-crud9-inputs/HistoryDatabaseManager_candidate.swift").read_text()
accessor_marker = "// Test-only same-file accessor; the complete product prefix is byte-exact.\n"
assert old_fixture_source.startswith(db_before)
accessor = accessor_marker + old_fixture_source.split(accessor_marker, 1)[1]
extracted_callers = []
for label, db_source, core_source, selected_caller in [
    ("baseline", db_before, core_before, caller_before),
    ("candidate", db_after, core_after, caller_after),
]:
    assert core_source.count(selected_caller) == 1
    method = ("\n// Test-only adapter: the following DB block is copied byte-for-byte from\n"
              "// handleNonFavoritedHistoryRemoval; UI scheduling is outside this fixture.\n"
              "extension HistoryDatabaseManager {\n"
              "    func fixtureNonFavoriteRemoval(deletedIds: [Int], order: [Int]) throws {\n"
              + selected_caller + "    }\n}\n")
    combined = db_source + "\n" + accessor + method
    dest = ROOT / "inputs" / ("HistoryDatabaseManager_" + label + ".swift")
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(combined)
    extracted_callers.append({"label": label, "core_source_sha256": sha(core_source.encode()), "verbatim_block": selected_caller, "block_sha256": sha(selected_caller.encode()), "input": dest.relative_to(ROOT).as_posix(), "input_sha256": sha(combined.encode()), "product_prefix_byte_exact": True})

manifest = {
    "state": "SOURCE_PREPARED_FOR_REVIEW_APPLE_NOT_RUN",
    "baseline_commit": BASE_COMMIT,
    "product_files": records,
    "source_patch_sha256": sha(patch.encode()),
    "legacy_migration_implementation_byte_exact": True,
    "prior_crud_helper_bodies_byte_exact": True,
    "caller_extraction": extracted_callers,
    "semantics": "Capture one SQLiteDatabase at each composite/order entry; all subordinate writes and pending records use that exact handle. An already started operation may complete atomically on its original database after a replacement is published.",
    "scope_exclusions": ["Legacy migration17 is not replayed", "UI/background scheduling and cloud delivery are not exercised by this component fixture", "No setup/publication or file-lifetime changes", "No Apple compiler/runtime result yet"],
    "apple_parse": "NOT_RUN", "apple_compile": "NOT_RUN", "apple_runtime": "NOT_RUN",
    "mac_allocation": None,
}
(ROOT / "SOURCE-PATCH-PREPARATION.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")

# All nine original functions, shared helpers, assertions and ordered oracles
# precede @main. Only the entry point is replaced to append eight new cases.
original_driver = (ROOT / "original-crud9-Driver.swift").read_bytes()
assert sha(original_driver) == "70039f5cb04df0249eb545889354228445e3d112648e803e5cea594bb4134296"
original_prefix = original_driver.split(b"@main\n", 1)[0]
assert sha(original_prefix) == "fe8429c20fbf85b1d31fcf6af3a9d5b538eb0b61103f9bbb25e5d37c46546b47"
new_cases = (ROOT / "new_cases.swift").read_bytes()
assert new_cases.count(b'        run("') == 8
driver = original_prefix + new_cases
(ROOT / "Driver.swift").write_bytes(driver)
unchanged_inputs = []
for name in ["SQLiteDatabase.swift", "SyncPendingStore.swift", "ReadingEntry.swift", "Array+Chunked.swift", "FixturePorts.swift"]:
    value = (ROOT / "original-crud9-inputs" / name).read_bytes()
    (ROOT / "inputs" / name).write_bytes(value)
    unchanged_inputs.append({"name": name, "sha256": sha(value), "bytes": len(value), "same_as_executed_crud9": True})
fixture_manifest = {
    "state": "FIXTURE_PREPARED_FOR_SOURCE_REVIEW_APPLE_NOT_RUN",
    "baseline_commit": BASE_COMMIT,
    "original_crud9_driver_sha256": sha(original_driver),
    "retained_original_prefix_sha256": sha(original_prefix),
    "retained_original_prefix_bytes": len(original_prefix),
    "original_9_cases_39_assertions_byte_exact": True,
    "new_order_composite_cases": 8,
    "designed_new_assertions": 43,
    "designed_total_cases": 17,
    "designed_total_assertions": 82,
    "counts_are_planned_not_results": True,
    "new_cases": [
        {"name": "order_direct_replacement", "assertions": 5},
        {"name": "save_order_replacement", "assertions": 5},
        {"name": "outer_order_rollback_after_replacement", "assertions": 6},
        {"name": "cloudkit_composite_replacement", "assertions": 5},
        {"name": "migration_composite_replacement", "assertions": 5},
        {"name": "cloudkit_composite_order_failure", "assertions": 6},
        {"name": "migration_composite_order_failure", "assertions": 6},
        {"name": "nonfavorite_removal_original_caller", "assertions": 5},
    ],
    "driver_sha256": sha(driver), "driver_bytes": len(driver),
    "new_cases_sha256": sha(new_cases),
    "retained_crud9_inputs": unchanged_inputs,
    "reentrant_boundary": "Actual sqlite3_update_hook on original INSERT/DELETE calls setupDatabaseThrowing for a different file, then seeds the replacement through actual APIs. Both files independently reopen; the callback does not mutate or close the original handle.",
    "negative_oracle": "An original history_order BEFORE INSERT trigger raises SQLITE_ABORT; earlier rows, pending and order must roll back in the original file, while the replacement marker90 remains unchanged.",
    "caller_case": "Exact original/candidate DB block from History+Core.handleNonFavoritedHistoryRemoval, including original pending delete behavior; UI scheduling is outside component scope.",
    "source_patch_sha256": manifest["source_patch_sha256"],
    "legacy_migration17_replayed": False,
    "apple_parse": "NOT_RUN", "apple_compile": "NOT_RUN", "apple_runtime": "NOT_RUN", "mac_allocation": None,
}
(ROOT / "FIXTURE-PREPARATION.json").write_text(json.dumps(fixture_manifest, ensure_ascii=False, indent=2) + "\n")
print(json.dumps({"source_patch_sha256": manifest["source_patch_sha256"], "products": records, "runtime": "NOT_RUN"}, indent=2))
