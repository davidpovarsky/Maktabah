#!/usr/bin/env python3
"""Dedicated original saved-book annotation update component.

Nine complete original model/helper/coordinator files are compiled byte-exact.
The complete original BookAnnotationsViewModel and complete extracted Study
catalog retain their bodies; two reversible observations retain their original
Task handles. Exact original parent, book-list edit/save/helper, Sheet save/
policy/alert/state-change, Reader update/validator, Study scope/cache/update/
changed/stale, errors and removingHarakat members execute in explicit receivers.

The Reader iOS conditional and Sheet iOS policy conditional are selected with
exact inverses on macOS. This is execution of those captured original bodies,
not a claim that macOS activates the original compiled-out iOS branches.

Memory boundaries: throwing Store and its real Combine publisher, read-only
tree and projected-record providers, Reader reload endpoint, backend metadata,
UIKit text/color/haptic and Sheet state/control/dismiss receivers. The private
notification-name endpoint uses real synchronous Foundation NotificationCenter.
Original Store/Repository/plain-write guards are retained references only.
Seven additive controls replace/remove a current memory Store row after
the original editor captures it, then drain the real original subscribers.
The original saved-record Study update helper executes verbatim; no atomic
database freshness, CloudKit operation or malformed-record projection is claimed.
There is no database, CloudKit, SDK editor, projection-engine, mounted UIKit/
SwiftUI, renderer, navigation, App, or full original campaign acceptance.
"""
import argparse
import datetime
import hashlib
import json
import pathlib
import platform
import runpy
import subprocess
import sys
import time

PARENT = "Source/Features/Reader/iOS/iOSReaderView.swift"
BOOK = "Source/Features/Reader/iOS/Toolbar/iOSBookAnnotationsView.swift"
BOOK_MODEL = "Source/Features/Reader/ViewModel/BookAnnotationsViewModel.swift"
READER = "Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift"
SHEET = "Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift"
STUDY = "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyAnnotationActions.swift"
IDENTITY = "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift"
ERRORS = "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift"
COORDINATOR = "Source/Features/Annotations/Coordinator/AnnotationCoordinator.swift"
CLEANING = "Source/Core/TextProcessing/String+TextCleaning.swift"
EXTRACTOR = "Tests/HQ/miniapps/run_saved_note_presentation_checks.py"
RUNNER = "Tests/HQ/reader/ReaderBookAnnotationUpdateControls.py"
WHOLE = [
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/SourceTextIdentity.swift",
    "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift",
    "Source/ChavrusaText/Annotations/ReaderAnnotationRefreshCoordinator.swift",
]
REFERENCES = [
    "Source/Features/Reader/ViewModel/Extensions/Reader+Observers.swift",
    "Source/Features/Annotations/iOS/AnnotationListView.swift",
    "Source/Features/Annotations/Database/AnnotationRepository.swift",
    "Source/Features/Annotations/Database/AnnotationStore.swift",
    "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorPersistence.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeLedger.swift",
    "Source/ChavrusaText/Annotations/Exchange/TorahAnnotationEnvelope.swift",
    "Source/Core/Database/SQLiteDatabase.swift",
    "PROJECT_AGENT_GUIDANCE.md",
    ".gitattributes",
    "docs/architecture/UPSTREAM_INTEGRITY_POLICY.md",
]
INPUTS = [PARENT, BOOK, BOOK_MODEL, READER, SHEET, STUDY, IDENTITY, ERRORS, COORDINATOR, CLEANING, EXTRACTOR, *WHOLE, *REFERENCES]
assert len(INPUTS) == len(set(INPUTS)) == 31

SCOPE_ID = "study.segment.v1." + "a" * 64 + ".AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
NATIVE_DRAFT = "  edited body  "
TAGS_DRAFT = " alpha، beta, ,gamma "
VIEWPORT = {"book": 7, "content": 10, "text": "0123456789", "locator": "sefariaEmbedded|Work7|ref:Work7 1"}


def identity(spec):
    return {
        "id": spec["id"], "book": spec.get("book", 7), "content": spec["content"],
        "range": spec["range"], "diacritics": spec["diacritics"],
        "created": 1700000010, "context": "anchored source 👩🏽‍💻", "page": 17, "part": 3,
        "pageArb": "١٧", "partArb": "٣", "record": SCOPE_ID if spec["study"] else "plain-record",
        "lastModified": 1700000030, "locator": "sefariaEmbedded|Work7|ref:Work7 2:3",
    }


def edited_fields(empty=False):
    return {"note": None if empty else NATIVE_DRAFT, "tags": ["alpha", "beta", "gamma"],
            "color": "#000000" if empty else "#AABBCC", "type": "underline" if empty else "highlight"}


SAVED_FIELDS = {"note": "saved note", "tags": ["saved"], "color": "#123456", "type": "highlight"}
SCENARIOS = []


def add_editor(name, ident, content, plain_range, diacritics, *, study=False, visible=False,
               mode="success", tree=False, empty=False):
    spec = {"name": name, "mode": mode, "id": ident, "book": 7, "content": content,
            "range": plain_range, "diacritics": diacritics, "study": study,
            "visible": visible, "tree": tree, "empty": empty}
    success = mode in ("success", "retry")
    note = (None if empty else NATIVE_DRAFT) if success else "saved note"
    label = "<nil>" if note is None else note
    original_label = "saved note"
    cache_note = label if success and study else original_label
    action = ["store.request", "store.return"] + (
        ["refresh", "inspector", "reload"] if study else ["reload", "refresh"])
    successful_order = ["state"] + action + ["feedback.success", "state", "dismiss"]
    failure_order = ["state", "store.request", "store.throw", "feedback.error", "state"]
    expected = {
        "preloaded_ids": [900, ident], "selected_without_navigation": {"id": ident, "selections": 0, "content": 10},
    }
    if mode == "retry":
        expected.update({
            "first_error": "fixture Store refusal 703", "first_dismissals": 0,
            "first_store_requests": [ident], "first_saved_fields": SAVED_FIELDS,
            "first_catalog_delta": 0, "first_order": failure_order,
            "first_draft": [" \n" if empty else NATIVE_DRAFT, "#101010" if empty else "#AABBCC",
                            "underline" if empty else "highlight", TAGS_DRAFT],
            "alert_clears_error": True,
        })
    if success:
        # The original alert acknowledgement publishes its own state change.
        order = failure_order + ["state"] + successful_order if mode == "retry" else successful_order
        error = None
        feedback = ["error", "success"] if mode == "retry" else ["success"]
    elif mode == "missing":
        order = ["state", "feedback.error", "state"]; error = "present"; feedback = ["error"]
    else:
        order = ["state", "state"]
        error = "Use the expanded editor to change this formatted note."
        feedback = []
    expected.update({
        "store_requests": [ident, ident] if mode == "retry" else [ident] if success else [],
        "saved_fields": edited_fields(empty) if success else SAVED_FIELDS,
        "saved_identity": identity(spec), "viewport": VIEWPORT,
        "dismissals": 1 if success else 0, "error": error, "feedback": feedback,
        "order": order,
        "immediate_catalog_delta": 1 if success and study else 0,
        "immediate_cached_note": cache_note,
        "immediate_projection": {"builds": 2 if success and study else 1,
                                 "notes": [label if success and study else original_label] if visible else []},
        "reload_samples": [f"catalog:{1 if study else 0}|note:{cache_note}"] if success else [],
        "refresh_samples": [f"catalog:{1 if study else 0}|note:{cache_note}"] if success else [],
        "inspector_samples": [f"catalog:1|note:{label}"] if success and study else [],
        "draft": [" \n" if empty else NATIVE_DRAFT, "#101010" if empty else "#AABBCC",
                  "underline" if empty else "highlight", TAGS_DRAFT],
        "settled_list": {"book_note": label, "filtered_note": label,
                         "catalog_delta": (2 if study else 1) if success else 0},
    })
    spec["expected"] = expected
    SCENARIOS.append(spec)


add_editor("ordinary_current_tree", 101, 10, [1, 2], [1, 2], tree=True)
add_editor("ordinary_other_page", 102, 20, [40, 3], [41, 4])
add_editor("ordinary_outside_viewport", 103, 10, [80, 3], [81, 4])
add_editor("study_current_tree", 201, 10, [2, 2], [2, 2], study=True, visible=True, tree=True)
add_editor("study_other_page", 202, 20, [7, 2], [7, 2], study=True)
add_editor("ordinary_empty_note", 9223372036854775807, 20, [40, 3], [41, 4], empty=True)
add_editor("ordinary_refusal_retry", 104, 20, [40, 3], [41, 4], mode="retry")
add_editor("study_refusal_retry", 204, 20, [7, 2], [7, 2], study=True, mode="retry")
add_editor("missing_callback", 105, 20, [40, 3], [41, 4], mode="missing")
add_editor("plain_editor_policy", 106, 20, [40, 3], [41, 4], mode="policy")


def add_viewport(name, ident, *, content=10, book=7, study=False, visible=False,
                 mutation="none", success=False, error=None, plain_range=(1, 2), diacritics=(1, 2)):
    spec = {"name": name, "mode": "viewport", "id": ident, "book": book, "content": content,
            "range": list(plain_range), "diacritics": list(diacritics), "study": study,
            "visible": visible, "tree": False, "empty": False, "mutation": mutation}
    cache_note = NATIVE_DRAFT if success and study else "saved note"
    spec["expected"] = {
        "error_token": error, "store_requests": [ident] if success else [],
        "saved_fields": edited_fields() if success else SAVED_FIELDS,
        "saved_identity": identity(spec), "viewport": VIEWPORT,
        "order": (["store.request", "store.return"] +
                  (["refresh", "inspector", "reload"] if study else ["reload", "refresh"])) if success else [],
        "immediate_catalog_delta": 1 if success and study else 0,
        "reload_samples": [f"catalog:{1 if study else 0}|note:{cache_note}"] if success else [],
        "refresh_samples": [f"catalog:{1 if study else 0}|note:{cache_note}"] if success else [],
        "inspector_samples": [f"catalog:1|note:{NATIVE_DRAFT}"] if success and study else [],
        "settled_saved_note": NATIVE_DRAFT if success else "saved note",
    }
    SCENARIOS.append(spec)


add_viewport("viewport_ordinary_valid", 301, success=True)
add_viewport("viewport_foreign_content", 302, content=20, error="invalidRange:1:2:10")
add_viewport("viewport_foreign_book", 303, book=8, error="invalidRange:1:2:10")
add_viewport("viewport_invalid_range", 304, plain_range=(80, 3), diacritics=(80, 3),
             error="invalidRange:80:3:10")
add_viewport("viewport_study_projected", 401, study=True, visible=True, mutation="projected",
             plain_range=(2, 2), diacritics=(2, 2), success=True)
add_viewport("viewport_study_wrong_locator", 402, study=True, visible=True, mutation="locator",
             plain_range=(2, 2), diacritics=(2, 2), error="invalidRange:9223372036854775807:0:0")
add_viewport("viewport_study_wrong_range", 403, study=True, visible=True, mutation="range",
             plain_range=(2, 2), diacritics=(2, 2), error="invalidRange:9223372036854775807:0:0")


# Additive saved-row churn controls. The original 273 expected rows stay first.
ORIGINAL_SCENARIO_NAMES = [spec["name"] for spec in SCENARIOS]
ORIGINAL_EXPECTED = [spec["name"] + "." + key for spec in SCENARIOS for key in spec["expected"]]
assert len(ORIGINAL_EXPECTED) == 273


def add_churn(name, ident, mutation, *, content=10, visible=True):
    spec = {"name": name, "mode": "churn", "id": ident, "book": 7, "content": content,
            "range": [2, 2], "diacritics": [2, 2], "study": True,
            "visible": visible, "tree": False, "empty": False, "mutation": mutation}
    original = identity(spec)
    if mutation == "record_utf8":
        spec["initial_record"] = "study.legacy.caf\u00e9"
        original["record"] = "study.legacy.caf\u00e9"
    current = dict(original)
    current_fields = dict(SAVED_FIELDS)
    if mutation == "locator":
        current["locator"] = "sefariaEmbedded|Work7|ref:Work7 9:9"
    elif mutation == "record":
        current["record"] = "study.segment.v1." + "b" * 64 + ".AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
    elif mutation == "record_utf8":
        current["record"] = "study.legacy.cafe\u0301"
    elif mutation == "range":
        current["range"] = [6, 1]
    elif mutation == "diacritics":
        current["diacritics"] = [7, 1]
    elif mutation == "missing":
        current = None
    elif mutation == "metadata":
        current.update(created=1700000100, context="fresh canonical source 🪶", page=99, part=8,
                       pageArb="٩٩", partArb="٨", lastModified=1700000200)
        current_fields = {"note": "fresh saved note", "tags": ["fresh"], "color": "#654321", "type": "underline"}
    else:
        raise ValueError(mutation)
    success = mutation == "metadata"
    row = None if current is None else {"identity": current, "fields": edited_fields() if success else current_fields}
    sample = "catalog:1|note:  edited body  "
    spec["expected"] = {
        "store_requests": [ident] if success else [],
        "stored_record": row,
        "editor_state": {"error": None if success else "The selected text is no longer available. Select it again and retry.",
                         "dismissals": 1 if success else 0, "feedback": ["success"] if success else ["error"],
                         "draft": [NATIVE_DRAFT, "#AABBCC", "highlight", TAGS_DRAFT]},
        "order": ["state", "store.request", "store.return", "refresh", "inspector", "reload",
                  "feedback.success", "state", "dismiss"] if success else ["state", "feedback.error", "state"],
        "immediate_effects": {"catalog_delta": 1 if success else 0,
                              "reload_samples": [sample] if success else [],
                              "refresh_samples": [sample] if success else [],
                              "inspector_samples": [sample] if success else []},
        "settled_catalog_record": row,
        "settled_list_record": row,
    }
    spec["setup_expected"] = {
        "name": name, "captured_identity": original,
        "current_record": None if current is None else {"identity": current, "fields": current_fields},
        "record_relation": {"canonical_equal": mutation not in ("record", "missing"),
                            "utf8_equal": mutation not in ("record", "record_utf8", "missing")},
        "original_scope_is_study": True,
        "original_scope_has_known_schema": mutation != "record_utf8",
    }
    SCENARIOS.append(spec)


add_churn("study_saved_changed_locator", 501, "locator")
add_churn("study_saved_changed_record", 502, "record")
add_churn("study_saved_record_utf8_mismatch", 503, "record_utf8", content=20, visible=False)
add_churn("study_saved_changed_range", 504, "range")
add_churn("study_saved_changed_diacritics_range", 505, "diacritics")
add_churn("study_saved_missing_row", 506, "missing")
add_churn("study_saved_fresh_metadata", 507, "metadata")
assert len(SCENARIOS) == 24

EXPECTED = [spec["name"] + "." + key for spec in SCENARIOS for key in spec["expected"]]
assert EXPECTED[:273] == ORIGINAL_EXPECTED and len(EXPECTED) == 322
QUALIFICATION_NAMES = [
    "main_actor_on_main_thread", "fixed_unique_complete_product_inventory",
    "all_seventeen_scenarios_executed", "all_original_task_handles_joined",
    "no_pending_original_task_handles", "task_drain_errors_empty",
    "fixture_ports_errors_empty", "original_scope_parser_accepts_fixture",
    "no_async_editor_callback_was_started", "original_tree_and_fallback_paths_observed",
    "all_seven_saved_row_churn_inputs_observed",
]

BOUNDARIES = r'''
import Combine
import Foundation
import Observation

// Locked memory endpoint; no original database/Store implementation executes.
struct FixtureStoreRefusal: LocalizedError, Sendable {
    var errorDescription: String? { "fixture Store refusal 703" }
}
enum FixtureOutcome { case success, refusal }
final class AnnotationStore: @unchecked Sendable {
    static let shared = AnnotationStore()
    let events = PassthroughSubject<Void, Never>()
    private let lock = NSLock()
    private var rows: [Annotation] = []
    private var outcomes: [FixtureOutcome] = []
    private var requests: [Int64] = []
    private(set) var portErrors: [String] = []
    @MainActor func configure(_ values: [Annotation], outcomes: [FixtureOutcome]) {
        lock.lock(); defer { lock.unlock() }
        rows = values; self.outcomes = outcomes; requests = []
    }
    // Explicit current-row input replacement after a captured editor exists.
    // Publishes the same original Store event shape; never simulates SQL/CloudKit.
    @MainActor func replaceCurrentInput(id: Int64, with value: Annotation?) {
        lock.lock()
        rows.removeAll { $0.id == id }
        if let value { rows.append(value) }
        lock.unlock()
        events.send(())
    }
    @MainActor func setOutcomes(_ values: [FixtureOutcome]) {
        lock.lock(); defer { lock.unlock() }; outcomes = values
    }
    func loadAnnotations(bkId: Int) -> [Annotation] {
        lock.lock(); defer { lock.unlock() }; return rows.filter { $0.bkId == bkId }
    }
    func loadAnnotationById(_ id: Int64) -> Annotation? {
        lock.lock(); defer { lock.unlock() }; return rows.first { $0.id == id }
    }
    @MainActor func updateAnnotation(_ value: Annotation) throws {
        FixtureScene.active?.tape.append("store.request")
        let accepted: Bool = try lockedUpdate(value)
        if !accepted {
            FixtureScene.active?.tape.append("store.throw")
            throw FixtureStoreRefusal()
        }
        FixtureScene.active?.tape.append("store.return")
        // Same synchronous publisher shape, with payload ignored by both originals.
        events.send(())
    }
    private func lockedUpdate(_ value: Annotation) throws -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let id = value.id else { portErrors.append("unexpected nil ID"); throw AnnotationLocalEditorError.missingAnnotation }
        requests.append(id)
        guard !outcomes.isEmpty else { portErrors.append("unconfigured Store update"); throw AnnotationLocalEditorError.busy }
        if case .refusal = outcomes.removeFirst() { return false }
        guard let index = rows.firstIndex(where: { $0.id == id }) else {
            portErrors.append("unconfigured saved record"); throw AnnotationLocalEditorError.missingAnnotation
        }
        rows[index] = value
        return true
    }
    func requestSnapshot() -> [Int64] { lock.lock(); defer { lock.unlock() }; return requests }
}

struct FixtureTreeNode: Sendable {
    enum Kind: Sendable { case root, book, annotation }
    let kind: Kind
    var annotation: Annotation? = nil
    var children: [FixtureTreeNode] = []
}
final class AnnotationTreeBuilder: @unchecked Sendable {
    static let shared = AnnotationTreeBuilder()
    private let lock = NSLock()
    private var useTree = false
    private var treeReads = 0
    private var fallbackReads = 0
    func configure(tree: Bool) { lock.lock(); defer { lock.unlock() }; useTree = tree }
    func currentRootNode() -> FixtureTreeNode? {
        lock.lock(); let enabled = useTree
        if enabled { treeReads += 1 } else { fallbackReads += 1 }
        lock.unlock()
        guard enabled else { return nil }
        let rows = AnnotationStore.shared.loadAnnotations(bkId: 7)
        return .init(kind: .root, children: [.init(kind: .book, children: rows.map {
            .init(kind: .annotation, annotation: $0)
        })])
    }
    func observedBothPaths() -> Bool {
        lock.lock(); defer { lock.unlock() }; return treeReads > 0 && fallbackReads > 0
    }
}

// Static backend metadata and never-called bridge endpoints; no backend lifecycle.
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    let activeBackendID: BackendID = .sefariaEmbedded
    let generation: UInt64 = 1
}
@MainActor final class OtzariaMaktabahBridge {
    static let shared = OtzariaMaktabahBridge()
    struct Mode { let storageValue: String }
    func generationSnapshot() -> String { fatalError("unused Otzaria endpoint") }
    var currentReadingUnitMode: Mode { fatalError("unused Otzaria endpoint") }
}
extension Notification.Name {
    // SDK name endpoint only. Real NotificationCenter synchronous delivery is used.
    static let torahInspectorNotesDidChange = Notification.Name("otz.fixture.book-update.inspector.29cba681")
}

@MainActor enum FixtureTasks {
    struct Pending { let label: String; let join: @MainActor () async -> Void }
    static var pending: [Pending] = []
    static var launched: [String] = []
    static var joined: [String] = []
    static var errors: [String] = []
    static func observe<Value: Sendable>(_ original: Task<Value, Never>, source: String) {
        pending.append(.init(label: source, join: { _ = await original.value }))
        launched.append(source)
    }
    static func mainQueueBarrier() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
    static func drain() async {
        // receive(on: main) schedules before this FIFO barrier. Joining the
        // original list Task also joins its original detached load's .value.
        for _ in 0..<4 {
            await mainQueueBarrier()
            let batch = pending; pending.removeAll()
            for item in batch { await item.join(); joined.append(item.label) }
            await mainQueueBarrier()
            if pending.isEmpty { return }
        }
        errors.append("original observed work did not drain within four queue barriers")
    }
}

@MainActor final class ReaderViewModel {
    var currentBook: BooksData? = BooksData(id: 7, title: "Fixture book")
    var currentContentId = 10
    var contentText = "0123456789"
    var showHarakat = true
    var backendSection: LibraryTextSection? = nil
    var currentLocator: TextLocator? = TextLocator(backend: .sefariaEmbedded, workKey: "Work7", position: .canonicalRef("Work7 1"))
    var backendRenderModel: LibraryReaderRenderModel? = nil
    let annotationStore = AnnotationStore.shared
    let bookAnnotationsViewModel = BookAnnotationsViewModel(bookId: 7)
    func loadAnnotations() {
        // Declared reload endpoint: only observes the original catalog state.
        guard let scene = FixtureScene.active else { fatalError("missing fixture scene") }
        scene.tape.append("reload")
        scene.reloadSamples.append(scene.catalogSample())
    }
    // __ORIGINAL_READER_UPDATE__
    // __ORIGINAL_READER_VALIDATOR__
}

@MainActor enum FixtureProjectionInput {
    static var visibleIDs: [Int64] = []
    static var builds = 0
    static func read() -> [Annotation] {
        builds += 1
        return visibleIDs.compactMap { id in
            guard var value = AnnotationStore.shared.loadAnnotationById(id) else { return nil }
            value.range = NSRange(location: 4, length: 2)
            value.rangeDiacritics = NSRange(location: 4, length: 2)
            return value
        }
    }
}

@propertyWrapper @MainActor struct FixtureState<Value> {
    @MainActor final class Box { var value: Value; init(_ value: Value) { self.value = value } }
    private let box: Box
    init(wrappedValue: Value) { box = Box(wrappedValue) }
    var wrappedValue: Value { get { box.value } nonmutating set { box.value = newValue } }
}
@MainActor final class UITextView { var text: String?; init(text: String?) { self.text = text } }
@MainActor struct UIColor {
    static let label = UIColor()
    func hexString() -> String { "#101010" }
}
@MainActor final class UINotificationFeedbackGenerator {
    enum Kind { case success, error, warning }
    func notificationOccurred(_ value: Kind) {
        let label: String
        switch value { case .success: label = "success"; case .error: label = "error"; case .warning: label = "warning" }
        FixtureScene.active?.feedback.append(label)
        FixtureScene.active?.tape.append("feedback." + label)
    }
}
@MainActor enum AnnotationOriginalEditorProductionEntry { static let qualificationOwnsEntry = false }
struct FixtureAvailability { let allowsPlainEditing: Bool }
@MainActor final class FixtureControls {
    func originalStateWillChange(viewID: UUID) { FixtureScene.active?.tape.append("state") }
}
@MainActor struct FixtureAttachment { let controls = FixtureControls() }
@MainActor struct FixtureDismiss {
    func callAsFunction() { FixtureScene.active?.dismissals += 1; FixtureScene.active?.tape.append("dismiss") }
}
'''

ORIGINAL = r'''
import Combine
import Foundation
import Observation

// __ORIGINAL_CREATION_ERROR__
// __ORIGINAL_LOCAL_ERROR__
// __ORIGINAL_SCOPE__
extension String {
    // __ORIGINAL_REMOVING_HARAKAT__
}

@MainActor enum LibraryStudyAnnotationActions {
    // Only this read-only provider is a port; the real cache/update bodies follow.
    private static func buildSegmentAnnotations(reader: ReaderViewModel) -> [Annotation] { FixtureProjectionInput.read() }
    // __ORIGINAL_PROJECTED__
    // __ORIGINAL_UPDATE_PROJECTED__
    // __ORIGINAL_SAVED_UPDATE__
    // __ORIGINAL_CHANGED__
    // __ORIGINAL_STALE__
}

@MainActor struct OriginalReaderParent {
    let viewModel: ReaderViewModel
    func callback() -> (Annotation) throws -> Void {
        __ORIGINAL_PARENT_CALLBACK__
    }
}
@MainActor struct OriginalBookView {
    let viewModel: BookAnnotationsViewModel
    // __ORIGINAL_BOOK_SELECT_DECLARATION__
    // __ORIGINAL_BOOK_UPDATE_DECLARATION__
    @FixtureState private var editingAnnotation: Annotation? = nil
    init(viewModel: BookAnnotationsViewModel, onSelect: @escaping (Annotation) -> Void,
         onUpdate: ((Annotation) throws -> Void)?) {
        self.viewModel = viewModel; self.onSelect = onSelect; self.onUpdate = onUpdate
    }
    func edit(ann: Annotation) {
        // __ORIGINAL_EDIT_BODY__
    }
    var edited: Annotation? { editingAnnotation }
    func editorCallback() -> (Annotation) throws -> Void {
        __ORIGINAL_BOOK_SAVE_CALLBACK__
    }
    // __ORIGINAL_BOOK_UPDATE__
}
@MainActor struct OriginalSheet {
    @FixtureState var annotation: Annotation
    // __ORIGINAL_SHEET_SAVE_DECLARATION__
    var onSaveAsync: (@MainActor (Annotation) async throws -> Void)? = nil
    @FixtureState var noteText = ""
    @FixtureState var selectedColorHex = ""
    @FixtureState var isUnderline = false
    @FixtureState var tagsText = ""
    @FixtureState var operationErrorMessage: String? = nil
    @FixtureState var isSaving = false
    @FixtureState var asyncSaveTask: Task<Void, Never>? = nil
    @FixtureState var editorIsVisible = true
    @FixtureState var editorTextView: UITextView? = nil
    let originalEditorAvailability: FixtureAvailability
    let nativeControls: FixtureAttachment? = FixtureAttachment()
    let nativeEditorViewID = UUID()
    let dismiss = FixtureDismiss()
    init(annotation: Annotation, onSave: @escaping (Annotation) throws -> Void,
         availability: FixtureAvailability) {
        self._annotation = FixtureState(wrappedValue: annotation)
        self.onSave = onSave; originalEditorAvailability = availability
    }
    // __ORIGINAL_PLAIN_POLICY__
    // __ORIGINAL_STATE_WILL_CHANGE__
    // __ORIGINAL_SAVE__
    func invokeSave() { saveAnnotation() }
    func acknowledgeError() {
        // __ORIGINAL_ALERT_BODY__
    }
    func draft() -> [String] {
        [noteText, selectedColorHex, isUnderline ? "underline" : "highlight", tagsText]
    }
}
'''

DRIVER = r'''
import Combine
import Foundation

@MainActor struct FixtureSpec {
    let raw: [String: Any]
    var name: String { raw["name"] as! String }
    var mode: String { raw["mode"] as! String }
    var id: Int64 { (raw["id"] as! NSNumber).int64Value }
    var book: Int { raw["book"] as! Int }
    var content: Int { raw["content"] as! Int }
    var study: Bool { raw["study"] as! Bool }
    var visible: Bool { raw["visible"] as! Bool }
    var tree: Bool { raw["tree"] as! Bool }
    var empty: Bool { raw["empty"] as! Bool }
    var mutation: String { raw["mutation"] as? String ?? "none" }
    func range(_ key: String) -> NSRange {
        let values = raw[key] as! [Int]; return NSRange(location: values[0], length: values[1])
    }
}

@MainActor func noteLabel(_ value: String?) -> String { value ?? "<nil>" }
@MainActor func editable(_ value: Annotation) -> [String: Any] {
    ["note": value.note as Any? ?? NSNull(), "tags": value.tags, "color": value.colorHex,
     "type": value.type == .underline ? "underline" : "highlight"]
}
@MainActor func savedIdentity(_ value: Annotation) -> [String: Any] {
    ["id": value.id as Any? ?? NSNull(), "book": value.bkId, "content": value.contentId,
     "range": [value.range.location, value.range.length],
     "diacritics": [value.rangeDiacritics.location, value.rangeDiacritics.length],
     "created": value.createdAt, "context": value.context, "page": value.page, "part": value.part,
     "pageArb": value.pageArb as Any? ?? NSNull(), "partArb": value.partArb as Any? ?? NSNull(),
     "record": value.ckRecordId as Any? ?? NSNull(), "lastModified": value.lastModified as Any? ?? NSNull(),
     "locator": value.backendLocator?.persistenceKey as Any? ?? NSNull()]
}
@MainActor func errorToken(_ error: Error?) -> Any {
    guard let error else { return NSNull() }
    if let e = error as? AnnotationCreationError {
        switch e {
        case .missingBook: return "missingBook"
        case let .invalidRange(location, length, sourceLength):
            return "invalidRange:\(location):\(length):\(sourceLength)"
        }
    }
    if let e = error as? AnnotationLocalEditorError { return "local:\(e)" }
    return error.localizedDescription
}
@MainActor func recordValue(_ value: Annotation?) -> Any {
    guard let value else { return NSNull() }
    return ["identity": savedIdentity(value), "fields": editable(value)]
}
@MainActor func currentInput(_ saved: Annotation, mutation: String) -> Annotation? {
    var value = saved
    switch mutation {
    case "locator":
        value.backendLocator = TextLocator(backend: .sefariaEmbedded, workKey: "Work7", position: .canonicalRef("Work7 9:9"))
    case "record":
        value.ckRecordId = "study.segment.v1." + String(repeating: "b", count: 64) + ".AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
    case "record_utf8": value.ckRecordId = "study.legacy.cafe\u{0301}"
    case "range": value.range = NSRange(location: 6, length: 1)
    case "diacritics": value.rangeDiacritics = NSRange(location: 7, length: 1)
    case "missing": return nil
    case "metadata":
        value = Annotation(id: saved.id, bkId: saved.bkId, contentId: saved.contentId,
            range: saved.range, rangeDiacritics: saved.rangeDiacritics,
            colorHex: "#654321", type: .underline, note: "fresh saved note", createdAt: 1700000100,
            context: "fresh canonical source 🪶", page: 99, part: 8, pageArb: "٩٩", partArb: "٨",
            tags: ["fresh"], ckRecordId: saved.ckRecordId, lastModified: 1700000200, backendLocator: saved.backendLocator)
    default: fatalError("unconfigured current-row input")
    }
    return value
}
@MainActor func mainThreadWitness() -> Bool { Thread.isMainThread }

@MainActor final class FixtureScene {
    static var active: FixtureScene?
    static let sharedReader = ReaderViewModel()
    let reader = FixtureScene.sharedReader
    let spec: FixtureSpec
    let saved: Annotation
    var tape: [String] = []
    var feedback: [String] = []
    var dismissals = 0
    var selections = 0
    var reloadSamples: [String] = []
    var refreshSamples: [String] = []
    var inspectorSamples: [String] = []
    var catalogStart: UInt64 = 0
    var capture = false
    var subscription: AnyCancellable?
    var notification: NSObjectProtocol?
    static let studyID = "study.segment.v1." + String(repeating: "a", count: 64) + ".AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"

    init(_ spec: FixtureSpec) {
        self.spec = spec
        saved = Annotation(id: spec.id, bkId: spec.book, contentId: spec.content,
            range: spec.range("range"), rangeDiacritics: spec.range("diacritics"),
            colorHex: "#123456", type: .highlight, note: "saved note", createdAt: 1700000010,
            context: "anchored source 👩🏽‍💻", page: 17, part: 3, pageArb: "١٧", partArb: "٣",
            tags: ["saved"], ckRecordId: spec.raw["initial_record"] as? String ?? (spec.study ? Self.studyID : "plain-record"),
            lastModified: 1700000030,
            backendLocator: TextLocator(backend: .sefariaEmbedded, workKey: "Work7", position: .canonicalRef("Work7 2:3")))
        let anchor = Annotation(id: 900, bkId: 7, contentId: 10, range: NSRange(location: 0, length: 1),
            rangeDiacritics: NSRange(location: 0, length: 1), colorHex: "#000000", type: .highlight,
            note: "anchor", createdAt: 1, context: "0", page: 1, part: 1)
        AnnotationStore.shared.configure([anchor, saved], outcomes: spec.mode == "retry" ? [.refusal] : [.success])
        AnnotationTreeBuilder.shared.configure(tree: spec.tree)
        FixtureProjectionInput.visibleIDs = spec.visible ? [spec.id] : []
        FixtureProjectionInput.builds = 0
        LibraryStudyAnnotationCatalog.shared.invalidate()
        _ = LibraryStudyAnnotationCatalog.shared.annotations(bookID: 7)
        _ = LibraryStudyAnnotationActions.projectedSegmentAnnotations(reader: reader)
        catalogStart = LibraryStudyAnnotationCatalog.shared.revision
        subscription = ReaderAnnotationRefreshCoordinator.shared.$revision.sink { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.capture else { return }
                self.tape.append("refresh")
                self.refreshSamples.append(self.catalogSample())
            }
        }
        notification = NotificationCenter.default.addObserver(forName: .torahInspectorNotesDidChange,
                                                               object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.capture else { return }
                self.tape.append("inspector")
                self.inspectorSamples.append(self.catalogSample())
            }
        }
    }
    func close() {
        capture = false
        subscription?.cancel(); subscription = nil
        if let notification { NotificationCenter.default.removeObserver(notification) }
        notification = nil
        Self.active = nil
    }
    func catalogSample() -> String {
        let delta = LibraryStudyAnnotationCatalog.shared.revision - catalogStart
        let row = LibraryStudyAnnotationCatalog.shared.annotations(bookID: 7).first { $0.id == spec.id }
        return "catalog:\(delta)|note:\(row.map { noteLabel($0.note) } ?? "<missing>")"
    }
    func viewport() -> [String: Any] {
        ["book": reader.currentBook?.id as Any? ?? NSNull(), "content": reader.currentContentId,
         "text": reader.contentText, "locator": reader.currentLocator?.persistenceKey as Any? ?? NSNull()]
    }
    func stored() -> Annotation {
        guard let row = AnnotationStore.shared.loadAnnotationById(spec.id) else { fatalError("fixture record disappeared") }
        return row
    }
    func activate() { Self.active = self; capture = true }
}

@main struct Main {
    @MainActor static func main() async throws {
        let out = URL(fileURLWithPath: CommandLine.arguments[1])
        let payload = try JSONSerialization.jsonObject(with: Data(contentsOf: out.appendingPathComponent("SCENARIOS.json"))) as! [String: Any]
        let specs = (payload["scenarios"] as! [[String: Any]]).map { FixtureSpec(raw: $0) }
        var rows: [[String: Any]] = []
        var setupErrors: [String] = []
        var completed: [String] = []
        var asyncEditorStarts = 0
        var churnSetup: [[String: Any]] = []

        func equals(_ actual: Any, _ expected: Any) -> Bool {
            guard let a = try? JSONSerialization.data(withJSONObject: [actual], options: [.sortedKeys]),
                  let b = try? JSONSerialization.data(withJSONObject: [expected], options: [.sortedKeys]) else { return false }
            return a == b
        }
        func record(_ spec: FixtureSpec, actual: [String: Any]) {
            let expected = spec.raw["expected"] as! [String: Any]
            let keys = spec.raw["expected_order"] as! [String]
            if Set(actual.keys) != Set(keys) { setupErrors.append("incomplete actual field inventory: " + spec.name) }
            for key in keys {
                let a = actual[key] ?? NSNull()
                let e = expected[key]!
                rows.append(["name": spec.name + "." + key, "actual": a, "expected": e, "passed": equals(a, e)])
            }
        }
        for spec in specs {
            await FixtureTasks.drain()
            let scene = FixtureScene(spec)
            await scene.reader.bookAnnotationsViewModel.loadBookAnnotations(bookId: 7)
            scene.activate()
            var actual: [String: Any] = [:]
            if spec.mode == "viewport" {
                var edited = scene.saved
                edited.note = "  edited body  "; edited.tags = ["alpha", "beta", "gamma"]
                edited.colorHex = "#AABBCC"; edited.type = .highlight
                switch spec.mutation {
                case "projected":
                    edited.range = NSRange(location: 4, length: 2)
                    edited.rangeDiacritics = NSRange(location: 4, length: 2)
                case "locator":
                    edited.backendLocator = TextLocator(backend: .sefariaEmbedded, workKey: "Different", position: .canonicalRef("Different 9"))
                case "range":
                    edited.rangeDiacritics = NSRange(location: 8, length: 1)
                default: break
                }
                var caught: Error?
                do { try scene.reader.updateAnnotation(edited) } catch { caught = error }
                actual["error_token"] = errorToken(caught)
                actual["store_requests"] = AnnotationStore.shared.requestSnapshot()
                actual["saved_fields"] = editable(scene.stored())
                actual["saved_identity"] = savedIdentity(scene.stored())
                actual["viewport"] = scene.viewport()
                actual["order"] = scene.tape
                actual["immediate_catalog_delta"] = LibraryStudyAnnotationCatalog.shared.revision - scene.catalogStart
                actual["reload_samples"] = scene.reloadSamples
                actual["refresh_samples"] = scene.refreshSamples
                actual["inspector_samples"] = scene.inspectorSamples
                await FixtureTasks.drain()
                actual["settled_saved_note"] = noteLabel(scene.stored().note)
            } else if spec.mode == "churn" {
                let model = scene.reader.bookAnnotationsViewModel
                let parent = OriginalReaderParent(viewModel: scene.reader)
                let book = OriginalBookView(viewModel: model, onSelect: { _ in scene.selections += 1 },
                                            onUpdate: parent.callback())
                guard let selected = model.filteredAnnotations.first(where: { $0.id == spec.id }) else {
                    setupErrors.append("original book list omitted churn input: " + spec.name)
                    scene.close(); continue
                }
                book.edit(ann: selected)
                let editor = OriginalSheet(annotation: selected, onSave: book.editorCallback(),
                    availability: FixtureAvailability(allowsPlainEditing: true))
                editor.noteText = "  edited body  "; editor.selectedColorHex = "#AABBCC"
                editor.isUnderline = false; editor.tagsText = " alpha، beta, ,gamma "
                scene.capture = false
                AnnotationStore.shared.replaceCurrentInput(id: spec.id, with: currentInput(scene.saved, mutation: spec.mutation))
                await FixtureTasks.drain()
                _ = LibraryStudyAnnotationCatalog.shared.annotations(bookID: 7)
                _ = LibraryStudyAnnotationActions.projectedSegmentAnnotations(reader: scene.reader)
                scene.catalogStart = LibraryStudyAnnotationCatalog.shared.revision
                let current = AnnotationStore.shared.loadAnnotationById(spec.id)
                churnSetup.append([
                    "name": spec.name, "captured_identity": savedIdentity(editor.annotation),
                    "current_record": recordValue(current),
                    "record_relation": ["canonical_equal": editor.annotation.ckRecordId == current?.ckRecordId,
                        "utf8_equal": editor.annotation.ckRecordId.map({ Array($0.utf8) }) == (current?.ckRecordId).map({ Array($0.utf8) })],
                    "original_scope_is_study": LibraryStudyAnnotationScope.isStudyRecord(editor.annotation.ckRecordId),
                    "original_scope_has_known_schema": editor.annotation.ckRecordId.flatMap(LibraryStudyAnnotationScope.init(recordID:)) != nil,
                ])
                scene.capture = true
                editor.invokeSave()
                actual["store_requests"] = AnnotationStore.shared.requestSnapshot()
                actual["stored_record"] = recordValue(AnnotationStore.shared.loadAnnotationById(spec.id))
                actual["editor_state"] = ["error": editor.operationErrorMessage as Any? ?? NSNull(),
                    "dismissals": scene.dismissals, "feedback": scene.feedback, "draft": editor.draft()]
                actual["order"] = scene.tape
                actual["immediate_effects"] = ["catalog_delta": LibraryStudyAnnotationCatalog.shared.revision - scene.catalogStart,
                    "reload_samples": scene.reloadSamples, "refresh_samples": scene.refreshSamples,
                    "inspector_samples": scene.inspectorSamples]
                if editor.asyncSaveTask != nil || editor.isSaving { asyncEditorStarts += 1 }
                await FixtureTasks.drain()
                actual["settled_catalog_record"] = recordValue(LibraryStudyAnnotationCatalog.shared.annotations(bookID: 7).first { $0.id == spec.id })
                actual["settled_list_record"] = recordValue(model.bookAnnotations.first { $0.id == spec.id })
            } else {
                let model = scene.reader.bookAnnotationsViewModel
                actual["preloaded_ids"] = model.bookAnnotations.map(\.stableId)
                let parent = OriginalReaderParent(viewModel: scene.reader)
                let book = OriginalBookView(viewModel: model, onSelect: { _ in scene.selections += 1 },
                                            onUpdate: spec.mode == "missing" ? nil : parent.callback())
                guard let selected = model.filteredAnnotations.first(where: { $0.id == spec.id }) else {
                    setupErrors.append("whole original book list omitted configured saved row: " + spec.name)
                    scene.close(); continue
                }
                book.edit(ann: selected)
                actual["selected_without_navigation"] = [
                    "id": book.edited?.id as Any? ?? NSNull(), "selections": scene.selections,
                    "content": scene.reader.currentContentId]
                let editor = OriginalSheet(annotation: selected, onSave: book.editorCallback(),
                    availability: FixtureAvailability(allowsPlainEditing: spec.mode != "policy"))
                editor.noteText = spec.empty ? " \n" : "  edited body  "
                editor.selectedColorHex = spec.empty ? "#101010" : "#AABBCC"
                editor.isUnderline = spec.empty
                editor.tagsText = " alpha، beta, ,gamma "
                editor.invokeSave()
                if spec.mode == "retry" {
                    actual["first_error"] = editor.operationErrorMessage as Any? ?? NSNull()
                    actual["first_dismissals"] = scene.dismissals
                    actual["first_store_requests"] = AnnotationStore.shared.requestSnapshot()
                    actual["first_saved_fields"] = editable(scene.stored())
                    actual["first_catalog_delta"] = LibraryStudyAnnotationCatalog.shared.revision - scene.catalogStart
                    actual["first_order"] = scene.tape
                    actual["first_draft"] = editor.draft()
                    editor.acknowledgeError()
                    actual["alert_clears_error"] = editor.operationErrorMessage == nil
                    AnnotationStore.shared.setOutcomes([.success])
                    editor.invokeSave()
                }
                actual["store_requests"] = AnnotationStore.shared.requestSnapshot()
                actual["saved_fields"] = editable(scene.stored())
                actual["saved_identity"] = savedIdentity(scene.stored())
                actual["viewport"] = scene.viewport()
                actual["dismissals"] = scene.dismissals
                actual["error"] = spec.mode == "missing"
                    ? (editor.operationErrorMessage?.isEmpty == false ? "present" : "<absent>")
                    : editor.operationErrorMessage as Any? ?? NSNull()
                actual["feedback"] = scene.feedback
                actual["order"] = scene.tape
                actual["immediate_catalog_delta"] = LibraryStudyAnnotationCatalog.shared.revision - scene.catalogStart
                let cached = LibraryStudyAnnotationCatalog.shared.annotations(bookID: 7).first { $0.id == spec.id }
                actual["immediate_cached_note"] = cached.map { noteLabel($0.note) } ?? "<missing>"
                let projected = LibraryStudyAnnotationActions.projectedSegmentAnnotations(reader: scene.reader)
                actual["immediate_projection"] = ["builds": FixtureProjectionInput.builds,
                                                   "notes": projected.map { noteLabel($0.note) }]
                actual["reload_samples"] = scene.reloadSamples
                actual["refresh_samples"] = scene.refreshSamples
                actual["inspector_samples"] = scene.inspectorSamples
                actual["draft"] = editor.draft()
                if editor.asyncSaveTask != nil || editor.isSaving { asyncEditorStarts += 1 }
                await FixtureTasks.drain()
                actual["settled_list"] = [
                    "book_note": model.bookAnnotations.first { $0.id == spec.id }.map { noteLabel($0.note) } ?? "<missing>",
                    "filtered_note": model.filteredAnnotations.first { $0.id == spec.id }.map { noteLabel($0.note) } ?? "<missing>",
                    "catalog_delta": LibraryStudyAnnotationCatalog.shared.revision - scene.catalogStart,
                ]
            }
            record(spec, actual: actual)
            completed.append(spec.name)
            scene.close()
        }
        await FixtureTasks.drain()
        let names = rows.compactMap { $0["name"] as? String }
        let requiredNames = payload["expected_product_names"] as! [String]
        let onMainThread = mainThreadWitness()
        let qValues: [(String, Any, Any)] = [
            ("main_actor_on_main_thread", onMainThread, true),
            ("fixed_unique_complete_product_inventory", names == requiredNames && Set(names).count == names.count, true),
            ("all_seventeen_scenarios_executed", completed.filter { name in specs.first { $0.name == name }?.mode != "churn" },
             specs.filter { $0.mode != "churn" }.map(\.name)),
            ("all_original_task_handles_joined", FixtureTasks.launched == FixtureTasks.joined, true),
            ("no_pending_original_task_handles", FixtureTasks.pending.count, 0),
            ("task_drain_errors_empty", FixtureTasks.errors, [String]()),
            ("fixture_ports_errors_empty", AnnotationStore.shared.portErrors, [String]()),
            ("original_scope_parser_accepts_fixture", LibraryStudyAnnotationScope(recordID: FixtureScene.studyID) != nil, true),
            ("no_async_editor_callback_was_started", asyncEditorStarts, 0),
            ("original_tree_and_fallback_paths_observed", AnnotationTreeBuilder.shared.observedBothPaths(), true),
            ("all_seven_saved_row_churn_inputs_observed", churnSetup, specs.filter { $0.mode == "churn" }.map { $0.raw["setup_expected"]! }),
        ]
        let qualification = qValues.map { name, actual, expected in
            ["name": name, "actual": actual, "expected": expected, "passed": equals(actual, expected)] as [String: Any]
        }
        setupErrors += FixtureTasks.errors + AnnotationStore.shared.portErrors
        let failed = rows.filter { $0["passed"] as? Bool != true }.count
        let qFailed = qualification.filter { $0["passed"] as? Bool != true }.count
        let report: [String: Any] = [
            "schema": "otz-reader-book-update-cases/1", "checks": rows,
            "passed": rows.count - failed, "failed": failed, "qualification": qualification,
            "setup_errors": setupErrors, "scenarios": completed,
            "task_observation": ["launched": FixtureTasks.launched, "joined": FixtureTasks.joined,
                                 "pending": FixtureTasks.pending.count],
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            .write(to: out.appendingPathComponent("CASES.json"))
        print("PRODUCT \(rows.count-failed) PASS / \(failed) FAIL; SETUP \(qualification.count-qFailed)/\(qualification.count)")
        if qFailed > 0 || !setupErrors.isEmpty { exit(2) }
        if failed > 0 { exit(1) }
    }
}
'''


def digest(data):
    return hashlib.sha256(data).hexdigest()


def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")


def same_json(a, b):
    return json.dumps(a, ensure_ascii=False, sort_keys=True, separators=(",", ":")) == json.dumps(
        b, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--source-ref", required=True)
    parser.add_argument("--swiftc", required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    root, out = args.root.resolve(), args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    report = {
        "schema": "otz-reader-book-update-result/1", "source_ref": args.source_ref,
        "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "prepare_only": args.prepare_only, "compile_exit": None, "run_exit": None,
        "product_passed": 0, "product_failed": 0, "qualification_passed": 0,
        "qualification_failed": 0, "behavior_qualified": False, "setup_errors": [], "steps": [],
    }
    manifest = {
        "schema": "otz-reader-book-update-inputs/1", "source_ref": args.source_ref,
        "inputs": [], "extractions": [], "declarations": [], "transformations": [], "generated": [],
        "boundaries": __doc__, "debug": "DEBUG undefined. Original debug-only log and UIKit smoke branches are not executed.",
    }

    def step(name, argv, timeout):
        at = time.monotonic()
        try:
            value = subprocess.run(argv, capture_output=True, timeout=timeout)
        except subprocess.TimeoutExpired as error:
            stdout, stderr = error.stdout or b"", error.stderr or b""
            (out / (name + ".stdout")).write_bytes(stdout)
            (out / (name + ".stderr")).write_bytes(stderr)
            report["steps"].append({"name": name, "argv": argv, "timed_out": True,
                "timeout_seconds": timeout, "seconds": time.monotonic() - at,
                "stdout_sha256": digest(stdout), "stderr_sha256": digest(stderr)})
            raise
        (out / (name + ".stdout")).write_bytes(value.stdout)
        (out / (name + ".stderr")).write_bytes(value.stderr)
        report["steps"].append({"name": name, "argv": argv, "timed_out": False,
            "exit": value.returncode, "timeout_seconds": timeout, "seconds": time.monotonic() - at,
            "stdout_sha256": digest(value.stdout), "stderr_sha256": digest(value.stderr)})
        return value

    try:
        sources = {}
        for path in INPUTS:
            raw = (root / path).read_bytes()
            destination = out / "inputs" / path
            destination.parent.mkdir(parents=True, exist_ok=True); destination.write_bytes(raw)
            sources[path] = raw.decode()
            manifest["inputs"].append({"path": path, "origin": str(root / path),
                "snapshot": str(destination.relative_to(out)), "bytes": len(raw),
                "sha256": digest(raw), "git_blob": blob(raw),
                "role": "whole_compiled_original" if path in WHOLE else
                        "complete_original_with_passive_task_observation" if path == BOOK_MODEL else
                        "original_extractor" if path == EXTRACTOR else
                        "contract_reference_only" if path in REFERENCES else "original_member_source"})
        raw = pathlib.Path(__file__).read_bytes()
        destination = out / "inputs" / RUNNER
        destination.parent.mkdir(parents=True, exist_ok=True); destination.write_bytes(raw)
        manifest["inputs"].append({"path": RUNNER, "origin": str(pathlib.Path(__file__).resolve()),
            "snapshot": str(destination.relative_to(out)), "bytes": len(raw), "sha256": digest(raw),
            "git_blob": blob(raw), "role": "new_dedicated_runner"})
        extract = runpy.run_path(str(out / "inputs" / EXTRACTOR),
                                run_name="_otz_original_extractor_definitions_only")["function"]

        def member(path, marker, name):
            if sources[path].count(marker) != 1:
                raise ValueError("Expected one original marker: " + name)
            value = extract(sources[path], marker)
            destination = out / "members" / (name + ".txt")
            destination.parent.mkdir(parents=True, exist_ok=True); destination.write_text(value)
            manifest["extractions"].append({"name": name, "source": path, "marker": marker,
                "snapshot": str(destination.relative_to(out)), "bytes": len(value.encode()),
                "sha256": digest(value.encode())})
            return value

        def declaration(path, line, name):
            if sources[path].splitlines().count(line) != 1:
                raise ValueError("Expected one original declaration: " + name)
            manifest["declarations"].append({"name": name, "source": path, "text": line,
                                             "sha256": digest(line.encode())})
            return line

        def replacement(original, needle, substitute, label, reason):
            if original.count(needle) != 1:
                raise ValueError("Unexpected observation/conditional marker count: " + label)
            changed = original.replace(needle, substitute)
            if changed.count(substitute) != 1 or changed.replace(substitute, needle) != original:
                raise ValueError("Source transformation failed whole inverse: " + label)
            manifest["transformations"].append({
                "name": label, "needle": needle, "replacement": substitute,
                "original_sha256": digest(original.encode()), "compiled_sha256": digest(changed.encode()),
                "inverse_exact": True, "qualification": reason})
            return changed

        parent = member(PARENT, "onUpdate: { updated in", "parent_saved_list_callback")
        book_save = member(BOOK, "onSave: { updated in", "book_editor_save_callback")
        book_update = member(BOOK, "    private func updateAnnotation(", "book_update_helper")
        book_edit = member(BOOK, "Button {\n                    editingAnnotation = ann", "book_context_edit")
        reader_update = member(READER, "    func updateAnnotation(", "reader_update")
        validator = member(READER, "    private func validateAnnotationTarget(", "reader_validator")
        sheet_save = member(SHEET, "    private func saveAnnotation()", "sheet_save")
        sheet_policy = member(SHEET, "    private var allowsPlainEditing:", "sheet_plain_policy")
        sheet_state = member(SHEET, "    private func nativeEditorStateWillChange()", "sheet_state_change")
        sheet_alert = member(SHEET, 'Button("OK", role: .cancel)', "sheet_alert_acknowledgement")
        creation_error = member(COORDINATOR, "enum AnnotationCreationError:", "annotation_creation_error")
        local_error = member(ERRORS, "enum AnnotationLocalEditorError:", "annotation_local_error")
        scope = member(IDENTITY, "struct LibraryStudyAnnotationScope:", "study_scope")
        catalog = member(STUDY, "@MainActor\n@Observable\nfinal class LibraryStudyAnnotationCatalog", "complete_study_catalog")
        projected = member(STUDY, "    static func projectedSegmentAnnotations(", "study_projected_cache_entry")
        update_projected = member(STUDY, "    static func updateProjected(", "study_update_projected")
        saved_update = member(STUDY, "    static func update(_ edited:", "study_saved_update")
        changed = member(STUDY, "    static func changed()", "study_changed")
        stale = member(STUDY, "    static func stale(", "study_stale")
        harakat = member(CLEANING, "    func removingHarakat(", "removing_harakat")
        book_select_decl = declaration(BOOK, "    let onSelect: (Annotation) -> Void", "book_select_callback")
        book_update_decl = declaration(BOOK, "    var onUpdate: ((Annotation) throws -> Void)? = nil", "book_update_callback")
        sheet_save_decl = declaration(SHEET, "    let onSave: (Annotation) throws -> Void", "sheet_save_callback")

        ios_block = """        #if os(iOS)
        if try LibraryStudyAnnotationActions.updateProjected(annotation, reader: self) {
            loadAnnotations()
            return
        }
        #endif"""
        reader_ios = replacement(reader_update, ios_block,
            ios_block.removeprefix("        #if os(iOS)\n").removesuffix("\n        #endif"),
            "selected_original_reader_ios_body",
            "Only the captured iOS conditional wrapper is selected for this macOS component; original body bytes remain exact.")
        policy_block = """        #if os(iOS) && canImport(AnytypeOriginalEditor) && !MAKTABAH_EXTENSION
        AnnotationOriginalEditorProductionEntry.qualificationOwnsEntry
            || annotation.id == nil || originalEditorAvailability.allowsPlainEditing
        #else
        true
        #endif"""
        policy_ios = replacement(sheet_policy, policy_block,
            "        AnnotationOriginalEditorProductionEntry.qualificationOwnsEntry\n"
            "            || annotation.id == nil || originalEditorAvailability.allowsPlainEditing",
            "selected_original_sheet_ios_policy",
            "Original iOS expression with explicit availability/qualification input ports. No SDK readiness or compiled-out native branch claim.")
        catalog_observed = replacement(catalog, "Task { @MainActor in self?.invalidate() }",
            'FixtureTasks.observe(Task { @MainActor in self?.invalidate() }, source: "study-catalog")',
            "passive_original_catalog_task_handle",
            "Retains the original generic Task handle. No additional Task, body, scheduling or cancellation implementation.")
        book_model_observed = replacement(sources[BOOK_MODEL],
            "Task {\n                    await self.loadBookAnnotations(bookId: id)\n                }",
            'FixtureTasks.observe(Task {\n                    await self.loadBookAnnotations(bookId: id)\n                }, source: "book-list")',
            "passive_original_book_list_task_handle",
            "Complete original model file; only the original observer Task handle is retained for Task.value completion.")
        original = ORIGINAL
        replacements = {
            "// __ORIGINAL_CREATION_ERROR__": creation_error,
            "// __ORIGINAL_LOCAL_ERROR__": local_error,
            "// __ORIGINAL_SCOPE__": scope,
            "// __ORIGINAL_REMOVING_HARAKAT__": harakat,
            "// __ORIGINAL_PROJECTED__": projected,
            "// __ORIGINAL_UPDATE_PROJECTED__": update_projected,
            "// __ORIGINAL_SAVED_UPDATE__": saved_update,
            "// __ORIGINAL_CHANGED__": changed,
            "// __ORIGINAL_STALE__": stale,
            "__ORIGINAL_PARENT_CALLBACK__": parent[parent.index("{"):],
            "// __ORIGINAL_BOOK_SELECT_DECLARATION__": book_select_decl,
            "// __ORIGINAL_BOOK_UPDATE_DECLARATION__": book_update_decl,
            "// __ORIGINAL_EDIT_BODY__": book_edit[book_edit.index("{") + 1:-1],
            "__ORIGINAL_BOOK_SAVE_CALLBACK__": book_save[book_save.index("{"):],
            "// __ORIGINAL_BOOK_UPDATE__": book_update,
            "// __ORIGINAL_SHEET_SAVE_DECLARATION__": sheet_save_decl,
            "// __ORIGINAL_PLAIN_POLICY__": policy_ios,
            "// __ORIGINAL_STATE_WILL_CHANGE__": sheet_state,
            "// __ORIGINAL_SAVE__": sheet_save,
            "// __ORIGINAL_ALERT_BODY__": sheet_alert[sheet_alert.index("{") + 1:-1],
        }
        for marker, value in replacements.items():
            if original.count(marker) != 1: raise ValueError("Original source placeholder mismatch: " + marker)
            original = original.replace(marker, value)
        generated = {
            "FixtureBoundaries.swift": BOUNDARIES.replace("// __ORIGINAL_READER_UPDATE__", reader_ios)
                .replace("// __ORIGINAL_READER_VALIDATOR__", validator),
            "OriginalMembers.swift": original,
            "OriginalStudyCatalog.swift": "import Combine\nimport Foundation\nimport Observation\n\n" + catalog_observed + "\n",
            "OriginalBookAnnotationsViewModel.swift": book_model_observed,
            "Driver.swift": DRIVER,
        }
        for name, content in generated.items():
            destination = out / name; destination.write_text(content)
            manifest["generated"].append({"path": name, "bytes": len(content.encode()), "sha256": digest(content.encode())})
        payload = {"scenarios": [dict(spec, expected_order=list(spec["expected"])) for spec in SCENARIOS],
                   "expected_product_names": EXPECTED, "expected_qualification_names": QUALIFICATION_NAMES}
        write_json(out / "SCENARIOS.json", payload)
        manifest["generated"].append({"path": "SCENARIOS.json", "bytes": (out / "SCENARIOS.json").stat().st_size,
                                      "sha256": digest((out / "SCENARIOS.json").read_bytes())})
        manifest["expected_product_names"] = EXPECTED
        manifest["expected_qualification_names"] = QUALIFICATION_NAMES
        manifest["expected_product_count"] = len(EXPECTED)
        manifest["expected_qualification_count"] = len(QUALIFICATION_NAMES)
        manifest["expected_values_sha256"] = digest(json.dumps(payload, ensure_ascii=False, sort_keys=True).encode())
        manifest["compiler_inputs"] = [str(out / "inputs" / name) for name in WHOLE] + [str(out / name) for name in generated]
        write_json(out / "INPUTS.json", manifest)
        write_json(out / "EXPECTED-INVENTORY.json", {"product": EXPECTED, "qualification": QUALIFICATION_NAMES,
            "product_count": len(EXPECTED), "qualification_count": len(QUALIFICATION_NAMES)})
        if args.prepare_only:
            report["status"] = "PREPARED_NO_COMPILER_OR_RUNTIME"
            report["wrapper_exit"] = 0
        else:
            if platform.system() != "Darwin":
                raise RuntimeError("Actual Apple Foundation/Combine required; preparation-only is portable")
            version = step("compiler-version", [args.swiftc, "--version"], 20)
            report.update(compiler_version=version.stdout.decode(errors="replace"),
                compiler_version_exit=version.returncode, compiler_sha256=digest(pathlib.Path(args.swiftc).read_bytes()),
                platform=platform.platform(), uname=list(platform.uname()))
            if version.returncode != 0: raise RuntimeError("Compiler version command failed")
            binary = out / "checks"
            command = [args.swiftc, "-j", "1", "-parse-as-library", "-swift-version", "6",
                "-strict-concurrency=complete", "-warnings-as-errors", "-module-name", "ReaderBookUpdateComponent",
                "-module-cache-path", str(out / "module-cache"), *manifest["compiler_inputs"], "-o", str(binary)]
            report["compile_command"] = command
            compiled = step("compile", command, 150); report["compile_exit"] = compiled.returncode
            if compiled.returncode != 0: raise RuntimeError("Compilation failed before behavioral execution")
            report["binary_sha256"] = digest(binary.read_bytes())
            command = [str(binary), str(out)]; report["run_command"] = command
            ran = step("runtime", command, 40); report["run_exit"] = ran.returncode
            case_path = out / "CASES.json"
            if not case_path.is_file(): raise RuntimeError("Runtime did not produce complete CASES.json")
            cases = json.loads(case_path.read_text())
            rows, qualification = cases["checks"], cases["qualification"]
            for label, records, names in (("product", rows, EXPECTED), ("qualification", qualification, QUALIFICATION_NAMES)):
                if [row["name"] for row in records] != names or len(set(names)) != len(names):
                    raise RuntimeError("Incomplete/duplicate/reordered " + label + " inventory")
                if any(type(row["passed"]) is not bool or row["passed"] != same_json(row["actual"], row["expected"]) for row in records):
                    raise RuntimeError("Incorrect " + label + " comparison verdict")
            fixed_expected = {spec["name"] + "." + key: value for spec in SCENARIOS for key, value in spec["expected"].items()}
            if any(not same_json(row["expected"], fixed_expected[row["name"]]) for row in rows):
                raise RuntimeError("Runtime expected values differ from frozen literal oracle inventory")
            passed = sum(row["passed"] for row in rows); failed = len(rows) - passed
            qp = sum(row["passed"] for row in qualification); qf = len(qualification) - qp
            if (cases["passed"], cases["failed"]) != (passed, failed):
                raise RuntimeError("Runtime counts disagree with complete evidence")
            report.update(product_passed=passed, product_failed=failed, qualification_passed=qp,
                          qualification_failed=qf, case_sha256=digest(case_path.read_bytes()),
                          task_observation=cases["task_observation"])
            report["setup_errors"].extend(cases["setup_errors"])
            if ran.returncode != (2 if qf or cases["setup_errors"] else 1 if failed else 0):
                raise RuntimeError("Actual child exit disagrees with the complete verdict")
            report["behavior_qualified"] = not qf and not cases["setup_errors"]
            report["wrapper_exit"] = 0 if report["behavior_qualified"] and not failed and ran.returncode == 0 else 1
    except Exception as error:
        report["setup_errors"].append(type(error).__name__ + ": " + str(error))
        report["wrapper_exit"] = 1
    report["source_unchanged_during_run"] = all(pathlib.Path(row["origin"]).is_file() and
        digest(pathlib.Path(row["origin"]).read_bytes()) == row["sha256"] for row in manifest["inputs"])
    if not report["source_unchanged_during_run"]:
        report["behavior_qualified"] = False; report["wrapper_exit"] = 1
        report["setup_errors"].append("Input bytes changed during execution")
    report["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    write_json(out / "RESULT.json", report)
    print(json.dumps({key: report[key] for key in ("prepare_only", "compile_exit", "run_exit", "product_passed",
        "product_failed", "qualification_passed", "qualification_failed", "behavior_qualified", "setup_errors", "wrapper_exit")}))
    return report["wrapper_exit"]


if __name__ == "__main__":
    sys.exit(main())
