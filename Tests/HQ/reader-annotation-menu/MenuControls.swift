import Foundation
import SQLite3

@MainActor final class MenuTrace {
    struct Add { let callback: String; let book: Int; let page: Int; let source: String; let range: NSRange; let mode: AnnotationMode }
    var adds: [Add] = []
    var edits: [(String, Int64)] = []
    var portErrors: [String] = []
}
@MainActor final class MenuRig {
    let root: URL
    let name: String
    let phase: String
    var fixture: LocalFixture
    let trace = MenuTrace()
    let reader: ReaderViewModel
    let scene = UIScene()
    let window: UIWindow
    let harness: any MenuHarness
    let selected: NSRange
    let originalText: String
    let existing: Bool
    var profileNumber = 0

    init(root: URL, name: String, phase: String, existing: Bool = false,
         source: String = "בראשית ברא אלהים שָׁלוֹם עולם",
         display: String? = nil, range: NSRange? = nil,
         mapping: ((NSRange) -> NSRange?)? = nil, projected: Bool = false) throws {
        self.root = root; self.name = name; self.phase = phase; self.existing = existing
        fixture = try LocalFixture(root: root, name: phase + "-" + name)
        originalText = source
        selected = range ?? (source as NSString).range(of: "בראשית")
        var row = fixture.annotation
        if projected { row.range = NSRange(location: 0, length: 6); row.rangeDiacritics = row.range }
        reader = ReaderViewModel(text: source, existing: existing ? row : nil)
        window = UIWindow(scene: scene)
        let capturedReader = reader
        let capturedTrace = trace
        let add = Self.addCallback(reader: capturedReader, trace: capturedTrace, label: "original")
        let tap = Self.tapCallback(trace: capturedTrace, label: "original")
        let mapping = mapping ?? { $0 }
        if phase == "baseline" {
            harness = BaselineMenu.Harness(reader: reader, window: window, text: display ?? source, range: selected,
                mapping: mapping, add: add, tap: tap)
        } else {
            harness = CandidateMenu.Harness(reader: reader, window: window, text: display ?? source, range: selected,
                mapping: mapping, add: add, tap: tap)
        }
        ReaderAnnotationRefreshCoordinator.shared.reset()
        CloudKitSyncManager.shared.resetObservation()
    }

    static func addCallback(reader: ReaderViewModel, trace: MenuTrace, label: String) -> (NSRange, AnnotationMode, String, UIColor) -> Void {
        return { range, mode, source, _ in
            do {
                guard let book = reader.currentBook else { throw LocalCheckFailure("missing fixture book") }
                trace.adds.append(.init(callback: label, book: book.id, page: reader.currentContentId,
                                       source: source, range: range, mode: mode))
                let row = Annotation(id: nil, bkId: book.id, contentId: reader.currentContentId,
                    range: range, rangeDiacritics: range, colorHex: "#123456", type: mode, note: nil,
                    createdAt: 1_700_000_002, context: (source as NSString).substring(with: range),
                    page: reader.currentPage ?? 0, part: reader.currentPart ?? 0,
                    tags: [], ckRecordId: UUID().uuidString, lastModified: nil, backendLocator: reader.currentLocator)
                _ = try reader.annotationStore.addAnnotation(row)
                reader.loadAnnotations()
                ReaderAnnotationRefreshCoordinator.shared.notifyAnnotationMutated()
            } catch { trace.portErrors.append(String(describing: error)); ReaderAnnotationRefreshCoordinator.shared.recordError(error) }
        }
    }
    static func tapCallback(trace: MenuTrace, label: String) -> (Int64) -> Void {
        { trace.edits.append((label, $0)) }
    }
    func action(_ operation: String) throws -> UIAction {
        if operation == "link" {
            guard let value = harness.link(id: fixture.annotation.id!) else { throw LocalCheckFailure("original annotation link absent") }
            return value
        }
        guard let menu = harness.menu() else { throw LocalCheckFailure("original menu absent") }
        let actions = flattened(menu)
        let result: UIAction?
        switch operation {
        case "add": result = actions.first { $0.image?.symbol == "underline" }
        case "highlight": result = actions.first { $0.image?.symbol == "circle.fill" }
        case "edit": result = actions.first { $0.image?.symbol == "square.and.pencil" }
        case "delete": result = actions.first { $0.attributes.contains(.destructive) }
        default: throw LocalCheckFailure("unknown operation")
        }
        guard let result else { throw LocalCheckFailure("original annotation action absent: " + operation) }
        return result
    }
    func replaceProfile() throws {
        profileNumber += 1
        fixture = try LocalFixture(root: root, name: phase + "-" + name + "-profile-" + String(profileNumber))
    }
    func replaceParent() {
        let replacement = ReaderViewModel(text: reader.contentText, existing: reader.existingForSelection)
        harness.replace(reader: replacement,
            add: Self.addCallback(reader: replacement, trace: trace, label: "replacement"),
            tap: Self.tapCallback(trace: trace, label: "replacement"))
    }
    func replaceCallbacksOnly() {
        harness.replace(reader: reader,
            add: Self.addCallback(reader: reader, trace: trace, label: "replacement"),
            tap: Self.tapCallback(trace: trace, label: "replacement"))
    }
    func mutate(_ kind: String) throws {
        switch kind {
        case "book": reader.currentBook = .init(id: 91, book: "שמות")
        case "page": reader.currentContentId = 77; reader.currentPage = 78
        case "profile": try replaceProfile()
        case "parent": replaceParent()
        case "book_aba":
            let original = reader.currentBook
            reader.currentBook = .init(id: 91, book: "שמות"); reader.currentBook = original
        case "page_aba":
            let original = reader.currentContentId
            reader.currentContentId = 77; reader.currentContentId = original
        case "selection_aba":
            harness.selectionChanged(NSRange(location: selected.location + 1, length: selected.length - 1))
            harness.selectionChanged(selected)
        case "render":
            harness.changeRenderGeneration()
        case "request":
            reader.contentLoadCoordinator.token = .init(id: UUID())
        case "window_aba":
            harness.detachAndReattach()
        case "scene_aba":
            scene.foreground = false
            NotificationCenter.default.post(name: UIScene.willDeactivateNotification, object: scene)
            scene.foreground = true
        case "appearance_aba":
            let original = MenuAppearance.shared.showHarakat
            MenuAppearance.shared.showHarakat = !original; MenuAppearance.shared.showHarakat = original
        case "backend_aba":
            let original = BackendCoordinator.shared.activeBackendID
            BackendCoordinator.shared.activeBackendID = .sefaria; BackendCoordinator.shared.activeBackendID = original
        case "row_store":
            var revised = fixture.annotation; revised.note = "new canonical note"
            try fixture.store.updateAnnotation(revised)
        case "row_raw":
            try fixture.db.execute(query: "UPDATE annotations SET note=? WHERE id=?;", parameters: ["raw new canonical note", fixture.annotation.id!])
        default: throw LocalCheckFailure("unknown mutation " + kind)
        }
    }
}
struct MenuCaseResult: Codable {
    let name: String
    let phase: String
    let status: String
    let assertions: Int
    let failure: String?
}
@MainActor final class MenuSuite {
    let root: URL
    var rows: [MenuCaseResult] = []
    var assertions = 0
    init(root: URL) { self.root = root }
    func verify(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        assertions += 1
        guard try condition() else { throw LocalCheckFailure(message) }
    }
    func run(_ name: String, phase: String, _ work: () throws -> Void) {
        let before = assertions
        do {
            MaayanotNativeSavedResultsGeometry.onNextRead = nil
            try work()
            try verify(OtzariaMiniAppsCoordinator.shared.calls == 0, "unrelated MiniApps action executed")
            rows.append(.init(name: name, phase: phase, status: "PASS", assertions: assertions - before, failure: nil))
        } catch {
            rows.append(.init(name: name, phase: phase, status: "FAIL", assertions: assertions - before, failure: String(describing: error)))
        }
        MaayanotNativeSavedResultsGeometry.onNextRead = nil
        AnnotationStore.shared.disconnect()
    }
    func reject(_ rig: MenuRig, action: UIAction) throws {
        let image = try rig.fixture.databaseImage()
        let cloud = CloudKitSyncManager.shared.observation
        action.invoke()
        try verify(rig.trace.adds.isEmpty && rig.trace.edits.isEmpty, "stale original menu dispatched a callback")
        try verify(try rig.fixture.databaseImage() == image, "stale original menu changed actual SQLite bytes")
        let after = CloudKitSyncManager.shared.observation
        try verify(after.uploads == cloud.uploads && after.trackPending == cloud.trackPending && after.deletes == cloud.deletes,
                   "stale original menu published a persistence/CloudKit callback")
        try verify(rig.trace.portErrors.isEmpty, "a callback was attempted and failed; rejection must precede callback")
    }
    func positiveAdd(_ rig: MenuRig, action: UIAction, expectedRange: NSRange, mode: AnnotationMode) throws {
        let before = try rig.fixture.scalar("SELECT COUNT(*) FROM annotations;")
        action.invoke()
        try verify(rig.trace.adds.count == 1, "expected one original add callback")
        let call = rig.trace.adds[0]
        try verify(call.callback == "original" && call.book == 28 && call.page == 2, "add used replacement owner")
        try verify(SourceTextIdentity.sameBytes(call.source, rig.originalText), "full original source bytes changed")
        try verify(call.range == expectedRange && call.mode == mode, "original mapped range/mode changed")
        try verify(try rig.fixture.scalar("SELECT COUNT(*) FROM annotations;") == before + 1, "actual Store insert not committed")
        let rows = try rig.fixture.repository.loadAllAnnotations()
        let saved = rows.first { $0.id != rig.fixture.annotation.id }
        try verify(saved != nil && saved?.range == expectedRange && saved?.bkId == 28 && saved?.contentId == 2,
                   "actual persisted original identity/range differs")
        try verify(saved.map { SourceTextIdentity.sameBytes($0.context, (rig.originalText as NSString).substring(with: expectedRange)) } == true,
                   "actual quote bytes differ")
        try verify(rig.trace.portErrors.isEmpty && ReaderAnnotationRefreshCoordinator.shared.errors.isEmpty,
                   "successful original COMMIT was converted to synthetic failure")
        try verify(ReaderAnnotationRefreshCoordinator.shared.mutations == 1, "original mutation publication missing")
    }
    func suite(phase: String) throws {
        run("valid_hebrew_add_original_store", phase: phase) {
            let rig = try MenuRig(root: root, name: "valid_hebrew_add_original_store", phase: phase)
            try positiveAdd(rig, action: rig.action("add"), expectedRange: rig.selected, mode: .underline)
        }
        run("valid_pointed_hebrew_highlight_exact_utf16", phase: phase) {
            let text = "שלום שָׁלוֹם עולם"
            let range = (text as NSString).range(of: "שָׁלוֹם")
            let rig = try MenuRig(root: root, name: "valid_pointed_hebrew_highlight_exact_utf16", phase: phase, source: text, range: range)
            try positiveAdd(rig, action: rig.action("highlight"), expectedRange: range, mode: .highlight)
        }
        run("valid_mapped_harakat_selection_original_mapper", phase: phase) {
            let text = "שָׁלוֹם"
            let range = NSRange(location: 0, length: (text as NSString).length)
            let rig = try MenuRig(root: root, name: "valid_mapped_harakat_selection_original_mapper", phase: phase,
                source: text, display: "שלום", range: NSRange(location: 0, length: 4), mapping: { _ in range })
            try positiveAdd(rig, action: rig.action("add"), expectedRange: range, mode: .underline)
        }
        for operation in ["edit", "link"] {
            let name = "valid_original_" + operation
            run(name, phase: phase) {
                let rig = try MenuRig(root: root, name: name, phase: phase, existing: true)
                let image = try rig.fixture.databaseImage()
                let action = try rig.action(operation); action.invoke()
                try verify(rig.trace.edits.count == 1 && rig.trace.edits[0].0 == "original"
                           && rig.trace.edits[0].1 == rig.fixture.annotation.id!, "original edit callback not preserved")
                try verify(try rig.fixture.databaseImage() == image, "opening original edit changed DB")
                try verify(ReaderAnnotationRefreshCoordinator.shared.errors.isEmpty, "valid original callback rejected")
            }
        }
        run("valid_original_delete_commit_publication", phase: phase) {
            let rig = try MenuRig(root: root, name: "valid_original_delete_commit_publication", phase: phase, existing: true)
            let action = try rig.action("delete"); action.invoke()
            try verify(try rig.fixture.repository.loadAnnotationById(rig.fixture.annotation.id!) == nil, "original row not deleted")
            try verify(ReaderAnnotationRefreshCoordinator.shared.mutations == 1, "delete publication missing")
            try verify(ReaderAnnotationRefreshCoordinator.shared.errors.isEmpty, "post-COMMIT retirement fabricated failure")
            try verify(CloudKitSyncManager.shared.observation.deletes == [rig.fixture.annotation.ckRecordId!], "delete original queue callback differs")
        }
        run("valid_coordinate_only_projection", phase: phase) {
            let rig = try MenuRig(root: root, name: "valid_coordinate_only_projection", phase: phase, existing: true, projected: true)
            let image = try rig.fixture.databaseImage(); let action = try rig.action("edit"); action.invoke()
            try verify(rig.trace.edits.count == 1, "coordinate-only original projection rejected")
            try verify(try rig.fixture.databaseImage() == image, "projection changed canonical row")
        }
        run("normal_link_keeps_original_default", phase: phase) {
            let rig = try MenuRig(root: root, name: "normal_link_keeps_original_default", phase: phase)
            try verify(rig.harness.normalLink(), "normal link default was replaced")
        }
        for operation in ["add", "edit", "delete"] {
            for mutation in ["book", "page", "profile", "parent"] {
                let name = "stale_" + operation + "_after_" + mutation
                run(name, phase: phase) {
                    let rig = try MenuRig(root: root, name: name, phase: phase, existing: operation != "add")
                    let action = try rig.action(operation); try rig.mutate(mutation); try reject(rig, action: action)
                }
            }
        }
        for mutation in ["book_aba", "page_aba", "selection_aba", "render", "request", "window_aba", "scene_aba", "appearance_aba", "backend_aba"] {
            let name = "stale_add_after_" + mutation
            run(name, phase: phase) {
                let rig = try MenuRig(root: root, name: name, phase: phase)
                let action = try rig.action("add"); try rig.mutate(mutation); try reject(rig, action: action)
            }
        }
        run("stale_primary_annotation_link_after_book", phase: phase) {
            let rig = try MenuRig(root: root, name: "stale_primary_annotation_link_after_book", phase: phase, existing: true)
            let action = try rig.action("link"); try rig.mutate("book"); try reject(rig, action: action)
        }
        for operation in ["add", "edit"] {
            let name = "same_reader_preserves_original_" + operation + "_callback"
            run(name, phase: phase) {
                let rig = try MenuRig(root: root, name: name, phase: phase, existing: operation != "add")
                let action = try rig.action(operation); rig.replaceCallbacksOnly()
                if operation == "add" { try positiveAdd(rig, action: action, expectedRange: rig.selected, mode: .underline) }
                else {
                    action.invoke()
                    try verify(rig.trace.edits.count == 1 && rig.trace.edits[0].0 == "original", "late current-parent callback replaced original")
                }
            }
        }
        run("canonical_equal_text_bytes_are_not_same_source", phase: phase) {
            let text = "é שָׁלוֹם"
            let rig = try MenuRig(root: root, name: "canonical_equal_text_bytes_are_not_same_source", phase: phase,
                source: text, range: NSRange(location: 0, length: 1))
            let action = try rig.action("add")
            rig.reader.contentText = "e\u{301} שָׁלוֹם"
            try verify(rig.reader.contentText == text, "control requires Swift canonical equality")
            try reject(rig, action: action)
        }
        for mutation in ["row_store", "row_raw"] {
            let name = "stale_existing_edit_after_" + mutation
            run(name, phase: phase) {
                let rig = try MenuRig(root: root, name: name, phase: phase, existing: true)
                let action = try rig.action("edit"); try rig.mutate(mutation); try reject(rig, action: action)
            }
        }
        for operation in ["add", "edit", "delete"] {
            let name = "retained_" + operation + "_action_is_single_use"
            run(name, phase: phase) {
                let rig = try MenuRig(root: root, name: name, phase: phase, existing: operation != "add")
                let action = try rig.action(operation); action.invoke()
                let image = try rig.fixture.databaseImage()
                let adds = rig.trace.adds.count, edits = rig.trace.edits.count
                let mutations = ReaderAnnotationRefreshCoordinator.shared.mutations
                let cloud = CloudKitSyncManager.shared.observation
                action.invoke()
                try verify(rig.trace.adds.count == adds && rig.trace.edits.count == edits, "duplicate dispatched another callback")
                try verify(try rig.fixture.databaseImage() == image, "duplicate changed actual SQLite bytes")
                try verify(ReaderAnnotationRefreshCoordinator.shared.mutations == mutations, "duplicate published another mutation")
                let after = CloudKitSyncManager.shared.observation
                try verify(after.uploads == cloud.uploads && after.deletes == cloud.deletes, "duplicate published a queue callback")
            }
        }
        run("reentrant_geometry_cannot_dispatch_same_action", phase: phase) {
            let rig = try MenuRig(root: root, name: "reentrant_geometry_cannot_dispatch_same_action", phase: phase)
            let action = try rig.action("add")
            MaayanotNativeSavedResultsGeometry.onNextRead = { action.invoke() }
            try reject(rig, action: action)
        }
        run("profile_retirement_inside_original_sqlite_lock", phase: phase) {
            let rig = try MenuRig(root: root, name: "profile_retirement_inside_original_sqlite_lock", phase: phase)
            let action = try rig.action("add")
            var newProfileImage: Data?
            var boundaryError: String?
            MaayanotNativeSavedResultsGeometry.onNextRead = {
                MaayanotNativeSavedResultsGeometry.onNextRead = {
                    do { try rig.replaceProfile(); newProfileImage = try rig.fixture.databaseImage() }
                    catch { boundaryError = String(describing: error) }
                }
            }
            action.invoke()
            try verify(boundaryError == nil, "profile transition boundary failed")
            try verify(newProfileImage != nil, "original validation never reached captured SQLite lock")
            try verify(rig.trace.adds.isEmpty, "profile retired inside original lock but callback dispatched")
            try verify(try rig.fixture.databaseImage() == newProfileImage, "new profile changed after old captured lock")
        }
    }
}
extension MenuSuite {
    // The original forty annotation cases and their unrelated-action assertion stay intact.
    // These four controls intentionally dispatch the existing MiniApps presentation port.
    private func runMiniApps(_ name: String, phase: String, _ work: () throws -> Void) {
        let before = assertions
        defer {
            OtzariaMiniAppsCoordinator.shared.calls = 0
            MaayanotNativeSavedResultsGeometry.onNextRead = nil
            AnnotationStore.shared.disconnect()
        }
        do {
            MaayanotNativeSavedResultsGeometry.onNextRead = nil
            try verify(OtzariaMiniAppsCoordinator.shared.calls == 0, "MiniApps control inherited another invocation")
            try work()
            rows.append(.init(name: name, phase: phase, status: "PASS", assertions: assertions - before, failure: nil))
        } catch {
            rows.append(.init(name: name, phase: phase, status: "FAIL", assertions: assertions - before, failure: String(describing: error)))
        }
    }

    private func miniAppsAction(_ rig: MenuRig) throws -> UIAction {
        guard let menu = rig.harness.menu(),
              let action = flattened(menu).first(where: {
                  $0.identifier == UIAction.Identifier("otzaria-reader-miniapps")
              }) else { throw LocalCheckFailure("original MiniApps action absent") }
        return action
    }

    func miniAppsSuite(phase: String) throws {
        runMiniApps("miniapps_unchanged_parent_dispatches_once", phase: phase) {
            let rig = try MenuRig(root: root, name: "miniapps_unchanged_parent_dispatches_once", phase: phase)
            let action = try miniAppsAction(rig)
            try verify(rig.harness.reader === rig.reader, "positive requires the original Reader object")
            let image = try rig.fixture.databaseImage()
            action.invoke()
            try verify(OtzariaMiniAppsCoordinator.shared.calls == 1, "current original MiniApps action did not dispatch exactly once")
            try verify(rig.trace.adds.isEmpty && rig.trace.edits.isEmpty && rig.trace.portErrors.isEmpty,
                       "MiniApps dispatch used an annotation callback")
            try verify(try rig.fixture.databaseImage() == image, "opening MiniApps changed actual SQLite bytes")
        }
        runMiniApps("miniapps_replaced_reader_same_bytes_refused", phase: phase) {
            let rig = try MenuRig(root: root, name: "miniapps_replaced_reader_same_bytes_refused", phase: phase)
            let action = try miniAppsAction(rig)
            rig.replaceParent()
            try verify(rig.harness.reader !== rig.reader, "negative requires a different Reader object")
            try verify(SourceTextIdentity.sameBytes(rig.harness.reader.contentText, rig.originalText),
                       "replacement must retain exactly the original source bytes")
            action.invoke()
            try verify(OtzariaMiniAppsCoordinator.shared.calls == 0, "retained action dispatched to a replacement Reader with equal bytes")
        }
        runMiniApps("miniapps_parent_aba_refused", phase: phase) {
            let rig = try MenuRig(root: root, name: "miniapps_parent_aba_refused", phase: phase)
            let action = try miniAppsAction(rig)
            rig.replaceParent()
            try verify(rig.harness.reader !== rig.reader, "ABA control never left the original Reader")
            rig.replaceCallbacksOnly()
            try verify(rig.harness.reader === rig.reader, "ABA control did not return to the original Reader")
            try verify(SourceTextIdentity.sameBytes(rig.harness.reader.contentText, rig.originalText),
                       "ABA control changed the original source bytes")
            action.invoke()
            try verify(OtzariaMiniAppsCoordinator.shared.calls == 0, "retired MiniApps menu revived after parent A-to-B-to-A")
        }
        runMiniApps("miniapps_valid_reader_without_annotation_connection", phase: phase) {
            let rig = try MenuRig(root: root, name: "miniapps_valid_reader_without_annotation_connection", phase: phase)
            let profile = rig.fixture.repository.dbURL
            try verify(profile != nil, "connection control requires an existing original profile")
            rig.fixture.store.disconnect()
            try verify(rig.fixture.repository.db == nil && rig.fixture.repository.syncPendingStore == nil,
                       "original Repository connection was not disconnected")
            try verify(rig.fixture.repository.dbURL == profile, "disconnect must preserve the original profile URL")
            let action = try miniAppsAction(rig)
            try verify(rig.harness.reader === rig.reader, "disconnected annotation Store changed the Reader owner")
            action.invoke()
            try verify(OtzariaMiniAppsCoordinator.shared.calls == 1, "valid MiniApps menu incorrectly required an annotation DB connection")
            try verify(rig.fixture.repository.db == nil && rig.fixture.repository.syncPendingStore == nil,
                       "MiniApps menu capture opened an annotation connection")
            try verify(rig.trace.adds.isEmpty && rig.trace.edits.isEmpty && rig.trace.portErrors.isEmpty,
                       "MiniApps dispatch attempted an annotation callback")
        }
    }
}

@main struct ReaderMenuMain {
    @MainActor static func main() throws {
        guard CommandLine.arguments.count == 2 else { throw LocalCheckFailure("owned root required") }
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = MenuSuite(root: root)
        try suite.suite(phase: "baseline")
        try suite.miniAppsSuite(phase: "baseline")
        try suite.suite(phase: "candidate")
        try suite.miniAppsSuite(phase: "candidate")
        AnnotationStore.shared.disconnect()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(suite.rows).write(to: root.appendingPathComponent("CASES.json"))
        let summaries = ["baseline", "candidate"].map { phase in
            let rows = suite.rows.filter { $0.phase == phase }
            return ["phase": phase, "passed": String(rows.filter { $0.status == "PASS" }.count),
                    "failed": String(rows.filter { $0.status != "PASS" }.count),
                    "assertions": String(rows.reduce(0) { $0 + $1.assertions })]
        }
        try encoder.encode(summaries).write(to: root.appendingPathComponent("SUMMARY.json"))
        print(String(data: try encoder.encode(summaries), encoding: .utf8)!)
        if suite.rows.contains(where: { $0.phase == "candidate" && $0.status != "PASS" }) { exit(1) }
    }
}
