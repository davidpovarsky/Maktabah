#!/usr/bin/env python3
"""Actual SwiftUI observation of original TOC structure/state methods.

This is a mounted macOS observation component, NOT the original iOS TOC list.
The original BookTOCViewModel, TOC/navigation models, tracker, normalization and
identity registry compile whole. String+Arabic's only cleaning dependency is the
verbatim original removingHarakat member; unrelated font/UI cleaning is excluded.
The registry singleton receives only a fresh
UserDefaults suite. No backend transport, book connection or shared database is
used; their host declarations fail immediately if an operation is attempted.

The original iOSTOCView state, onAppear/onDisappear/onChange chain, expansion,
cancellation, delayed scroll and manual expansion binding are extracted exactly.
A real NSHostingView runs that chain. The list and scroll endpoint are declared
receivers: the endpoint records an invocation, not measured pixels or visibility.
No claim of full iOSTOCView/iOS rendering, component routing or Native116 follows.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import time
import uuid

SOURCE_PATHS = [
    "Source/Features/Reader/iOS/Toolbar/iOSTOCView.swift",
    "Source/Features/Reader/ViewModel/BookTOCViewModel.swift",
    "Source/Features/Reader/Models/TOCNode.swift",
    "Source/Features/Reader/Models/TOC.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LegacyIdentityRegistry.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    "Source/ChavrusaText/Navigation/TOCReadingLocationTracker.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Core/TextProcessing/String+TextCleaning.swift",
    "Source/Core/Configuration/AppLogger.swift",
]


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def member(source: str, signature: str) -> str:
    assert source.count(signature) == 1, signature
    start = source.index(signature)
    opening = source.index("{", start)
    depth = 0
    for index in range(opening, len(source)):
        if source[index] == "{":
            depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise AssertionError("Unclosed original member: " + signature)


BOUNDARIES = r'''
import AppKit
import SwiftUI
import Foundation
import Observation

// None of these operations is part of a structure switch. Fail closed if a
// whole original source unexpectedly calls an excluded provider/storage path.
struct BookConnection: Sendable {}
actor TOCLoaderRefCount {
    init(connFactory: @escaping @Sendable () -> BookConnection) {}
    func acquire(book: BooksData) -> Task<[TOCNode], Error> {
        fatalError("Unqualified book loader was called")
    }
    func release(bookId: Int) { fatalError("Unqualified loader release was called") }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
        fatalError("Unqualified backend navigation was called")
    }
    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] {
        fatalError("Unqualified backend TOC was called")
    }
}
final class LegacyIdentitySharedDatabase: @unchecked Sendable {
    init(url: URL, mayMigrate: Bool, map: [String: Int], reverse: [Int: TextLocator], titles: [String: String]) throws {
        fatalError("Unqualified shared identity database was activated")
    }
    func id(for locator: TextLocator, title: String?) throws -> Int { fatalError("Unqualified shared database") }
    func register(title: String, for locator: TextLocator) throws { fatalError("Unqualified shared database") }
    func title(for locator: TextLocator) throws -> String? { fatalError("Unqualified shared database") }
    func title(for id: Int) throws -> String? { fatalError("Unqualified shared database") }
    func locator(for id: Int) throws -> TextLocator? { fatalError("Unqualified shared database") }
}

@MainActor final class ObservationProbe {
    struct Scroll { let row: ObjectIdentifier; let x: Double; let y: Double }
    var expanded: Set<ObjectIdentifier> = []
    var expandedPublications = 0
    var pending = false
    var appearances = 0
    var disappearances = 0
    var scrolls: [Scroll] = []
    var collapse: (() -> Void)?
}

// Explicit endpoint boundary. This shadows the imported name only in this
// component executable. The original method declaration/body stays verbatim;
// a recorded call is not a real ScrollViewProxy movement or pixel measurement.
@MainActor struct ScrollViewProxy {
    let probe: ObservationProbe
    func scrollTo(_ row: ObjectIdentifier, anchor: UnitPoint) {
        probe.scrolls.append(.init(row: row, x: anchor.x, y: anchor.y))
    }
}
@MainActor final class QueryDisappearanceBoundary {
    let probe: ObservationProbe
    init(_ probe: ObservationProbe) { self.probe = probe }
    func originalViewWillDisappear() { probe.disappearances += 1 }
}
@MainActor final class RoutingBoundary {
    func componentOwner(for destination: Int) -> ComponentOwnerBoundary? {
        fatalError("No native component routing session is installed in this observation component")
    }
}
@MainActor final class ComponentOwnerBoundary {
    func retirePresentation() { fatalError("Native component routing is outside this probe") }
}
enum MaktabahNativeTOCComponents { static let destination = 0 }
@Observable @MainActor final class SelectedLocation {
    var id: Int?
    init(_ id: Int?) { self.id = id }
}
'''

REGISTRY_DRAIN_INSPECTION = r'''
// Test-only queue observation appended in the same compilation unit so original
// private members keep their original access control and bodies. No user data
// or product source receives this extension. A gate after the original delay,
// followed by a serial sync, drains prior scheduled work without cancelling it.
struct RegistryFixtureState: Codable {
    let scheduled: Bool
    let mutation: UInt64
    let persisted: UInt64
    var isQuiescent: Bool { !scheduled && mutation == persisted }
}
extension LegacyIdentityRegistry {
    func fixtureDrainAndObservePersistence() -> RegistryFixtureState {
        let gate = DispatchSemaphore(value: 0)
        persistenceQueue.asyncAfter(deadline: .now() + persistenceDelay) { gate.signal() }
        gate.wait()
        persistenceQueue.sync {}
        return lock.synchronized {
            RegistryFixtureState(scheduled: persistenceScheduled,
                mutation: mutationGeneration, persisted: persistedGeneration)
        }
    }
}
'''

SURFACE_TEMPLATE = r'''
import Foundation
import SwiftUI

@MainActor struct OriginalObservationSurface: View {
    let tocViewModel: BookTOCViewModel
    let selectedId: Int?
    let probe: ObservationProbe
    let nativeQueryField: QueryDisappearanceBoundary
    let nativeRoutingSession: RoutingBoundary? = nil
__STATE__

    var body: some View {
        let proxy = ScrollViewProxy(probe: probe)
        Color.clear.frame(width: 160, height: 100)
__OBSERVERS__
            // Test-only readback of real SwiftUI state; these receivers never
            // mutate it or run an original callback on behalf of SwiftUI.
            .onChange(of: expandedPaths, initial: true) { _, value in
                probe.expanded = value
                probe.expandedPublications += 1
            }
            .onChange(of: selectionScrollTask == nil, initial: true) { _, value in
                probe.pending = !value
            }
            .onAppear {
                probe.appearances += 1
                probe.collapse = { userExpandedPaths.wrappedValue = [] }
            }
    }

__METHODS__
}

@MainActor struct OriginalObservationRoot: View {
    let model: BookTOCViewModel
    let selection: SelectedLocation
    let probe: ObservationProbe
    let query: QueryDisappearanceBoundary
    var body: some View {
        OriginalObservationSurface(tocViewModel: model, selectedId: selection.id,
            probe: probe, nativeQueryField: query)
    }
}
'''

DRIVER = r'''
import Foundation
import AppKit
import SwiftUI

@main @MainActor struct TOCStructureSelectionControls {
    struct Check: Codable { let group: String; let name: String; let passed: Bool }
    struct Evidence: Codable {
        let checks: [Check]
        let setupErrors: [String]
        let registryBeforeCleanup: RegistryFixtureState
        let registryAfterCleanup: RegistryFixtureState
        let cleanupDomainWasNil: Bool
        let cleanupDomainKeys: [String]
        let boundary: String
    }
    struct SetupError: Error { let message: String }
    static var checks: [Check] = []
    static var setupErrors: [String] = []
    static func check(_ group: String, _ name: String, _ value: Bool) {
        checks.append(.init(group: group, name: name, passed: value))
    }
    static func require(_ value: Bool, _ message: String) throws {
        if !value { throw SetupError(message: message) }
    }
    static func drain(_ seconds: TimeInterval) {
        let until = ProcessInfo.processInfo.systemUptime + seconds
        while ProcessInfo.processInfo.systemUptime < until {
            _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }
    }
    static func wait(_ predicate: () -> Bool, timeout: TimeInterval = 2) throws {
        let until = ProcessInfo.processInfo.systemUptime + timeout
        while !predicate(), ProcessInfo.processInfo.systemUptime < until { drain(0.01) }
        try require(predicate(), "Mounted SwiftUI component did not publish expected initial lifecycle/state")
    }
    static func locator(_ backend: BackendID, _ key: String, _ index: Int) -> TextLocator {
        .init(backend: backend, workKey: key,
            position: backend == .otzaria ? .legacyLine(index) : .canonicalRef("\(key) \(index)"))
    }
    static func structures(_ backend: BackendID, _ key: String) -> [LibraryNavigationStructure] {
        let selected = LibraryTOCNode(locator: locator(backend, key, 10), title: "בחירה מקורית 10", children: [])
        let other = LibraryTOCNode(locator: locator(backend, key, 20), title: "פריט אחר 20", children: [])
        return (1...3).map { index in
            .init(id: "structure-\(index)", title: "מבנה \(index)", nodes: [
                .init(locator: locator(backend, key, index), title: "הורה \(index)", children: [selected]),
                other
            ])
        }
    }
    static func owner(_ backend: BackendID, _ key: String) throws -> (BookTOCViewModel, Int, Int) {
        let model = BookTOCViewModel(connFactory: { BookConnection() })
        model.navigationStructures = structures(backend, key)
        model.selectStructure(id: "structure-1")
        let selected = try LegacyIdentityRegistry.shared.id(for: locator(backend, key, 10))
        let other = try LegacyIdentityRegistry.shared.id(for: locator(backend, key, 20))
        try require(model.findNodeById(selected) != nil && model.tocRanges.count == 3,
            "Original selectStructure did not establish the expected real model")
        return (model, selected, other)
    }
    static func path(_ model: BookTOCViewModel, _ id: Int) throws -> Set<ObjectIdentifier> {
        guard let node = model.findNodeById(id), let path = model.pathToNode(node) else {
            throw SetupError(message: "Original node/path lookup failed")
        }
        return Set(path.map(ObjectIdentifier.init))
    }
    @MainActor final class Mount {
        let selection: SelectedLocation
        let probe = ObservationProbe()
        let window: NSWindow
        let hosting: NSHostingView<OriginalObservationRoot>
        init(model: BookTOCViewModel, selected: Int?) {
            selection = SelectedLocation(selected)
            let query = QueryDisappearanceBoundary(probe)
            hosting = NSHostingView(rootView: .init(model: model, selection: selection, probe: probe, query: query))
            window = NSWindow(contentRect: .init(x: 0, y: 0, width: 180, height: 120),
                styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.alphaValue = 0.01
            window.contentView = hosting
            window.orderBack(nil) // Never make this fixture the key/front window.
            hosting.layoutSubtreeIfNeeded()
        }
        func unmount() {
            window.contentView = NSView()
            window.orderOut(nil)
            window.close()
        }
    }
    static func settledMount(_ model: BookTOCViewModel, _ selected: Int) throws -> Mount {
        let mount = Mount(model: model, selected: selected)
        let expected = try path(model, selected)
        try wait { mount.probe.appearances == 1 && mount.probe.expanded == expected }
        try wait { mount.probe.scrolls.count == 1 && !mount.probe.pending }
        return mount
    }
    static func group(_ name: String, _ body: () throws -> Void) {
        do { try body() }
        catch { setupErrors.append(name + ": " + String(describing: error)) }
    }
    static func main() {
        let suite = ProcessInfo.processInfo.environment["OTZ_TOC_FIXTURE_SUITE"]!
        guard suite.hasPrefix("org.otzaria.component.toc."),
              let defaults = UserDefaults(suiteName: suite), defaults.persistentDomain(forName: suite) == nil else {
            fatalError("The disposable identity suite must not already exist")
        }
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.accessory)

        for backend in BackendID.allCases {
            let g = "equal-count-rebuild-" + backend.rawValue
            group(g) {
                let (model, selected, _) = try owner(backend, g)
                var callbacks: [[LibraryNavigationItem]] = []
                model.onStructureChanged = { callbacks.append($0) }
                let mount = try settledMount(model, selected)
                defer { mount.unmount(); drain(0.03) }
                let oldRoots = model.tocNodes // Retain solely to prove identities differ without allocator reuse.
                let oldPath = try path(model, selected)
                let beforeCount = model.tocRanges.count
                let beforeScroll = mount.probe.scrolls.count
                model.selectStructure(id: "structure-2")
                let newPath = try path(model, selected)
                check(g, "original_structure_identifier_changed", model.selectedStructureID == "structure-2")
                check(g, "same_number_of_original_ranges", model.tocRanges.count == beforeCount)
                check(g, "same_selected_locator_has_same_real_registry_id", try LegacyIdentityRegistry.shared.id(for: locator(backend, g, 10)) == selected)
                check(g, "selected_input_is_unchanged", mount.selection.id == selected)
                check(g, "original_roots_have_new_object_identities", model.tocNodes.map(ObjectIdentifier.init) != oldRoots.map(ObjectIdentifier.init))
                check(g, "original_path_identity_changed", newPath != oldPath)
                check(g, "original_structure_callback_runs_once", callbacks.count == 1 && callbacks[0].count == 2)
                check(g, "original_callback_keeps_exact_leaf_locator", callbacks.first?.first?.locator == locator(backend, g, 10))
                drain(0.45)
                check(g, "swiftui_publishes_current_expansion_path", mount.probe.expanded == newPath)
                check(g, "stale_parent_identities_are_removed", mount.probe.expanded.isDisjoint(with: oldPath))
                check(g, "one_delayed_scroll_is_requested_for_current_selection", mount.probe.scrolls.count == beforeScroll + 1 && mount.probe.scrolls.last?.row == model.findNodeById(selected)?.rowIdentity)
                check(g, "scroll_keeps_original_center_anchor", mount.probe.scrolls.last?.x == 0.5 && mount.probe.scrolls.last?.y == 0.5)
                check(g, "original_pending_task_finishes", !mount.probe.pending)
                check(g, "component_state_was_not_remounted", mount.probe.appearances == 1 && mount.probe.disappearances == 0)
            }
        }

        group("unchanged-roots") {
            let g = "unchanged-roots"
            let (model, selected, _) = try owner(.otzaria, g)
            let mount = try settledMount(model, selected)
            defer { mount.unmount(); drain(0.03) }
            let roots = model.tocNodes.map(ObjectIdentifier.init)
            let scrolls = mount.probe.scrolls.count
            mount.probe.collapse?()
            try wait { mount.probe.expanded.isEmpty }
            model.selectStructure(id: "structure-1") // Original guard is a no-op.
            drain(0.4)
            check(g, "original_same_structure_keeps_root_objects", model.tocNodes.map(ObjectIdentifier.init) == roots)
            check(g, "unchanged_root_does_not_override_manual_collapse", mount.probe.expanded.isEmpty)
            check(g, "unchanged_values_do_not_request_another_scroll", mount.probe.scrolls.count == scrolls)
            check(g, "no_pending_task_after_noop", !mount.probe.pending)
        }

        group("same-roots-count-change") {
            let g = "same-roots-count-change"
            let (model, selected, _) = try owner(.otzaria, g)
            let mount = try settledMount(model, selected)
            defer { mount.unmount(); drain(0.03) }
            let roots = model.tocNodes
            let count = model.tocRanges.count
            let scrolls = mount.probe.scrolls.count
            mount.probe.collapse?()
            try wait { mount.probe.expanded.isEmpty }
            let extra = TOCNode(backendTitle: "נוסף", level: 2, sub: 0,
                id: try LegacyIdentityRegistry.shared.id(for: locator(.otzaria, g, 30)))
            extra.backendLocator = locator(.otzaria, g, 30)
            roots[0].children.append(extra)
            model.setTOCData(nodes: roots)
            let expected = try path(model, selected)
            drain(0.45)
            check(g, "root_identities_remain_exactly_unchanged", model.tocNodes.map(ObjectIdentifier.init) == roots.map(ObjectIdentifier.init))
            check(g, "original_setTOCData_rebuilds_changed_range_count", model.tocRanges.count == count + 1)
            check(g, "existing_count_observer_restores_expansion", mount.probe.expanded == expected)
            check(g, "existing_count_observer_requests_one_scroll", mount.probe.scrolls.count == scrolls + 1)
            check(g, "count_change_preserves_selection", mount.selection.id == selected && mount.probe.scrolls.last?.row == model.findNodeById(selected)?.rowIdentity)
            check(g, "pending_count_scroll_finishes", !mount.probe.pending)
        }

        group("selection-change") {
            let g = "selection-change"
            let (model, selected, other) = try owner(.sefaria, g)
            let mount = try settledMount(model, selected)
            defer { mount.unmount(); drain(0.03) }
            let roots = model.tocNodes.map(ObjectIdentifier.init)
            let scrolls = mount.probe.scrolls.count
            mount.selection.id = other
            drain(0.45)
            check(g, "selection_change_keeps_root_objects", model.tocNodes.map(ObjectIdentifier.init) == roots)
            check(g, "original_selection_observer_uses_new_path", mount.probe.expanded == (try path(model, other)))
            check(g, "original_selection_observer_requests_one_scroll", mount.probe.scrolls.count == scrolls + 1 && mount.probe.scrolls.last?.row == model.findNodeById(other)?.rowIdentity)
            check(g, "selection_change_finishes_pending_task", !mount.probe.pending)
        }

        group("rapid-selection-cancellation") {
            let g = "rapid-selection-cancellation"
            let (model, selected, other) = try owner(.sefariaEmbedded, g)
            let mount = try settledMount(model, selected)
            defer { mount.unmount(); drain(0.03) }
            let scrolls = mount.probe.scrolls.count
            mount.selection.id = other
            try wait { mount.probe.pending }
            mount.selection.id = selected
            drain(0.45)
            let requests = Array(mount.probe.scrolls.dropFirst(scrolls))
            check(g, "only_latest_original_task_scrolls", requests.count == 1 && requests.first?.row == model.findNodeById(selected)?.rowIdentity)
            check(g, "superseded_target_never_scrolls", !requests.contains(where: { $0.row == model.findNodeById(other)?.rowIdentity }))
            check(g, "latest_selected_path_remains_expanded", mount.probe.expanded == (try path(model, selected)))
            check(g, "latest_task_finishes", !mount.probe.pending)
        }

        group("manual-cancel") {
            let g = "manual-cancel"
            let (model, selected, other) = try owner(.otzaria, g)
            let mount = try settledMount(model, selected)
            defer { mount.unmount(); drain(0.03) }
            let scrolls = mount.probe.scrolls.count
            mount.selection.id = other
            try wait { mount.probe.pending }
            mount.probe.collapse?() // Executes the verbatim original binding setter.
            drain(0.45)
            check(g, "original_manual_binding_keeps_collapsed_state", mount.probe.expanded.isEmpty)
            check(g, "original_manual_binding_cancels_scroll", mount.probe.scrolls.count == scrolls)
            check(g, "manual_cancellation_clears_pending_state", !mount.probe.pending)
        }

        group("unmount-cancel") {
            let g = "unmount-cancel"
            let (model, selected, _) = try owner(.sefaria, g)
            let mount = Mount(model: model, selected: selected)
            try wait { mount.probe.appearances == 1 && mount.probe.pending }
            let before = mount.probe.scrolls.count
            check(g, "unmount_occurs_while_original_scroll_is_pending", before == 0)
            mount.unmount()
            drain(0.45)
            check(g, "real_swiftui_unmount_calls_original_disappearance_receiver", mount.probe.disappearances == 1)
            check(g, "original_disappearance_cancels_delayed_scroll", mount.probe.scrolls.count == 0)
        }

        LegacyIdentityRegistry.shared.flush()
        let beforeCleanup = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence()
        check("isolated-registry", "real_original_registry_persisted_only_fixture_suite",
            defaults.dictionary(forKey: "qualifiedLocatorSurrogates.v1")?.isEmpty == false)
        defaults.removePersistentDomain(forName: suite)
        let afterCleanup = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence()
        let remainingDomain = defaults.persistentDomain(forName: suite)
        check("isolated-registry", "original_registry_work_is_drained_before_and_after_cleanup",
            beforeCleanup.isQuiescent && afterCleanup.isQuiescent && beforeCleanup.mutation == afterCleanup.mutation)
        check("isolated-registry", "fixture_identity_suite_has_no_remaining_values", remainingDomain?.isEmpty != false)
        let evidence = Evidence(checks: checks, setupErrors: setupErrors,
            registryBeforeCleanup: beforeCleanup, registryAfterCleanup: afterCleanup,
            cleanupDomainWasNil: remainingDomain == nil, cleanupDomainKeys: Array((remainingDomain ?? [:]).keys).sorted(),
            boundary: "Real macOS SwiftUI observation/state and full original TOC/identity models; synthetic valid structure inputs; recording list/scroll endpoint; no iOS list, pixels, original component route, transport or shared database execution.")
        let data = try! JSONEncoder().encode(evidence)
        try! data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
        print(String(decoding: data, as: UTF8.self))
        exit(setupErrors.isEmpty && checks.allSatisfy(\.passed) ? 0 : 1)
    }
}
'''


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--swiftc", default="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc")
    args = parser.parse_args()
    repo, out = args.repo.resolve(), args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    generated = out / "generated"
    generated.mkdir()
    sources = {path: (repo / path).read_bytes() for path in SOURCE_PATHS}
    source = sources[SOURCE_PATHS[0]].decode()
    start = source.index("                        .onAppear {")
    last = "                        .onChange(of: selectedId) { _, _ in\n                            scrollSelected(proxy: proxy)\n                        }"
    assert source.count(last) == 1
    observers = source[start:source.index(last) + len(last)]
    assert ".onChange(of: tocViewModel.tocRanges.count)" in observers
    states = "\n".join(line for line in source.splitlines()
        if "@State private var expandedPaths:" in line or "@State private var selectionScrollTask:" in line)
    assert states.count("@State") == 2
    signatures = ["    private var selectedRowIdentity:", "    func computeExpandedPaths()", "    private var userExpandedPaths:",
        "    private func userTOCStateWillChange()", "    private func cancelPendingSelectionScroll()",
        "    private func scrollSelected(proxy:"]
    methods = "\n\n".join(member(source, signature) for signature in signatures)
    surface = SURFACE_TEMPLATE.replace("__STATE__", states).replace("__OBSERVERS__", observers).replace("__METHODS__", methods)
    compiled = []
    compiled_hashes = {}
    compiled_scopes = {}
    registry_before = "static let shared = LegacyIdentityRegistry()"
    registry_after = 'static let shared = LegacyIdentityRegistry(defaults: UserDefaults(suiteName: ProcessInfo.processInfo.environment["OTZ_TOC_FIXTURE_SUITE"]!)!)'
    for index, (path, raw) in enumerate(sources.items()):
        if index == 0:
            continue
        content = raw.decode()
        compiled_scopes[path] = "complete original file"
        if path.endswith("/LegacyIdentityRegistry.swift"):
            assert content.count(registry_before) == 1
            content = content.replace(registry_before, registry_after)
            assert content.replace(registry_after, registry_before).encode() == raw
            content += REGISTRY_DRAIN_INSPECTION
            assert content.removesuffix(REGISTRY_DRAIN_INSPECTION).replace(registry_after, registry_before).encode() == raw
            compiled_scopes[path] = "complete original file with reversible suite substitution and appended test-only queue-drain observation extension"
        if path.endswith("/String+TextCleaning.swift"):
            declaration = member(content, "    func removingHarakat()")
            content = "import Foundation\n\nextension String {\n" + declaration + "\n}\n"
            compiled_scopes[path] = "verbatim original removingHarakat member only; no font/UI cleaning execution"
        target = generated / f"{index:02d}-{Path(path).name}"
        target.write_text(content)
        compiled.append(str(target))
        compiled_hashes[path] = digest(target.read_bytes())
    for name, content in [("Boundaries.swift", BOUNDARIES), ("OriginalObservationSurface.swift", surface), ("Controls.swift", DRIVER)]:
        target = generated / name
        target.write_text(content)
        compiled.append(str(target))
    (out / "original-observers.swift.txt").write_text(observers)
    (out / "original-methods.swift.txt").write_text(methods)
    (out / "original-state.swift.txt").write_text(states)
    # Apple's executable mode depends on argv[0]; retain the swiftc symlink name.
    compiler = Path(args.swiftc).absolute()
    executable = out / "toc-structure-controls"
    command = [str(compiler), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete", "-module-cache-path", str(out / "module-cache"),
        "-parse-as-library", *compiled, "-o", str(executable)]
    manifest = {
        "created_at": time.time(), "platform": platform.platform(), "runner_sha256": digest(Path(__file__).read_bytes()),
        "original_sources": {path: digest(raw) for path, raw in sources.items()}, "compiled_original_sources": compiled_hashes,
        "compiled_source_scopes": compiled_scopes,
        "compiler_path": str(compiler), "compiler_sha256": digest(compiler.read_bytes()),
        "compiler_binary_path": str(compiler.resolve()),
        "compiler_version": subprocess.run([str(compiler), "--version"], text=True, capture_output=True, check=True).stdout,
        "compile_command": command,
        "boundaries_sha256": digest(BOUNDARIES.encode()), "surface_sha256": digest(surface.encode()),
        "driver_sha256": digest(DRIVER.encode()), "original_observers_sha256": digest(observers.encode()),
        "original_methods_sha256": digest(methods.encode()), "original_state_sha256": digest(states.encode()),
        "registry_substitution": {"before": registry_before, "after": registry_after, "exact_reverse_verified": True},
        "registry_drain_inspection_sha256": digest(REGISTRY_DRAIN_INSPECTION.encode()),
        "qualification": __doc__,
    }
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    start_time = time.monotonic()
    compilation = subprocess.run(command, capture_output=True, text=True, timeout=150)
    (out / "compile.stdout").write_text(compilation.stdout)
    (out / "compile.stderr").write_text(compilation.stderr)
    result = {"compile_exit": compilation.returncode, "runtime_exit": None, "checks": [], "setup_errors": [],
        "passed": 0, "failed": 0, "input_manifest_sha256": digest((out / "INPUTS.json").read_bytes())}
    if compilation.returncode == 0:
        # A foreign UI test may begin while this small compile is finishing.
        # Recheck before the NSHostingView fixture creates its nonkey window.
        process_rows = subprocess.run(["ps", "-axo", "pid,comm"], capture_output=True, text=True, check=True).stdout
        ui_processes = [line for line in process_rows.splitlines()[1:]
            if line.strip().split(None, 1) and (
                line.rsplit("/", 1)[-1].endswith("-Runner") or line.rsplit("/", 1)[-1] == "osascript")]
        (out / "runtime-admission.json").write_text(json.dumps({"observed_at": time.time(), "foreign_ui": ui_processes}, indent=2) + "\n")
        if ui_processes:
            result["setup_errors"].append("Runtime NOT_STARTED: a foreign UI automation process is active")
    if compilation.returncode == 0 and not result["setup_errors"]:
        environment = os.environ.copy()
        environment["OTZ_TOC_FIXTURE_SUITE"] = "org.otzaria.component.toc." + uuid.uuid4().hex
        result["registry_suite"] = environment["OTZ_TOC_FIXTURE_SUITE"]
        run = subprocess.run([str(executable), str(out / "cases.json")], env=environment, capture_output=True, text=True, timeout=90)
        (out / "runtime.stdout").write_text(run.stdout)
        (out / "runtime.stderr").write_text(run.stderr)
        result["runtime_exit"] = run.returncode
        if (out / "cases.json").exists():
            records = json.loads((out / "cases.json").read_text())
            result["checks"] = records["checks"]
            result["setup_errors"] = records["setupErrors"]
            result["passed"] = sum(item["passed"] is True for item in result["checks"])
            result["failed"] = sum(item["passed"] is not True for item in result["checks"])
        else:
            result["setup_errors"].append("Child did not produce the required cases.json receipt")
    result["source_inputs_unchanged_after"] = all((repo / p).read_bytes() == raw for p, raw in sources.items())
    result["elapsed_seconds"] = time.monotonic() - start_time
    result["runner_exit"] = 0 if (result["compile_exit"] == 0 and result["runtime_exit"] == 0
        and result["checks"] and result["failed"] == 0 and not result["setup_errors"]
        and result["source_inputs_unchanged_after"]) else 1
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({key: value for key, value in result.items() if key != "checks"}, indent=2))
    return result["runner_exit"]


if __name__ == "__main__":
    raise SystemExit(main())
