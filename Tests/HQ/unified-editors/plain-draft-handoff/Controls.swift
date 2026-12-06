@MainActor final class FixtureDraftBox {
    var text: String
    var color = "#000000"
    var underline = true
    var tags = "מקור"
    var permitsTransfer = true
    let window = UIWindow()
    let view: UITextView
    #if CANDIDATE
    let control = AnnotationOriginalEditorPlainDraftControl()
    #endif
    init(text: String) {
        self.text = text; view = UITextView(text: text); view.window = window
        #if CANDIDATE
        control.attach(view, id: UUID())
        #endif
    }
    func draft() -> AnnotationOriginalEditorEntryDraft {
        #if CANDIDATE
        .init(text: text, nativeText: view.text, nativeEditorIsMounted: view.window != nil,
              selectedColorHex: color, isUnderline: underline, tagsText: tags,
              allowsPlainDraftTransfer: permitsTransfer)
        #else
        .init(text: text, nativeText: view.text, nativeEditorIsMounted: view.window != nil,
              selectedColorHex: color, isUnderline: underline, tagsText: tags)
        #endif
    }
    func edit(_ value: String) {
        #if CANDIDATE
        control.sourceWillChange()
        #endif
        text = value; view.text = value
    }
}
@MainActor final class FixtureContext {
    let annotation: Annotation
    let plan: FixtureReadPlan
    let workspace: StudyWorkspaceNavigationAdapter
    let box: FixtureDraftBox
    let entry: FixtureOriginalEntry
    let capturedOwner: StudyWorkspaceMappingObservation
    #if CANDIDATE
    lazy var admission = FixtureModalAdmission(control: box.control, view: box.view)
    #endif
    init(saved: String = "מקור שמור", rich: String? = nil, opaque: Bool = false) {
        var annotation = Annotation(); annotation.note = saved
        self.annotation = annotation
        let workspace = StudyWorkspaceNavigationAdapter()
        self.workspace = workspace
        let uuid = UUID(uuidString: annotation.ckRecordId!)!
        var document: TorahAnnotationEnvelopeDocument?
        var version: AnnotationExchangeVersion?
        if let rich {
            version = .init()
            document = .supported(.init(annotationUUID: uuid,
                richBody: .init(format: rich, formatVersion: 1, bytes: Data("**תוכן עשיר**".utf8))),
                Data([0x00,0xff,0x7b,0x81]))
        }
        if opaque { document = .unsupported(Data([0xff,0x00,0x91])) }
        plan = FixtureReadPlan(snapshot: .init(annotation: annotation, annotationUUID: uuid,
            databaseURL: URL(fileURLWithPath: "/fixture-only/owned-note.sqlite"), revision: 3,
            document: document, source: .init(annotationUUID: uuid), version: version, sessionID: UUID()))
        let box = FixtureDraftBox(text: saved)
        self.box = box
        entry = FixtureOriginalEntry(annotation: annotation, draft: { [box] in box.draft() })
        #if CANDIDATE
        entry.plainDraftControl = box.control
        #endif
        capturedOwner = workspace.mappingOwnershipObservation()!
        AnnotationStore.shared.reset(plan)
    }
    func inspectAndEdit(_ text: String) async {
        await entry.inspect(); box.edit(text)
    }
    var request: AnnotationEditorViewRequest {
        #if CANDIDATE
        .init(annotation: annotation, workspace: workspace, owner: capturedOwner,
              inspected: entry.inspected, isReady: entry.availability.allowsExpansion,
              mode: .fullScreen, validateSavedDraft: { [box, annotation] in try box.draft().requireUnchanged(annotation) },
              captureFirstSaveDraft: nil, savedPlainDraft: entry.input)
        #else
        .init(annotation: annotation, workspace: workspace, owner: capturedOwner,
              inspected: entry.inspected, isReady: entry.availability.allowsExpansion,
              mode: .fullScreen, validateSavedDraft: { [box, annotation] in try box.draft().requireUnchanged(annotation) })
        #endif
    }
}
#if CANDIDATE
extension NotebookAnnotationRestoredDraftSession {
    fileprivate var fixtureModel: NotebookAnnotationEditorPresentation { model }
}
@MainActor private struct FixtureTransformFactory: AnnotationEditorDraftFactory {
    let editor = AnnotationEditorKind.notebook
    let original: any AnnotationEditorDraftFactory
    let change: @MainActor (NotebookAnnotationEditorPresentation) throws -> Void
    func open(restoring draft: AnnotationEditorDraft) async throws -> any AnnotationEditorDraftSession {
        let candidate = try await original.open(restoring: draft)
        guard let candidate = candidate as? NotebookAnnotationRestoredDraftSession else { throw FixtureError.refused }
        do { try change(candidate.fixtureModel); return candidate }
        catch { candidate.retire(); throw error }
    }
}
#endif

@MainActor enum Check {
    static var assertions = 0
    static var failures: [String] = []
    static func that(_ condition: @autoclosure () -> Bool, _ message: String) {
        assertions += 1
        if !condition() { failures.append(message) }
    }
    static func wait(_ condition: @escaping @MainActor () -> Bool) async throws {
        let end = Date().addingTimeInterval(5)
        while !condition() {
            if Date() > end { throw FixtureError.noPendingRead }
            try await Task.sleep(for: .milliseconds(1))
        }
    }
    static func rejects(_ operation: @MainActor () async throws -> Void, _ message: String) async {
        do { try await operation(); that(false, message) }
        catch { that(true, message) }
    }
    static func noWrite(_ c: FixtureContext) {
        that(c.plan.prepareCount == 0 && c.plan.saveCount == 0, "no canonical prepare or write")
        that(AnnotationStore.shared.sessions.allSatisfy { $0.annotationUUID == c.plan.snapshot.annotationUUID },
             "all local owners retain original document identity")
    }
}

@MainActor @main struct PlainDraftControls {
    static func main() async {
        let name = CommandLine.arguments.dropFirst().first ?? ""
        var status = "PASS"; var errorText: String?
        do {
            if name.hasPrefix("matched_") { try await matched(name) }
            else {
                #if CANDIDATE
                try await candidate(name)
                #else
                throw FixtureError.refused
                #endif
            }
            if !Check.failures.isEmpty { status = "FAIL" }
        } catch { status = "ERROR"; errorText = String(describing: error) }
        var result: [String: Any] = ["case":name,"status":status,"assertions":Check.assertions,
                                     "failures":Check.failures,"completed":status != "ERROR"]
        if let errorText { result["error"] = errorText }
        print(String(data: try! JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), encoding: .utf8)!)
        exit(status == "PASS" ? 0 : 1)
    }

    static func matched(_ name: String) async throws {
        let rich = name == "matched_guard_rich" ? "markdown" : nil
        let c = FixtureContext(rich: rich, opaque: name == "matched_guard_opaque")
        let texts = ["matched_dirty_hebrew":"שָׁלוֹם וּבְרָכָה",
                     "matched_dirty_unicode":"e\u{301} אֱמֶת",
                     "matched_dirty_empty":"",
                     "matched_dirty_whitespace":" \n\t ",
                     "matched_dirty_large":String(repeating:"בראשית ",count:2_000),
                     "matched_dirty_emoji":"👨‍👩‍👧‍👦 שלום",
                     "matched_dirty_selection":"א ב ג ד",
                     "matched_dirty_multiline":"א\nSecond\nב"]
        await c.inspectAndEdit(texts[name] ?? "טיוטה שלא נשמרה")
        Check.that(c.plan.readCount == 1, "one original inspection read")
        Check.noWrite(c)
        let shouldOffer = name.hasPrefix("matched_dirty_")
        if shouldOffer { Check.that(c.entry.inspected != nil, "original saved snapshot retained") }
        switch name {
        case "matched_guard_style": c.box.color = "#ff00aa"
        case "matched_guard_tags": c.box.tags = "תג אחר"
        case "matched_guard_unmounted": c.box.view.window = nil
        case "matched_guard_native_mismatch": c.box.view.text = "another native buffer"
        case "matched_guard_not_ready": c.entry.availability = .checking
        case "matched_guard_retired_owner": c.workspace.invalidate("retire")
        default: break
        }
        let availability = NotebookAnnotationViewFactory().availability(for: c.request)
        Check.that((availability == .available) == shouldOffer,
                   shouldOffer ? "supported dirty plain draft is offered" : "unsupported original source is refused")
    }

    #if CANDIDATE
    static func prepared(_ c: FixtureContext) throws -> (AnnotationEditorPreparedDraftSwitch, AnnotationEditorDraftSwitch) {
        let prepared = try NotebookAnnotationViewFactory().prepareSavedPlainDraftHandoff(for: c.request)
        return (prepared, AnnotationEditorDraftSwitch(current: prepared.source))
    }
    static func publish(_ c: FixtureContext, _ opened: any AnnotationEditorDraftSession) throws {
        guard let target = opened as? NotebookAnnotationRestoredDraftSession else { throw FixtureError.refused }
        Check.that(c.box.control.isLocked && !c.box.view.isEditable, "outgoing input remains locked before admission")
        Check.that(target.fixtureModel.session.configuration.isReadOnly, "target frozen before admission")
        try c.admission.admit(.init { target.presentation.content })
    }
    static func verifySuccess(_ c: FixtureContext, _ coordinator: AnnotationEditorDraftSwitch, bytes: Data) throws {
        guard let target = coordinator.current as? NotebookAnnotationRestoredDraftSession,
              let document = target.fixtureModel.session.document else { throw FixtureError.refused }
        let model = target.fixtureModel
        Check.that(Data(model.session.source.utf8) == bytes, "complete source bytes restored")
        Check.that(document.documentID == c.annotation.ckRecordId, "saved document identity unchanged")
        Check.that(document.revision == NotebookAnnotationProjection.revision(c.entry.inspected!), "original saved revision unchanged")
        Check.that(document.opaqueState == c.plan.snapshot.source.canonicalBytes, "opaque saved baseline unchanged")
        Check.that(model.session.draft == nil && model.session.pendingCreationOperationID == nil, "no unsaved new-note identity or creation")
        Check.that(model.session.pendingSaveOperationID == nil, "no implicit save operation")
        Check.that(model.session.controller.sourceSelection == c.box.view.selectedRange, "original UTF16 selection restored")
        Check.that(!model.session.configuration.isReadOnly && model.session.canSave, "original explicit Save is available after admission")
        Check.that(c.box.control.isLocked && !c.box.view.isEditable, "retired quick draft cannot edit after success")
        Check.that(c.entry.inspection?.isCurrent == true, "target admission does not retire original inspection")
        Check.that(c.admission.originalEditorModal != nil, "exact prepared full-screen modal remains retained")
        Check.noWrite(c)
    }
    static func candidate(_ name: String) async throws {
        let saved = name == "baseline_normalization" ? "é" : "מקור שמור"
        let c = FixtureContext(saved:saved)
        var text = "שָׁלוֹם וּבְרָכָה\nfull source"
        if name == "full_handoff_large" { text = String(repeating:"אָבג — exact\n",count:2_000) }
        if name == "exact_unicode_bytes" { text = "e\u{301}" }
        if name == "empty_source" { text = "" }
        if name == "whitespace_source" { text = " \n\t\n " }
        await c.inspectAndEdit(text)
        c.box.view.selectedRange = NSRange(location:min(2,(text as NSString).length),length:0)
        if name == "full_selection" { c.box.view.selectedRange = NSRange(location:0,length:(text as NSString).length) }
        if name == "invalid_selection" { c.box.view.selectedRange = NSRange(location:NSNotFound,length:0) }
        if name == "nul_source" { c.box.edit("א\u{0000}ב") }
        if name == "body_budget" { c.box.edit(String(repeating:"x",count:TorahAnnotationPayloadLimits.maximumBodyBytes+1)) }

        if name == "original_inspection_retention" {
            Check.that(c.entry.inspection?.isCurrent == true, "successful original read owner remains current")
            Check.that(c.entry.input?.localSessionID == c.entry.inspected?.sessionID, "input binds actual inspected session")
            let old = c.entry.inspection!
            await c.entry.inspect()
            Check.that(!old.isCurrent && c.entry.inspection?.id != old.id, "original refresh retires previous exact owner")
            c.entry.disappear()
            Check.that(c.entry.input == nil, "original disappearance invalidates handoff input")
            return
        }
        if name == "failed_inspection_retirement" {
            c.plan.failNextRead = true
            await c.entry.inspect()
            Check.that(c.entry.availability == .unavailable, "failed read stays unavailable")
            Check.that(c.entry.inspection?.isCurrent == false, "failed inspection owner retired")
            Check.that(c.entry.input == nil, "failed read cannot offer a source")
            return
        }

        let (p, coordinator) = try prepared(c)
        let original = coordinator.current
        let sourceBytes = Data(c.box.text.utf8)
        let refusalCases = ["invalid_selection","nul_source","body_budget"]
        if refusalCases.contains(name) {
            await Check.rejects({ try await coordinator.switchEditor(using:p.factory) }, "invalid complete draft is refused")
            Check.that(coordinator.current === original && !c.box.control.isLocked, "refusal retains editable original")
            Check.that(Data(c.box.view.text!.utf8) == sourceBytes, "refusal leaves original bytes reachable")
            Check.that(c.plan.readCount == 1, "invalid draft never dispatches target read")
            Check.noWrite(c);return
        }
        if name == "wrong_key" || name == "unsupported_checkpoint" {
            original.setEditingEnabled(false)
            let draft = try await original.checkpointDraft()
            let key = name == "wrong_key"
                ? try AnnotationEditorSessionKey(profileID:draft.key.profileID,documentID:UUID().uuidString,localSessionID:p.source.key.localFixtureID)
                : draft.key
            let changed = try AnnotationEditorDraft(key:key,sourceEditor:.local,checkpointID:draft.checkpointID,
                format:name == "unsupported_checkpoint" ? "opaque/native" : draft.format,
                formatVersion:1,bytes:draft.bytes,selection:draft.selection)
            await Check.rejects({ _ = try await p.factory.open(restoring:changed) }, "foreign or unsupported checkpoint is refused")
            original.setEditingEnabled(true)
            Check.that(c.entry.inspection?.isCurrent == true && !c.box.control.isLocked, "target refusal keeps original owner usable")
            Check.noWrite(c);return
        }
        if name.hasPrefix("baseline_") {
            let expected = try NotebookAnnotationProjection.document(from:c.entry.inspected!)
            let wrong = NotebookEditorDocument(documentID:expected.documentID,projectionID:expected.projectionID,
                revision:name == "baseline_revision" ? "different" : expected.revision,
                title:name == "baseline_title" ? "different" : expected.title,
                source:name == "baseline_normalization" ? "e\u{301}" : expected.source,
                syntax:expected.syntax,assetBaseURL:expected.assetBaseURL,
                opaqueState:name == "baseline_opaque" ? Data([0x42]) : expected.opaqueState,
                capabilities:expected.capabilities)
            let target = NotebookAnnotationPlainDraftFactory(request:c.request,key:p.source.key,baseline:wrong)
            await Check.rejects({ try await coordinator.switchEditor(using:target) }, "different original saved baseline is refused")
            Check.that(coordinator.current === original && !c.box.control.isLocked, "baseline mismatch retains original draft")
            Check.noWrite(c);return
        }
        if name == "target_load_failure" || name == "source_lock_restores_prior_state" {
            c.plan.failNextRead = true
            if name == "source_lock_restores_prior_state" { c.box.view.isUserInteractionEnabled = false }
            await Check.rejects({ try await coordinator.switchEditor(using:p.factory) }, "original provider failure is surfaced")
            Check.that(!c.box.control.isLocked && c.box.view.isEditable, "provider failure unlocks captured input")
            Check.that(c.box.view.isUserInteractionEnabled == (name != "source_lock_restores_prior_state"), "prior native interaction state restored")
            Check.that(c.entry.inspection?.isCurrent == true, "failed target does not retire source inspection")
            Check.noWrite(c);return
        }
        if name == "publication_refusal" || name == "registration_refusal" {
            if name == "registration_refusal" { c.admission.ignoreRegistration = true }
            await Check.rejects({
                try await coordinator.switchEditor(using:p.factory) { target in
                    if name == "publication_refusal" { throw FixtureError.refused }
                    try publish(c,target)
                }
            }, "unacknowledged presentation retains source")
            Check.that(coordinator.current === original && !c.box.control.isLocked, "publication refusal restores original editor")
            Check.that(c.admission.originalEditorModal == nil, "no foreign or declined modal claimed")
            Check.that(coordinator.retainedDraft?.bytes == sourceBytes, "failed publication preserves complete checkpoint")
            Check.noWrite(c);return
        }
        if name == "target_controller_aba" {
            let factory = FixtureTransformFactory(original:p.factory) { model in
                let old = model.session.source
                model.session.configuration.isReadOnly = false
                try model.session.select(NSRange(location:0,length:(old as NSString).length))
                try model.session.replaceSelection(with:"temporary replacement")
                try model.session.select(NSRange(location:0,length:(model.session.source as NSString).length))
                try model.session.replaceSelection(with:old)
                try model.session.select(c.box.view.selectedRange)
                model.session.configuration.isReadOnly = true
            }
            await Check.rejects({ try await coordinator.switchEditor(using:factory) }, "restored target ABA is fenced by native generation")
            Check.that(coordinator.current === original && !c.box.control.isLocked, "changed target never replaces source")
            Check.noWrite(c);return
        }
        if name == "cancel_before_start" {
            let task = Task { @MainActor in try await coordinator.switchEditor(using:p.factory) }
            task.cancel()
            await Check.rejects({ try await task.value }, "pre-admission cancellation is respected")
            Check.that(c.box.window.endEditingCount == 0 && c.plan.readCount == 1, "pre-cancel does not lock or read target")
            Check.noWrite(c);return
        }

        let held = ["cancel_during_load","cancel_retry_late_completion","source_edit_aba",
                    "source_mount_aba","source_window_lifetime","source_db_lifetime_aba",
                    "source_profile_aba","source_scene_lifetime","source_row_aba","source_inspection_refresh"]
        if held.contains(name) {
            let gate = FixtureReadGate()
            c.plan.readHook = { _ in try await gate.wait() }
            let first = Task { @MainActor in
                try await coordinator.switchEditor(using:p.factory) { try publish(c,$0) }
            }
            try await Check.wait { gate.waiting }
            Check.that(c.box.control.isLocked && !c.box.view.isEditable, "original editor locked during target await")
            if name == "cancel_retry_late_completion" {
                let chooser = FixtureChooserCancellation()
                let oldOperation = chooser.install(coordinator, task:first)
                chooser.cancel()
                Check.that(chooser.draftSwitchID == nil && chooser.draftSwitchTask == nil && chooser.draftSwitchCoordinator == nil,
                           "actual chooser cancellation releases the operation immediately")
                Check.that(!c.box.control.isLocked && c.entry.inspection?.isCurrent == true, "cancel permits immediate retry on original owner")
                let nextGate = FixtureReadGate()
                c.plan.readHook = { _ in try await nextGate.wait() }
                let (next, secondCoordinator) = try prepared(c)
                let second = Task { @MainActor in
                    try await secondCoordinator.switchEditor(using:next.factory) { try publish(c,$0) }
                }
                let nextOperation = chooser.install(secondCoordinator, task:second)
                try await Check.wait { nextGate.waiting }
                gate.release()
                await Check.rejects({ try await first.value }, "late cancelled provider read cannot publish")
                chooser.completed(oldOperation)
                Check.that(chooser.draftSwitchID == nextOperation && chooser.draftSwitchCoordinator === secondCoordinator,
                           "actual old task cleanup cannot clear the next chooser operation")
                Check.that(c.box.control.isLocked && !c.box.view.isEditable, "old completion cannot unlock retry's exact token")
                nextGate.release();try await second.value
                chooser.completed(nextOperation)
                Check.that(chooser.draftSwitchID == nil, "exact completed retry releases its chooser operation")
                try verifySuccess(c,secondCoordinator,bytes:sourceBytes)
                Check.that(AnnotationStore.shared.sessions.dropFirst().filter { !$0.isCurrent }.count == 1,
                           "only old partial target retired")
                return
            }
            switch name {
            case "cancel_during_load": first.cancel();coordinator.cancelSwitch()
            case "source_edit_aba": c.box.edit("temporary");c.box.edit(text)
            case "source_mount_aba":
                let other = UITextView(text:text);other.window = c.box.window
                c.box.control.attach(other,id:UUID());c.box.control.attach(c.box.view,id:UUID())
            case "source_window_lifetime":
                c.box.control.sourceDidDisappear();c.box.view.window = nil
                c.box.view.window = c.box.window
            case "source_db_lifetime_aba": c.plan.generation &+= 2
            case "source_profile_aba": c.workspace.invalidate("aba")
            case "source_scene_lifetime": c.workspace.invalidate("scene")
            case "source_row_aba":
                var changed = c.annotation;changed.note = "temporary"
                AnnotationStore.shared.events.send(.updated(changed))
                AnnotationStore.shared.events.send(.updated(c.annotation))
            case "source_inspection_refresh":
                c.plan.readHook = nil;await c.entry.inspect()
            default: break
            }
            gate.release()
            await Check.rejects({ try await first.value }, "retired or changed source refuses target publication")
            Check.that(coordinator.current === original, "old source session retained after refusal")
            Check.that(!c.box.control.isLocked, "exact old lock released on failed handoff")
            Check.that(Data(c.box.view.text!.utf8) == sourceBytes, "original draft bytes stay reachable")
            Check.that(c.admission.originalEditorModal == nil, "stale operation publishes no modal")
            Check.noWrite(c);return
        }

        try await coordinator.switchEditor(using:p.factory) { target in
            try publish(c,target)
            if name == "synchronous_cancel_after_admission" { coordinator.cancelSwitch() }
        }
        try verifySuccess(c,coordinator,bytes:sourceBytes)
        if name == "registration_ack" {
            Check.that(c.admission.retainedID == c.admission.originalEditorModal?.id, "acknowledgement names exact modal")
        }
        if name == "selection_and_baseline" {
            let target = coordinator.current as! NotebookAnnotationRestoredDraftSession
            try target.fixtureModel.close(discardingDraft:true)
            Check.that(c.box.control.isLocked, "closing Notebook never re-enables old quick draft")
            c.entry.disappear()
            Check.that(c.entry.inspection == nil, "original sheet disappearance retires its inspection")
        }
    }
    #endif
}
#if CANDIDATE
private extension AnnotationEditorSessionKey {
    var localFixtureID: UUID {
        guard case .local(let id) = origin else { fatalError("expected actual local source owner") }
        return id
    }
}
#endif
