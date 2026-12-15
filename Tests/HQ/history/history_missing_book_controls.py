#!/usr/bin/env python3
"""Bounded original History+Core controls; no live database, CloudKit or UI.

Eight complete original production sources are compiled, including the complete
History+Core extension and its original ReadingEntry/BooksData/locator models.
The original receiver's relevant property declarations and its inherited
MainActor isolation are retained in an explicit receiver. Database/catalog,
upload and UI ports record requests in memory. Never-called removal/qualified
ports fail fast. The original normalizer's one missing member is extracted
verbatim. A catalog observation budget terminates only a declared child fixture
after eight rejected lookups; that exit is not a product crash or a completed
retry scenario. No application, persistence, network or mounted-UI acceptance.
"""

import argparse
import hashlib
import json
import os
import pathlib
import platform
import signal
import subprocess
import time

PRODUCT = "Source/Features/History/ViewModel/Extensions/History+Core.swift"
MODEL = "Source/Features/History/ViewModel/HistoryViewModel.swift"
BASE = "Source/Core/ViewModels/Base/ViewModelBase.swift"
CLEANING = "Source/Core/TextProcessing/String+TextCleaning.swift"
SOURCES = [
    PRODUCT,
    "Source/Features/History/Models/ReadingEntry.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
    "Source/Core/Configuration/AppLogger.swift",
]
INPUTS = [*SOURCES, MODEL, BASE, CLEANING]
DECLARATIONS = [
    "    var entriesByBookId: [Int: ReadingEntry] = [:]",
    "    var historyOrder: [Int] = []",
    "    var favoriteBooks: [BooksData] = []",
    "    let maxHistoryCount = 50",
    "    var pendingCloudKitDeletes: Set<String> = []",
]
MODES = [
    "missing_empty", "missing_neighbor", "missing_then_retry", "valid_first",
    "valid_order_cap", "existing_changed", "existing_unchanged", "existing_nil_ckid",
]

PORTS = r'''import Foundation

// Test-only receiver. No production HistoryViewModel initializer executes.
// Actor isolation is inherited from the original ViewModelBase in production.
@MainActor final class HistoryViewModel {
@DECLARATIONS@
    var loadRequests = 0
    var notificationRequests = 0
    func loadBooksData() {
        loadRequests += 1
        RecordedPorts.shared.events.append("load")
    }
    func notifyHistoryChanged() {
        notificationRequests += 1
        RecordedPorts.shared.events.append("notify")
    }
    func triggerDeleteDebounce() { fatalError("Unused deletion boundary") }
    func saveClearedHistoryInDatabase(order: [Int], deletedIds: [Int],
                                     upserted: [ReadingEntry], ckIdsToDelete: [String]) {
        fatalError("Unused clear-history boundary")
    }
}

// These record synchronous requests made by the original extension, not
// completion of the production asynchronous database or CloudKit operations.
final class RecordedPorts: @unchecked Sendable {
    static let shared = RecordedPorts()
    var events: [String] = []
    var upserts: [ReadingEntry] = []
    var orders: [[Int]] = []
    var uploads: [[ReadingEntry]] = []
    var trackPending: [Bool] = []
}

@MainActor final class DatabaseManager {
    static let shared = DatabaseManager()
    var available: Set<Int> = []
    var lookups: [Int] = []
    var responses: [Bool] = []
    var onBudget: (() -> Never)?
    let rejectedLookupBudget = 8
    func bookExists(id: Int) -> Bool {
        let exists = available.contains(id)
        lookups.append(id)
        responses.append(exists)
        if !exists, lookups.count >= rejectedLookupBudget {
            guard let onBudget else { fatalError("Unexpected catalog budget") }
            onBudget()
        }
        return exists
    }
}

final class HistoryDatabaseManager: @unchecked Sendable {
    static let shared = HistoryDatabaseManager()
    func upsertEntryAsync(_ entry: ReadingEntry) {
        RecordedPorts.shared.upserts.append(entry)
        RecordedPorts.shared.events.append("upsert")
    }
    func saveHistoryOrder(_ order: [Int]) {
        RecordedPorts.shared.orders.append(order)
        RecordedPorts.shared.events.append("order")
    }
    func saveCloudKitChanges(deletedIds: [Int], upsertedEntries: [ReadingEntry],
                             finalOrder: [Int]) throws { fatalError("Unused removal boundary") }
    func transaction(_ body: () throws -> Void) throws { fatalError("Unused transaction boundary") }
    func deleteEntries(bookIds: [Int]) throws { fatalError("Unused delete boundary") }
    func replaceHistoryOrder(_ order: [Int]) throws { fatalError("Unused order-replace boundary") }
}

final class CloudKitSyncManager: @unchecked Sendable {
    static let shared = CloudKitSyncManager()
    func uploadHistory(entries: [ReadingEntry], trackPending: Bool) {
        RecordedPorts.shared.uploads.append(entries)
        RecordedPorts.shared.trackPending.append(trackPending)
        RecordedPorts.shared.events.append("upload")
    }
}

actor QualifiedLocatorStore {
    static let shared = QualifiedLocatorStore()
    struct HistoryEntry: Sendable { let locator: TextLocator; let isFavorite: Bool }
    func entries() -> [HistoryEntry] { fatalError("Unused qualified-store boundary") }
    func toggleFavorite(_ locator: TextLocator, title: String) async throws {
        fatalError("Unused qualified-store boundary")
    }
    func setFavorite(_ value: Bool, locator: TextLocator, title: String) throws {
        fatalError("Unused qualified-store boundary")
    }
    func removeHistory(_ locator: TextLocator) throws {
        fatalError("Unused qualified-store boundary")
    }
}
'''

DRIVER = r'''import Foundation
import Darwin

struct Check: Codable {
    let name: String
    let passed: Bool
    let detail: String
}
struct Evidence: Codable {
    let mode: String
    let checks: [Check]
    let observations: [String: String]
    let lookupIDs: [Int]
    let lookupResponses: [Bool]
    let requestEvents: [String]
    let terminal: String
    let unexecuted: [String]
}

@main @MainActor struct HistoryMissingBookControls {
    static var checks: [Check] = []
    static var observations: [String: String] = [:]
    static var mode: String { CommandLine.arguments[1] }
    static let target = 71001
    static let content = 81001
    static let old = Date(timeIntervalSince1970: 1_000)
    static var db: DatabaseManager { .shared }
    static var ports: RecordedPorts { .shared }

    static func check(_ name: String, _ passed: Bool, _ detail: String = "") {
        checks.append(.init(name: name, passed: passed, detail: detail))
    }
    static func finish(_ terminal: String = "returned", unexecuted: [String] = [],
                       receiverExit: Int32? = nil) -> Never {
        let result = Evidence(mode: mode, checks: checks, observations: observations,
                              lookupIDs: db.lookups, lookupResponses: db.responses,
                              requestEvents: ports.events, terminal: terminal,
                              unexecuted: unexecuted)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[2]),
                                            options: .atomic)
        } catch {
            FileHandle.standardError.write(Data("fixture evidence write failed: \(error)\n".utf8))
            exit(2)
        }
        exit(receiverExit ?? (checks.allSatisfy(\.passed) ? 0 : 1))
    }

    static func unchangedRefusal(_ vm: HistoryViewModel, entries: [Int: ReadingEntry],
                                order: [Int], returned: Bool) {
        check("missing-call-returns", returned, "observed receiver return=\(returned)")
        check("one-catalog-lookup", db.lookups == [target], "actual=\(db.lookups)")
        check("all-catalog-responses-false", !db.responses.isEmpty && db.responses.allSatisfy { !$0 })
        check("entries-preserved", vm.entriesByBookId == entries)
        check("order-preserved", vm.historyOrder == order)
        check("no-upsert-request", ports.upserts.isEmpty)
        check("no-order-save-request", ports.orders.isEmpty)
        check("no-cloudkit-request", ports.uploads.isEmpty && ports.trackPending.isEmpty)
        check("no-ui-reload-request", vm.loadRequests == 0)
        check("no-notification-request", vm.notificationRequests == 0)
        check("no-request-events", ports.events.isEmpty)
    }

    static func successfulFirst(_ vm: HistoryViewModel, previousOrder: [Int],
                                start: Date, prefix: String) {
        let entry = vm.entriesByBookId[target]
        let expectedOrder = Array(([target] + previousOrder.filter { $0 != target }).prefix(50))
        check(prefix + "entry-created", entry != nil)
        check(prefix + "content-set", entry?.lastContentId == content)
        check(prefix + "position-date-set", entry?.positionUpdatedAt != nil)
        check(prefix + "position-and-updated-match", entry?.positionUpdatedAt == entry?.updatedAt)
        check(prefix + "opened-date-set", entry?.lastOpenedAt != nil)
        check(prefix + "dates-within-call", entry.map {
            $0.updatedAt >= start && $0.updatedAt <= Date() && ($0.lastOpenedAt ?? .distantPast) >= start
        } ?? false)
        check(prefix + "cloud-record-id", entry?.ckRecordId == String(target))
        check(prefix + "default-not-favorite", entry?.isFavorite == false && entry?.favoritedAt == nil)
        check(prefix + "original-history-order", vm.historyOrder == expectedOrder)
        check(prefix + "one-order-save", ports.orders == [expectedOrder])
        check(prefix + "two-original-upserts", ports.upserts.count == 2)
        check(prefix + "first-write-before-position", ports.upserts.first?.lastContentId == nil
              && ports.upserts.first?.positionUpdatedAt == nil)
        check(prefix + "last-write-is-final-entry", ports.upserts.last == entry)
        check(prefix + "two-original-uploads", ports.uploads == ports.upserts.map { [$0] })
        check(prefix + "track-pending-false", ports.trackPending == [false, false])
        check(prefix + "one-ui-reload", vm.loadRequests == 1)
        check(prefix + "one-notification", vm.notificationRequests == 1)
        check(prefix + "original-request-sequence",
              ports.events == ["order", "upsert", "load", "notify", "upload", "upsert", "upload"])
    }

    static func main() {
        let vm = HistoryViewModel()
        switch mode {
        case "missing_empty", "missing_neighbor", "missing_then_retry":
            if mode != "missing_empty" {
                vm.entriesByBookId[99] = ReadingEntry(bookId: 99, lastContentId: 17,
                    lastOpenedAt: old, favoritedAt: old, positionUpdatedAt: old,
                    updatedAt: old, isFavorite: true, ckRecordId: "other-record")
                vm.historyOrder = [99, target, 100]
            }
            let entries = vm.entriesByBookId
            let order = vm.historyOrder
            observations["catalog-boundary"] = "membership receiver; all lookups are false until explicit retry"
            observations["rejected-lookup-budget"] = String(db.rejectedLookupBudget)
            db.onBudget = {
                unchangedRefusal(vm, entries: entries, order: order, returned: false)
                finish("test-only-catalog-budget", unexecuted: mode == "missing_then_retry"
                       ? ["catalog-availability-change", "same-api-retry", "retry-controls"] : [],
                       receiverExit: 86)
            }
            vm.updateLastContentId(content, for: target)
            unchangedRefusal(vm, entries: entries, order: order, returned: true)
            if mode == "missing_then_retry" {
                db.available.insert(target)
                let start = Date()
                vm.updateLastContentId(content, for: target)
                check("retry-second-catalog-lookup", db.lookups == [target, target])
                check("retry-availability-trace", db.responses == [false, true])
                successfulFirst(vm, previousOrder: order, start: start, prefix: "retry-")
                check("retry-neighbor-preserved", vm.entriesByBookId[99] == entries[99])
            }
            finish()

        case "valid_first", "valid_order_cap":
            db.available.insert(target)
            let order = mode == "valid_order_cap" ? Array(1...50) + [target] : [2, target, 3, target]
            vm.historyOrder = order
            let start = Date()
            vm.updateLastContentId(content, for: target)
            check("one-successful-catalog-lookup", db.lookups == [target] && db.responses == [true])
            successfulFirst(vm, previousOrder: order, start: start, prefix: "")
            check("history-count-bounded", vm.historyOrder.count <= vm.maxHistoryCount)
            check("one-target-in-order", vm.historyOrder.filter { $0 == target }.count == 1)
            finish()

        case "existing_changed", "existing_unchanged", "existing_nil_ckid":
            var original = ReadingEntry(bookId: target,
                lastContentId: mode == "existing_unchanged" ? content : 81,
                lastOpenedAt: old, favoritedAt: old, positionUpdatedAt: old,
                updatedAt: old, isFavorite: true, ckRecordId: "retained-record")
            if mode == "existing_nil_ckid" { original.ckRecordId = nil }
            vm.entriesByBookId[target] = original
            vm.entriesByBookId[99] = ReadingEntry(bookId: 99, updatedAt: old)
            let neighbor = vm.entriesByBookId[99]
            vm.historyOrder = [99, target, 100]
            let order = vm.historyOrder
            let start = Date()
            vm.updateLastContentId(content, for: target)
            let entry = vm.entriesByBookId[target]
            check("existing-no-catalog-lookup", db.lookups.isEmpty && db.responses.isEmpty)
            check("existing-content-set", entry?.lastContentId == content)
            check("existing-position-date-set", entry?.positionUpdatedAt == entry?.updatedAt)
            check("existing-new-updated-date", entry.map { $0.updatedAt >= start && $0.updatedAt <= Date() } ?? false)
            check("existing-opened-date-preserved", entry?.lastOpenedAt == old)
            check("existing-favorite-preserved", entry?.isFavorite == true && entry?.favoritedAt == old)
            check("existing-record-id", entry?.ckRecordId == (original.ckRecordId ?? String(target)))
            check("existing-order-preserved", vm.historyOrder == order)
            check("existing-neighbor-preserved", vm.entriesByBookId[99] == neighbor)
            check("existing-one-upsert", ports.upserts.count == 1 && ports.upserts.first == entry)
            check("existing-no-order-save", ports.orders.isEmpty)
            check("existing-one-upload", ports.uploads == ports.upserts.map { [$0] }
                  && ports.trackPending == [false])
            check("existing-no-ui-reload", vm.loadRequests == 0)
            check("existing-no-notification", vm.notificationRequests == 0)
            check("existing-request-sequence", ports.events == ["upsert", "upload"])
            finish()
        default:
            FileHandle.standardError.write(Data("Unknown fixture mode\n".utf8))
            exit(2)
        }
    }
}
'''


def sha(data):
    return hashlib.sha256(data).hexdigest()


def run_owned(command, timeout):
    child = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             text=True, start_new_session=True)
    timed_out = False
    try:
        stdout, stderr = child.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        timed_out = True
        os.killpg(child.pid, signal.SIGTERM)
        try:
            stdout, stderr = child.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            os.killpg(child.pid, signal.SIGKILL)
            stdout, stderr = child.communicate(timeout=5)
    return {"exit_code": child.returncode, "stdout": stdout, "stderr": stderr,
            "timed_out": timed_out, "owned_pid": child.pid}


def extract_member(source, signature):
    assert source.count(signature) == 1
    start = source.index(signature)
    start = source.rfind("\n", 0, start) + 1
    brace = source.index("{", start)
    depth, end = 1, brace + 1
    while depth:
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
        end += 1
    return source[start:end]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--swiftc", required=True, type=pathlib.Path)
    args = parser.parse_args()
    assert not args.output.exists(), "Every attempt needs a new output directory"
    args.output.mkdir(parents=True)
    originals = {path: (args.repo / path).read_bytes() for path in INPUTS}
    model = originals[MODEL].decode()
    for line in DECLARATIONS:
        assert model.splitlines().count(line) == 1, line
    assert "@MainActor\nopen class ViewModelBase" in originals[BASE].decode()
    assert "class HistoryViewModel: ViewModelBase, ObservableObject" in model
    receiver = PORTS.replace("@DECLARATIONS@", "\n".join(DECLARATIONS))
    member = extract_member(originals[CLEANING].decode(), "func removingHarakat() -> String")
    normalizer = "import Foundation\n\nextension String {\n" + member + "\n}\n"
    generated = {
        "HistoryReceiverPorts.swift": receiver,
        "OriginalHarakatMember.swift": normalizer,
        "HistoryMissingBookControls.swift": DRIVER,
    }
    for path, data in originals.items():
        out = args.output / "original" / path
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(data)
    for name, text in generated.items():
        (args.output / name).write_text(text)
    (args.output / "ReceiverTemplate.swift.txt").write_text(PORTS)
    (args.output / "OriginalDeclarations.swift.txt").write_text("\n".join(DECLARATIONS))
    (args.output / "OriginalHarakatMember.swift.txt").write_text(member)
    executable = args.output / "history-missing-book-controls"
    compiler = args.swiftc.absolute()
    command = [str(compiler), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
               "-parse-as-library", "-module-cache-path", str(args.output / "module-cache"),
               *[str(args.output / "original" / path) for path in SOURCES],
               *[str(args.output / name) for name in generated], "-o", str(executable)]
    result = {
        "started_at": time.time(), "platform": platform.platform(),
        "compiler": str(compiler), "compiler_binary_sha256": sha(compiler.resolve().read_bytes()),
        "compiler_version": subprocess.run([str(compiler), "--version"], capture_output=True,
                                           text=True, check=True).stdout,
        "compile_command": command,
        "source_sha256": {p: sha(data) for p, data in originals.items()},
        "harness_sha256": sha(pathlib.Path(__file__).read_bytes()),
        "driver_sha256": sha(DRIVER.encode()), "receiver_template_sha256": sha(PORTS.encode()),
        "compiled_generated_sha256": {p: sha(data.encode()) for p, data in generated.items()},
        "declarations_sha256": sha("\n".join(DECLARATIONS).encode()),
        "normalizer_member_sha256": sha(member.encode()),
        "boundary": __doc__, "declared_modes": MODES,
        "cases": [], "passed": 0, "failed": 0, "setup_errors": [],
    }
    compiled = run_owned(command, 120)
    result["compile_returncode"] = compiled["exit_code"]
    result["compile_timed_out"] = compiled["timed_out"]
    (args.output / "compile.stdout").write_text(compiled["stdout"])
    (args.output / "compile.stderr").write_text(compiled["stderr"])
    if compiled["exit_code"] == 0:
        for mode in MODES:
            evidence = args.output / (mode + ".json")
            run = run_owned([str(executable), mode, str(evidence)], 15)
            (args.output / (mode + ".stdout")).write_text(run["stdout"])
            (args.output / (mode + ".stderr")).write_text(run["stderr"])
            item = json.loads(evidence.read_text()) if evidence.is_file() else {
                "mode": mode, "setupError": "No child evidence", "checks": [],
            }
            item["exit_code"] = run["exit_code"]
            item["timed_out"] = run["timed_out"]
            result["cases"].append(item)
            result["passed"] += sum(check["passed"] for check in item["checks"])
            result["failed"] += sum(not check["passed"] for check in item["checks"])
            budget = (item.get("terminal") == "test-only-catalog-budget"
                      and run["exit_code"] == 86 and mode.startswith("missing_")
                      and len(item.get("lookupIDs", [])) == 8
                      and item.get("lookupResponses") == [False] * 8)
            item["declared_receiver_budget_exit"] = budget
            if item.get("setupError") or run["timed_out"] or (run["exit_code"] not in (0, 1) and not budget):
                result["setup_errors"].append({"mode": mode, "exit": run["exit_code"],
                                               "error": item.get("setupError", "Unexpected child termination")})
    result["source_sha256_after"] = {p: sha((args.repo / p).read_bytes()) for p in INPUTS}
    result["inputs_unchanged"] = result["source_sha256_after"] == result["source_sha256"]
    result["finished_at"] = time.time()
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps({key: result[key] for key in [
        "compile_returncode", "passed", "failed", "setup_errors", "inputs_unchanged", "finished_at",
    ]}))
    success = (result["compile_returncode"] == 0 and not result["compile_timed_out"]
               and result["failed"] == 0 and not result["setup_errors"] and result["inputs_unchanged"]
               and len(result["cases"]) == len(MODES)
               and all(case["exit_code"] == 0 and not case["timed_out"]
                       and not case.get("unexecuted") for case in result["cases"]))
    raise SystemExit(0 if success else 1)


if __name__ == "__main__":
    main()
