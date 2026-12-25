#!/usr/bin/env python3
"""Exact original menu declarations in explicit headless UI ports."""
from pathlib import Path
import hashlib, json

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def declaration(text, marker):
    if text.count(marker) != 1:
        raise RuntimeError("Unambiguous source declaration required: " + marker)
    start = text.index(marker)
    opening = text.index("{", start)
    depth = 0
    for index in range(opening, len(text)):
        if text[index] == "{": depth += 1
        elif text[index] == "}":
            depth -= 1
            if not depth: return text[start:index + 1]
    raise RuntimeError("Incomplete original declaration: " + marker)

def make_shell(wrapper, annotation, binding_source, output, manifest, phase):
    text = wrapper.decode()
    start = text.index("    class Coordinator:")
    coordinator = text[start:]
    bindings = []
    def take(subject, marker, origin):
        value = declaration(subject, marker)
        bindings.append({"origin": origin, "marker": marker, "sha256": digest(value.encode()),
                         "bytes": len(value.encode()), "exact_bytes": True})
        return value
    has_annotation_owner = "private var annotationMenuSource:" in coordinator
    if phase not in ("baseline", "candidate") or not has_annotation_owner:
        raise RuntimeError("Current original annotation owner required")
    has_miniapps_lifetime = "private var miniAppsMenuLifetime:" in coordinator
    has_current_share = "private var pendingShareSource:" in coordinator
    if has_miniapps_lifetime != (phase == "candidate"):
        raise RuntimeError("Phase/source mismatch")
    parent = take(coordinator, "        var parent: iOSIbarotTextView {", "wrapper") if has_annotation_owner else "        var parent: iOSIbarotTextView"
    if not has_annotation_owner and parent + "\n" not in coordinator:
        raise RuntimeError("Original baseline parent declaration changed")
    generation = take(coordinator, "        var renderGeneration: Int = 0 {", "wrapper") if has_annotation_owner else "        var renderGeneration: Int = 0"
    if not has_annotation_owner and generation + "\n" not in coordinator:
        raise RuntimeError("Original baseline render generation changed")
    pieces = [parent, "        var currentRenderResult: ArabicRenderResult?", generation,
              "        private var lastSelectionChangeDate: Date?",
              take(coordinator, "        init(_ parent: iOSIbarotTextView)", "wrapper"),
              take(coordinator, "        func textViewDidChangeSelection(", "wrapper"),
              take(coordinator, "        func textView(\n            _ textView: UITextView,\n            primaryActionFor", "wrapper"),
              take(coordinator, "        func textView(\n            _ textView: UITextView,\n            editMenuForTextIn", "wrapper")]
    if has_annotation_owner:
        pieces += ["        private var annotationMenuSource: ReaderAnnotationMenuSource?",
                   "        private var annotationMenuSelection: NSRange?"]
        if has_miniapps_lifetime:
            lifetime_marker = "        private var miniAppsMenuLifetime: AnnotationLocalEditorLifetime?"
            if coordinator.count(lifetime_marker + "\n") != 1:
                raise RuntimeError("Original MiniApps menu lifetime declaration required")
            lifetime_field = coordinator[coordinator.index(lifetime_marker):].split("\n", 1)[0]
            pieces.append(lifetime_field)
            bindings.append({"origin": "wrapper", "marker": lifetime_marker, "sha256": digest(lifetime_field.encode()),
                             "bytes": len(lifetime_field.encode()), "exact_bytes": True})
        for marker in ["        fileprivate func retireAnnotationMenu(",
                       "        private func captureAnnotationMenu(",
                       "        private static func performAnnotationMenuAction("]:
            pieces.append(take(coordinator, marker, "wrapper"))
    if has_current_share:
        for marker in ["        private var miniAppsMenuRetirements: [AnyCancellable] = []",
                       "        private var shareMenuSource: OtzariaReaderStudyViewWitness?",
                       "        private var pendingShareSource: OtzariaReaderStudyViewWitness?"]:
            if coordinator.count(marker + "\n") != 1:
                raise RuntimeError("Original current lifecycle field required: " + marker)
            pieces.append(marker)
            bindings.append({"origin": "wrapper", "marker": marker,
                             "sha256": digest(marker.encode()), "bytes": len(marker.encode()),
                             "exact_bytes": True})
        for marker in ["        fileprivate func retirePendingShareSource(",
                       "        private func captureMiniAppsMenuLifetime(",
                       "        private func captureShareObservation(",
                       "        private static func sharePresenter(",
                       "        private static func sameShareLocator("]:
            pieces.append(take(coordinator, marker, "wrapper"))
    for marker in ["        private func buildExistingAnnotationMenuChildren(",
                   "        private func buildNewAnnotationMenuChildren("]:
        pieces.append(take(coordinator, marker, "wrapper"))
    custom = "        var currentRenderResult: ArabicRenderResult?\n"
    wire = ""
    if has_annotation_owner:
        custom += "        var invalidateAnnotationMenu: (() -> Void)?\n"
        custom += take(text[:start], "    override func didMoveToWindow()", "wrapper") + "\n"
        hook_marker = "        textView.invalidateAnnotationMenu = {"
        hook = take(text[:start], hook_marker, "wrapper")
        wire = "        let context = MenuContext(coordinator: coordinator)\n" + hook + "\n"
    name = "CandidateMenu" if phase == "candidate" else "BaselineMenu"
    parent_fields = ""
    if has_current_share:
        # No native owner is supplied by the original forty-four-case fixture.
        # The ORIGINAL capture guard must reject this absence; no successful
        # Share source/window/presentation is manufactured.
        parent_fields = """        var navigationManager: MenuNavigationOwner? { nil }
        var nativeRoutingSession: MenuRoutingSession? { nil }"""
        custom += "        var isRestoringScroll = false\n"
    present_share = """            private func presentShareSheet(content: String, from: UITextView, selectedRange: NSRange) {
                preconditionFailure("Unrelated share boundary must never execute")
            }"""
    if has_current_share:
        present_share = """            private func presentShareSheet(content: String, from: UITextView, selectedRange: NSRange,
                                           presenter: UIViewController, source: OtzariaReaderStudyViewWitness) {
                preconditionFailure("Unrelated share boundary must never execute")
            }"""
    source = """import Foundation
import Combine
// All lifecycle/UI/model calls are headless ports, never Apple UI acceptance.
@MainActor enum NAMESPACE {
    final class iOSCustomIbarotTextView: UITextView {
CUSTOM
    }
    struct iOSIbarotTextView {
        var viewModel: ReaderViewModel
PARENT_FIELDS
        var onAddAnnotation: ((NSRange, AnnotationMode, String, UIColor) -> Void)?
        var onTapAnnotation: ((Int64) -> Void)?
        @MainActor final class Coordinator {
DECLARATIONS
            private func shareContent(sourceText: String, sourceRange: NSRange) -> String? { nil }
PRESENT_SHARE
        }
    }
    struct MenuContext { let coordinator: iOSIbarotTextView.Coordinator }
    final class Harness: MenuHarness {
        let view: iOSCustomIbarotTextView
        let coordinator: iOSIbarotTextView.Coordinator
        var reader: ReaderViewModel { coordinator.parent.viewModel }
        var textView: UITextView { view }
        init(reader: ReaderViewModel, window: UIWindow, text: String, range: NSRange,
             mapping: @escaping (NSRange) -> NSRange?,
             add: ((NSRange, AnnotationMode, String, UIColor) -> Void)?, tap: ((Int64) -> Void)?) {
            view = iOSCustomIbarotTextView()
            view.window = window; view.text = text; view.selectedRange = range
            let rendered = ArabicRenderResult(sourceText: reader.contentText, map: mapping)
            view.currentRenderResult = rendered
            coordinator = .init(.init(viewModel: reader, onAddAnnotation: add, onTapAnnotation: tap))
            coordinator.currentRenderResult = rendered
            let textView = view
WIRE
        }
        func menu() -> UIMenu? {
            coordinator.textView(view, editMenuForTextIn: view.selectedRange, suggestedActions: [UIAction(title: "System") { _ in }])
        }
        func link(id: Int64) -> UIAction? {
            coordinator.textView(view, primaryActionFor: .init(content: .link(URL(string: "annotation://\\(id)")!)),
                                 defaultAction: UIAction(title: "Default") { _ in })
        }
        func normalLink() -> Bool {
            let original = UIAction(title: "Default") { _ in }
            return coordinator.textView(view, primaryActionFor: .init(content: .link(URL(string: "https://example.invalid/")!)),
                                        defaultAction: original) === original
        }
        func replace(reader: ReaderViewModel, add: ((NSRange, AnnotationMode, String, UIColor) -> Void)?,
                     tap: ((Int64) -> Void)?) {
            coordinator.parent = .init(viewModel: reader, onAddAnnotation: add, onTapAnnotation: tap)
        }
        func selectionChanged(_ range: NSRange) {
            view.selectedRange = range; coordinator.textViewDidChangeSelection(view)
        }
        func changeRenderGeneration() { coordinator.renderGeneration += 1 }
        func detachAndReattach() {
            let original = view.window; view.window = nil; view.didMoveToWindow()
            view.window = original; view.didMoveToWindow()
        }
    }
}
""".replace("NAMESPACE", name).replace("CUSTOM", custom).replace("DECLARATIONS", "\n\n".join(pieces)).replace("WIRE", wire).replace("PARENT_FIELDS", parent_fields).replace("PRESENT_SHARE", present_share)
    Path(output).write_text(source)
    result = {"phase": phase, "wrapper_sha256": digest(wrapper), "annotation_sha256": digest(annotation),
              "shell_sha256": digest(source.encode()), "declarations": bindings,
              "whole_original_ui_compiled": False, "headless_ui_ports": True}
    Path(manifest).write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    return result

def make_owners(annotation, binding_source, coordinator_source, output, manifest):
    a = annotation.decode(); b = binding_source.decode(); c = coordinator_source.decode()
    declarations = [
        ("Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift", declaration(a, "@MainActor\nfinal class ReaderAnnotationMenuSource")),
        ("Source/ChavrusaText/UIRoutingHost/Integration/MaayanotNativeComponentBinding.swift",
         declaration(b, "@MainActor final class MaayanotNativeComponentSourceObservation")),
        ("Source/Features/Annotations/Coordinator/AnnotationCoordinator.swift",
         declaration(c, "enum AnnotationCreationError:")),
    ]
    delete = declaration(a, "    func deleteAnnotation(id: Int64)")
    source = "import Foundation\nimport Combine\nimport OtzariaUIRouting\n\n"
    source += "\n\n".join(value for _, value in declarations)
    source += "\n\nextension ReaderViewModel {\n" + delete + "\n}\n"
    Path(output).write_text(source)
    result = {"source_sha256": digest(source.encode()), "exact_declarations": [
        {"origin": path, "bytes": len(value.encode()), "sha256": digest(value.encode())}
        for path, value in declarations] + [{"origin": "Reader+Annotation.deleteAnnotation",
                                            "bytes": len(delete.encode()), "sha256": digest(delete.encode())}]}
    Path(manifest).write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    return result

def make_current_helpers(witness_source, initial_source, output, manifest):
    """Exact original lifecycle closure; the unrelated async study API is not selected."""
    witness = declaration(witness_source.decode(),
                          "@MainActor\nfinal class OtzariaReaderStudyViewWitness")
    unrelated = declaration(witness, "    func revalidatedStudySnapshot()")
    offset = witness.index(unrelated)
    retained = witness[:offset] + witness[offset + len(unrelated):]
    assert retained[:offset] + unrelated + retained[offset:] == witness
    initial = declaration(initial_source.decode(),
                          "final class ReaderInitialContentSourceObservation:")
    source = "import Foundation\nimport Combine\n\n" + initial + "\n\n" + retained + "\n"
    Path(output).write_text(source)
    selected = [
        "    static func observePublishedReader(", "    static func sameBookIdentity(",
        "    private init(reader:", "    func observeRetirement(", "    func bindOriginalView(",
        "    func read<Value>(", "    func perform(", "    private func begin(",
        "    private func requireCurrent(", "    private func requirePublication(",
        "    func retire(", "    private static func sameBytes(",
        "    private static func sameOptionalBytes(", "    private static func validSelection("
    ]
    result = {
        "scope": "Original read-witness lifecycle closure before original absent-native-owner guard; no Share/native acceptance",
        "witness_source_sha256": digest(witness_source),
        "initial_source_sha256": digest(initial_source),
        "generated_sha256": digest(source.encode()),
        "original_initial_observation_sha256": digest(initial.encode()),
        "retained_witness_bytes_unchanged": True,
        "excluded_unselected_method": {"marker": "revalidatedStudySnapshot", "sha256": digest(unrelated.encode())},
        "original_members": [{"marker": marker,
                              "sha256": digest(declaration(witness, marker).encode()),
                              "bytes": len(declaration(witness, marker).encode()), "exact_bytes": True}
                             for marker in selected],
        "native_owner_ports": "nil; original captureShareObservation guard rejects",
        "presentation_port": "preconditionFailure if selected",
        "retirement": "original lifetime/observation and real Combine notifications",
        "study_capture": "declaration only; no study method selected"
    }
    Path(manifest).write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    return result
