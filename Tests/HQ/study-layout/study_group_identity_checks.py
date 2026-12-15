#!/usr/bin/env python3
"""Exercise provider group collisions using the Study controller and verbatim UI callbacks."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

import study_controller_source_identity_controls as controller_fixture
from export_study_host_selection_tests import declaration


STUDY = Path("Source/LibraryBackend/StudyLayout")
IDENTITY = Path("Source/ChavrusaText/SharedOriginal/TextProcessing/SourceTextIdentity.swift")

BOUNDARIES = r'''
struct Binding<Value> {
    let get: () -> Value
    let set: (Value) -> Void
    var wrappedValue: Value {
        get { get() }
        nonmutating set { set(newValue) }
    }
}

@MainActor struct Host {
    let viewModel: ReaderViewModel
    let model: LibraryStudyLayoutController
    var retry = 0
    init(_ model: LibraryStudyLayoutController, _ reader: ReaderViewModel) {
        self.model = model
        viewModel = reader
    }
    var below: [String] { belowSourceGroups }
    func toggle(_ group: LibraryStudyCommentaryGroup) -> Binding<Bool> { commentarySelection(for: group) }
    func move(_ id: String, by delta: Int) { moveGroup(id, by: delta, sourceKey: loadKey) }
__HOST__
}

@MainActor struct Pane {
    enum Side { case left, right, all }
    let side: Side
    let model: LibraryStudyLayoutController
    let reader: ReaderViewModel
    let selectedGroups: [String]
    let sourceIsCurrent = { true }
    private final class State {
        var followsSource = false
        var visibleSourceID: String?
    }
    private let state = State()
    var followsSource: Bool {
        get { state.followsSource }
        nonmutating set { state.followsSource = newValue }
    }
    var visibleSourceID: String? {
        get { state.visibleSourceID }
        nonmutating set { state.visibleSourceID = newValue }
    }
    var shown: [String] { groupIDs }
    init(_ side: Side, _ model: LibraryStudyLayoutController, _ reader: ReaderViewModel) {
        self.side = side
        self.model = model
        self.reader = reader
        selectedGroups = model.selectedGroupIDs(reader.studyLayoutPreferences)
    }
__PANE_ADAPTER__
__PANE__
}

@MainActor final class LinkedTexts {
    var links: [LibraryStudyLink]
    let model: LibraryStudyLayoutController
    let reader: ReaderViewModel
    var retry = 0
    private var snapshot: Snapshot?
    private var visiblePublications: [__LINK_KEY__: UUID] = [:]
    init(_ links: [LibraryStudyLink], _ model: LibraryStudyLayoutController, _ reader: ReaderViewModel) {
        self.links = links
        self.model = model
        self.reader = reader
    }
    func begin() { beginPublication(request) }
    var isCurrent: Bool { snapshot.map(isCurrent) ?? false }
    func show(_ link: LibraryStudyLink) {
        if let snapshot { setVisibility(true, for: link, publication: snapshot) }
    }
    func visible(_ link: LibraryStudyLink) -> Bool {
        snapshot.map { isVisible(link, publication: $0) } ?? false
    }
    func load(_ link: LibraryStudyLink) async {
        if let snapshot { await hydrate(link, publication: snapshot) }
    }
    func loaded(_ link: LibraryStudyLink) -> String? {
        snapshot?.loaded[__LINK_LOOKUP__]?.first?.sourceText
    }
__LINKED_TEXTS__
}
'''

CHECKS = r'''
import Foundation

@main struct Main {
    @MainActor static func main() async throws {
        let checks = Checks()
        let first = "sefaria|R\u{e9}sum\u{e9}"
        let second = "sefaria|Re\u{301}sume\u{301}"
        let other = "otzaria|book:2"
        let related = "otzaria|book:3"
        func keys(_ ids: [String]) -> [Data] { ids.map { Data($0.utf8) } }
        func link(_ groupID: String, _ title: String, commentary: Bool = true) -> LibraryStudyLink {
            // Providers can reuse an opaque link identifier across distinct groups.
            LibraryStudyLink(id: "relationship", groupID: groupID,
                source: .init(displayRef: title, category: commentary ? "commentary" : "other"),
                isCommentary: commentary)
        }
        let a = link(first, "Commentary 1"), b = link(second, "Commentary 2")
        let reader = checks.makeReader("abc")
        let model = LibraryStudyLayoutController()
        model.repository.graphLinks = [b, link(related, "A Related Text", commentary: false),
            a, link(other, "Commentary 3"), a]
        await model.load(reader)
        checks.check(first == second && !first.utf8.elementsEqual(second.utf8), "Swift normalizes the fixture pair")
        checks.check(keys(model.groups.map(\.id)) == keys([first, second, other, related]),
                     "preserves each group and the existing commentary/title order")
        checks.check(model.groups.map(\.count) == [2, 1, 1, 1], "counts only relationships in the exact group")
        checks.check(keys(model.selectedGroupIDs(reader.studyLayoutPreferences)) == keys([first, second, other]),
                     "default selects the first three commentary groups")
        reader.studyLayoutPreferences.selectedGroupIDs = []
        checks.check(model.selectedGroupIDs(reader.studyLayoutPreferences).isEmpty, "explicit clear persists an empty selection")

        let firstGroup = LibraryStudyCommentaryGroup(id: first, title: "Commentary 1",
                                                     category: "commentary", isCommentary: true, count: 2)
        let secondGroup = LibraryStudyCommentaryGroup(id: second, title: "Commentary 2",
                                                      category: "commentary", isCommentary: true, count: 1)
        let host = Host(model, reader)
        reader.studyLayoutPreferences.selectedGroupIDs = [first]
        checks.check(host.toggle(firstGroup).wrappedValue && !host.toggle(secondGroup).wrappedValue,
                     "a selected group does not check the other group's menu item")
        host.toggle(secondGroup).wrappedValue = true
        checks.check(keys(reader.studyLayoutPreferences.selectedGroupIDs ?? []) == keys([first, second]),
                     "adding the second group keeps the first one")
        reader.studyLayoutPreferences.selectedGroupIDs = [first, second, other]
        host.move(second, by: -1)
        checks.check(keys(reader.studyLayoutPreferences.selectedGroupIDs ?? []) == keys([second, first, other]),
                     "reorder starts at the requested group's exact index")
        host.toggle(secondGroup).wrappedValue = false
        checks.check(keys(reader.studyLayoutPreferences.selectedGroupIDs ?? []) == keys([first, other]),
                     "disabling one choice keeps the other group selected")

        reader.studyLayoutPreferences.selectedGroupIDs = [first, second]
        checks.check(keys(Pane(.left, model, reader).shown) == keys([second]),
                     "automatic left pane chooses the second selected group")
        reader.studyLayoutPreferences.selectedGroupIDs = [first, second, other]
        checks.check(keys(host.below) == keys([other]), "split panes leave the third group below the source")
        let pane = Pane(.right, model, reader)
        pane.choose(second)
        checks.check(reader.studyLayoutPreferences.rightGroupID.map { keys([$0]) } == keys([second]),
                     "the pane picker persists the exact selected group")
        let stale = Pane(.left, model, reader)
        reader.studyLayoutPreferences.selectedGroupIDs = [second, first, other]
        stale.choose(other)
        checks.check(reader.studyLayoutPreferences.leftGroupID == nil && !stale.followsSource,
                     "an old pane picker cannot write after the selected groups exchange order")

        let retained = host.toggle(secondGroup)
        model.repository.graphLinks = [a]
        model.retry()
        await model.load(reader)
        reader.studyLayoutPreferences.selectedGroupIDs = [second]
        checks.check(model.selectedGroupIDs(reader.studyLayoutPreferences).isEmpty,
                     "an unavailable saved group is not replaced by its canonical equivalent")
        retained.wrappedValue = false
        checks.check(keys(reader.studyLayoutPreferences.selectedGroupIDs ?? []) == keys([second]),
                     "a retained menu cannot change the selection after its exact group leaves")

        let independent = LinkedTexts([a, b], model, reader)
        independent.begin()
        independent.show(a)
        checks.check(independent.visible(a) && !independent.visible(b),
                     "two groups with the same relationship ID have independent visibility")
        independent.show(b)
        await independent.load(a)
        await independent.load(b)
        checks.check(independent.loaded(a).map { keys([$0]) } == keys([first])
                     && independent.loaded(b).map { keys([$0]) } == keys([second]),
                     "both bodies publish independently for the same relationship ID")
        let swapped = LinkedTexts([a], model, reader)
        swapped.begin()
        swapped.links = [b]
        checks.check(!swapped.isCurrent, "group change retires the old linked-text publication")

        let nextLocator = TextLocator(backend: checks.locator.backend, workKey: checks.locator.workKey,
                                      position: .legacyLine(2))
        let partialReader = checks.makeReader("def", locator: nextLocator)
        let partial = LibraryStudyLayoutController()
        let third = link(other, "Commentary 3")
        let extra = link(related, "A Related Text", commentary: false)
        partial.repository.graphLinks = [a, third, extra]
        partialReader.studyLayoutPreferences = .init(mode: .integrated, selectedGroupIDs: [first, second, other],
                                                     rightGroupID: second)
        await partial.load(partialReader)
        let partialHost = Host(partial, partialReader)
        checks.check(keys(partial.selectedGroupIDs(partialReader.studyLayoutPreferences)) == keys([first, other]),
                     "the current section omits the saved commentary unavailable here")
        partialHost.move(other, by: -1)
        checks.check(keys(partial.selectedGroupIDs(partialReader.studyLayoutPreferences)) == keys([other, first]),
                     "move earlier reorders the two visible choices")
        checks.check(keys(partialReader.studyLayoutPreferences.selectedGroupIDs ?? []) == keys([other, second, first]),
                     "reorder keeps the unavailable commentary in its saved slot")

        let saved = try JSONEncoder().encode(partialReader.studyLayoutPreferences)
        let reopenedReader = checks.makeReader("abc")
        reopenedReader.studyLayoutPreferences = try JSONDecoder().decode(LibraryStudyLayoutPreferences.self, from: saved)
        let reopened = LibraryStudyLayoutController()
        reopened.repository.graphLinks = [a, b, third, extra]
        await reopened.load(reopenedReader)
        checks.check(keys(reopened.selectedGroupIDs(reopenedReader.studyLayoutPreferences)) == keys([other, second, first]),
                     "reopening a section restores the saved commentary and reordered neighbors")
        checks.check(keys(Pane(.right, reopened, reopenedReader).shown) == keys([second]),
                     "the unavailable saved pane choice reappears in a section with that commentary")

        partialReader.studyLayoutPreferences.selectedGroupIDs = [first, second, other]
        let extraGroup = partial.groups.first { $0.id == related }!
        partialHost.toggle(extraGroup).wrappedValue = true
        checks.check(keys(partialReader.studyLayoutPreferences.selectedGroupIDs ?? []) == keys([first, second, other, related]),
                     "enabling a visible commentary keeps unavailable saved choices")
        partialReader.studyLayoutPreferences.selectedGroupIDs = [first, second, other]
        partialHost.toggle(firstGroup).wrappedValue = false
        checks.check(keys(partialReader.studyLayoutPreferences.selectedGroupIDs ?? []) == keys([second, other]),
                     "disabling a visible commentary preserves its unavailable byte-distinct sibling")
        partialReader.studyLayoutPreferences.selectedGroupIDs = [second, first, other]
        partialHost.move(first, by: -1)
        checks.check(keys(partialReader.studyLayoutPreferences.selectedGroupIDs ?? []) == keys([second, first, other]),
                     "a disabled move at the visible boundary cannot swap with a hidden choice")
        partialReader.studyLayoutPreferences.selectedGroupIDs = nil
        partialHost.move(other, by: -1)
        checks.check(keys(partialReader.studyLayoutPreferences.selectedGroupIDs ?? []) == keys([other, first]),
                     "reordering automatic defaults persists an explicit selection in that order")

        print("RESULT passed=\(checks.passed) failed=\(checks.failed)")
        if checks.failed > 0 { exit(1) }
    }
}
'''


def make_fixture():
    fixture = controller_fixture.FIXTURE
    preferences = declaration(fixture, "struct LibraryStudyLayoutPreferences {")
    return (fixture
            .replace(preferences, """
typealias LibraryReaderTextMode = ReaderTextMode
typealias LibraryTextSegment = Segment
""")
            .replace("var studyLayoutPreferences = LibraryStudyLayoutPreferences()",
                     "var studyLayoutPreferences = LibraryStudyLayoutPreferences(mode: .integrated)")
            .replace("    var currentLocator:", "    var studyLayoutAvailable = true\n    var currentLocator:")
            .replace("    let groupID:", "    let id: String\n    let groupID:")
            .replace("    var graphCalls = 0", "    var graphCalls = 0\n    var graphLinks: [LibraryStudyLink] = []")
            .replace("return LibraryStudyGraph()", "return LibraryStudyGraph(links: graphLinks)")
            .replace("    func invalidate() {}", """    func invalidate() {}
    func text(for link: LibraryStudyLink) async throws -> [LibraryTextSegment] {
        let locator = TextLocator(backend: .sefaria, workKey: link.groupID, position: .canonicalRef("1:1"))
        return [Segment(locator: locator, sourceText: link.groupID)]
    }"""))


def extract(source, markers):
    return "\n".join(declaration(source, marker) for marker in markers)


def make_boundaries(host, pane, linked):
    host_code = extract(host, ["    private var preferences:", "    private var selected:",
        "    private var belowSourceGroups:", "    private var loadKey:", "    private func moveGroup(",
        "    private func isCurrent(sourceKey:"])
    helper = "    private func commentarySelection("
    if helper in host:
        host_code += "\n" + declaration(host, helper)
    else:
        start = host.index("Toggle(isOn: Binding(") + len("Toggle(isOn: ")
        end = host.index(")) {", start) + 1
        host_code += "\n    private func commentarySelection(for group: LibraryStudyCommentaryGroup) -> Binding<Bool> {\n"
        host_code += "        return " + host[start:end] + "\n    }"
    pane_markers = ["    private var preferences:", "    private var rightGroup:",
                    "    private var groupIDs:", "    private var selection:"]
    if "    private var leftGroup:" in pane:
        pane_markers.append("    private var leftGroup:")
    pane_adapter = "    func choose(_ id: String) { selection.wrappedValue = "
    pane_adapter += "Data(id.utf8) }" if "Binding<Data>" in pane else "id }"
    link_markers = ["    private struct Request:", "    private struct Snapshot {",
                    "    private var request:", "    private func isCurrent(_ snapshot:",
                    "    private func isVisible(", "    private func setVisibility(",
                    "    private func beginPublication(", "    private func hydrate("]
    identity = "    private struct LinkIdentity:"
    if identity in linked:
        link_markers.insert(0, identity)
    return ("import Foundation\n" + BOUNDARIES.replace("__HOST__", host_code)
            .replace("__PANE__", extract(pane, pane_markers)).replace("__PANE_ADAPTER__", pane_adapter)
            .replace("__LINKED_TEXTS__", extract(linked, link_markers))
            .replace("__LINK_KEY__", "LinkIdentity" if identity in linked else "String")
            .replace("__LINK_LOOKUP__", "LinkIdentity(link)" if identity in linked else "link.id"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--swiftc", default="swiftc")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    paths = [STUDY / name for name in ("LibraryStudyLayoutController.swift", "LibraryStudyReaderHost.swift",
              "LibraryStudyCommentaryPane.swift", "LibraryStudyLinkedTexts.swift",
              "LibraryStudyLayoutPreferences.swift")] + [IDENTITY]
    inputs = {path: (args.root / path).read_bytes() for path in paths}
    controller, host, pane, linked, preferences, _ = [inputs[path].decode("utf-8") for path in paths]
    assert controller.startswith("#if os(iOS)\n") and controller.endswith("#endif\n")
    contents = {
        "Controller.swift": controller.removeprefix("#if os(iOS)\n").removesuffix("#endif\n"),
        "SourceTextIdentity.swift": inputs[IDENTITY].decode("utf-8"),
        "LibraryStudyLayoutPreferences.swift": preferences,
        "Fixture.swift": make_fixture(),
        "Boundaries.swift": make_boundaries(host, pane, linked),
        "Checks.swift": controller_fixture.CHECKS.split("@main struct Main", 1)[0] + CHECKS,
    }
    for name, value in contents.items():
        (output / name).write_text(value, encoding="utf-8")
    wiring = {
        "host_menu": "ForEach(model.groups, id: \\.byteID)" in host,
        "host_order": "id: \\.element.byteID" in host,
        "pane_picker": ".tag(group.byteID)" in pane and "Binding<Data>" in pane,
        "pane_follow": ".onChange(of: groupIDs.map { Data($0.utf8) })" in pane,
        "linked_rows": "ForEach(rows, id: \\.identity)" in linked,
    }
    binary = output / "study-group-identity"
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
               "-parse-as-library", *(str(output / name) for name in contents), "-o", str(binary)]
    compiled = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", timeout=120)
    (output / "compiler.log").write_text(compiled.stdout + compiled.stderr, encoding="utf-8")
    print(compiled.stdout + compiled.stderr, end="")
    summary = {"sources": {path.as_posix(): hashlib.sha256(data).hexdigest() for path, data in inputs.items()},
               "compiler_exit": compiled.returncode, "native_wiring_source_checks": wiring}
    if compiled.returncode == 0:
        run = subprocess.run([str(binary)], capture_output=True, text=True, encoding="utf-8", timeout=30)
        (output / "run.log").write_text(run.stdout + run.stderr, encoding="utf-8")
        print(run.stdout + run.stderr, end="")
        summary["run_exit"] = run.returncode
        summary["passed"] = sum(line.startswith("PASS ") for line in run.stdout.splitlines())
        summary["failed"] = sum(line.startswith("FAIL ") for line in run.stdout.splitlines())
    (output / "RESULT.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(summary))
    return compiled.returncode or summary["run_exit"] or int(not all(wiring.values()))


if __name__ == "__main__":
    raise SystemExit(main())
