import Foundation
import SwiftUI
import Observation
import AppKit

// Explicit boundaries. No original editor, canonical store, SQLite, account
// service, native sheet or native window is reimplemented by this component.
enum BackendID { case otzaria }
struct Annotation { var id: Int?; var note: String? }
struct AnnotationLocalEditorSnapshot {}
enum AnnotationEditorDetachedWindow { static let sceneID = "fixture-window-boundary" }
enum FixtureFailure: Error { case refused, imageUnavailable }

@MainActor final class StudyWorkspaceNavigationAdapter {
    var source = StudyWorkspaceMappingSource(available: true)
    var scene = "source-reader"
    var projection: StudyWorkspaceMappingProjection
    init() {
        let profile=UUID(), group=UUID(), tab=UUID()
        projection = .init(profileID:profile, groupID:group, profileIDs:[profile], groupIDs:[group],
                           activeTabID:tab, targets:[tab:.init(backend:.otzaria, bookID:107, workKey:"otzaria:107", readerOwner:nil)])
    }
    func mappingOwnershipObservation() -> StudyWorkspaceMappingObservation? {
        guard source.event.phase == .available, let epoch=source.event.epoch else { return nil }
        return .init(source:source, owner:ObjectIdentifier(self), scene:scene, epoch:epoch,
                     coverage:.liveNativeSetters, projection:projection)
    }
    func invalidate(_ kind:String) {
        let original=projection
        source.beginChange([.selection])
        switch kind {
        case "profile":
            let profile=UUID()
            projection = .init(profileID:profile, groupID:original.groupID, profileIDs:[profile], groupIDs:original.groupIDs,
                               activeTabID:original.activeTabID, targets:original.targets)
        case "workspace":
            let group=UUID()
            projection = .init(profileID:original.profileID, groupID:group, profileIDs:original.profileIDs, groupIDs:[group],
                               activeTabID:original.activeTabID, targets:original.targets)
        case "scene": scene += "-replacement"
        default: break
        }
        source.finishChange(available:true)
        if kind == "aba" {
            source.beginChange([.selection]); projection=original; source.finishChange(available:true)
        }
        if kind == "retired" { source.retire() }
    }
}

@MainActor @Observable final class FixtureEditorBoundary {
    var busy=false
    var unconfirmed=false
    var refuseDiscard=false
    var draft=Data("synthetic private note — טיוטה\n".utf8)
    var retireCalls=0
    var beginCalls=0
    var discardCalls=0
    private var retired=false
    func retire() { guard !retired else { return }; retired=true; retireCalls += 1 }
    func discard() throws {
        guard !busy, !refuseDiscard else { throw FixtureFailure.refused }
        discardCalls += 1
        retire()
    }
}

@MainActor final class FixtureFactory: AnnotationEditorViewFactory, AnnotationEditorSavedPlainDraftViewFactory {
    let editor=AnnotationEditorKind.notebook
    let presentationModes=Set(AnnotationEditorPresentationMode.allCases)
    let boundary=FixtureEditorBoundary()
    var made=0
    var last:AnnotationEditorHostedPresentation?
    var beforeOpened:(@MainActor () -> Void)?
    var originalReadRetireCalls=0
    func availability(for request:AnnotationEditorViewRequest) -> AnnotationEditorAvailability {
        (try? request.requireCurrentOwner()) != nil ? .available : .sourceUnavailable
    }
    func makePresentation(for request:AnnotationEditorViewRequest) throws -> AnnotationEditorHostedPresentation {
        try request.requireCurrentOwner()
        made += 1
        let m=boundary
        let p=try AnnotationEditorHostedPresentation(editor:editor, request:request,
            retireUnopened:{m.retire()}, beginRetainedOpening:{m.beginCalls += 1},
            canCloseOriginal:{!m.busy && !m.unconfirmed}, hasUnconfirmedOriginalSave:{m.unconfirmed},
            discardOriginalDraft:{try m.discard()}) {
                // A synthetic opaque editor viewport. The host must conceal any
                // actual provider's content when its captured owner is unavailable.
                Color(red:201.0/255, green:13.0/255, blue:183.0/255)
                    .frame(width:120,height:80)
            }
        last=p
        return p
    }
    func prepareSavedPlainDraftHandoff(for request:AnnotationEditorViewRequest) throws -> AnnotationEditorPreparedDraftSwitch {
        try request.requireCurrentOwner()
        guard let owner=request.owner, let input=request.savedPlainDraft else { throw FixtureFailure.refused }
        try input.validate()
        let key=try AnnotationEditorSessionKey(profileID:owner.projection.profileID,documentID:"original-fixture-note-17",localSessionID:input.localSessionID)
        let source=try AnnotationEditorPlainDraftSession(key:key,access:input.makeAccess(),maximumBodyBytes:4096,
            requireOriginalSource:{try request.requireCurrentOwner();try input.validate()},
            retireReadOwner:{[weak self] in self?.originalReadRetireCalls += 1})
        return .init(source:source,factory:FixtureRestoreFactory(owner:self,request:request,key:key))
    }
}

@MainActor final class FixtureRestoredSession: AnnotationEditorDraftPresentationSession {
    let editor=AnnotationEditorKind.notebook
    let key:AnnotationEditorSessionKey
    let presentation:AnnotationEditorHostedPresentation
    let boundary:FixtureEditorBoundary
    let restored:AnnotationEditorDraft
    var canTransferDraft:Bool { false }
    init(key:AnnotationEditorSessionKey,presentation:AnnotationEditorHostedPresentation,boundary:FixtureEditorBoundary,restored:AnnotationEditorDraft) {
        self.key=key;self.presentation=presentation;self.boundary=boundary;self.restored=restored
    }
    func setEditingEnabled(_ enabled:Bool) {}
    func checkpointDraft() async throws -> AnnotationEditorDraft { throw FixtureFailure.refused }
    func isCheckpointCurrent(_ draft:AnnotationEditorDraft)->Bool { false }
    func validateRestoredDraft(_ draft:AnnotationEditorDraft) throws {
        guard draft==restored, draft.key==key, boundary.draft==draft.bytes else { throw FixtureFailure.refused }
    }
    func retire() { boundary.retire() }
}
@MainActor struct FixtureRestoreFactory:AnnotationEditorDraftFactory {
    let editor=AnnotationEditorKind.notebook
    let owner:FixtureFactory
    let request:AnnotationEditorViewRequest
    let key:AnnotationEditorSessionKey
    func open(restoring draft:AnnotationEditorDraft) async throws -> any AnnotationEditorDraftSession {
        let presentation=try owner.makePresentation(for:request)
        owner.boundary.draft=draft.bytes
        let session=FixtureRestoredSession(key:key,presentation:presentation,boundary:owner.boundary,restored:draft)
        owner.beforeOpened?()
        await Task.yield()
        return session
    }
}

@MainActor final class ChoiceCarrier {
    var workspace:StudyWorkspaceNavigationAdapter?=StudyWorkspaceNavigationAdapter()
    var expectedOwner:StudyWorkspaceMappingObservation?
    let annotation=Annotation(id:17,note:"synthetic private note")
    let inspected:AnnotationLocalEditorSnapshot?=AnnotationLocalEditorSnapshot()
    let isReady=true
    let allowsOriginalPlain=true
    var validateSavedDraft:@MainActor () throws -> Void = {}
    var captureFirstSaveDraft:(@MainActor () throws -> Annotation)?
    var savedPlainDraft:AnnotationEditorSavedPlainDraftInput?
    var scope:AnnotationEditorPreferenceScope?
    var message:String?
    var automaticAttempt:String?
    var draftSwitchID:UUID?
    var draftSwitchTask:Task<Void,Never>?
    var draftSwitchCoordinator:AnnotationEditorDraftSwitch?
    let preferred=AnnotationEditorKind.notebook
    let registry=AnnotationEditorViewRegistry.shared
    let preferences=AnnotationEditorPreferences(defaults:UserDefaults(suiteName:"otz-fullscreen-readonly-"+UUID().uuidString)!)
    let presentationMode:AnnotationEditorPresentationMode
    var presenter:AnnotationEditorScenePresenter?=AnnotationEditorScenePresenter()
    var returnToReader:(@MainActor () -> Void)?
    var admitSavedPlainDraft:(@MainActor (AnyView) throws -> Void)?
    var output:AnyView?
    var nativeWindows=0
    var dismissals=0
    var inputLocked=false
    var originalDraft=Data("synthetic private note — טיוטה\n".utf8)
    lazy var present:@MainActor (AnyView)->Void = {[unowned self] view in self.output=view}
    var request:AnnotationEditorViewRequest {
        .init(annotation:annotation, workspace:workspace, owner:expectedOwner, inspected:inspected,
              isReady:isReady, mode:presentationMode, validateSavedDraft:validateSavedDraft,
              captureFirstSaveDraft:captureFirstSaveDraft, savedPlainDraft:savedPlainDraft)
    }
    init(mode:AnnotationEditorPresentationMode) {
        presentationMode=mode; expectedOwner=workspace?.mappingOwnershipObservation()
    }
    func openWindow(id:String,value:UUID) { nativeWindows += 1 }
    func dismiss() { dismissals += 1 }
    func open() { choose(.notebook,rememberForNote:false) }
    func cancel() { cancelDraftSwitch() }
    func makeDirtyInput() {
        validateSavedDraft={throw AnnotationEditorSwitchError.staleCheckpoint}
        savedPlainDraft = .init(localSessionID:UUID(),validate:{},makeAccess:{[unowned self] in
            .init(capture:{[unowned self] in
                .init(bytes:self.originalDraft,selection:NSRange(location:1,length:2),editGeneration:7)
            },setEditingEnabled:{[unowned self] in self.inputLocked = !$0},ownsInputLock:{[unowned self] in self.inputLocked})
        })
        admitSavedPlainDraft={[unowned self] view in self.output=view}
    }

__ORIGINAL_CHOOSE_AND_HANDOFF__
__ORIGINAL_ATTEMPT_AND_ERROR__
}

@MainActor func canaryPixels(_ view:AnyView) throws -> Int {
    let renderer=ImageRenderer(content:view.frame(width:360,height:240).environment(\.colorScheme,.light))
    renderer.scale=1
    guard let image=renderer.cgImage else { throw FixtureFailure.imageUnavailable }
    let w=image.width,h=image.height
    var pixels=[UInt8](repeating:0,count:w*h*4)
    let n=pixels.withUnsafeMutableBytes { buffer -> Int in
        guard let context=CGContext(data:buffer.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                    space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return -1 }
        context.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        let bytes=buffer.bindMemory(to:UInt8.self)
        var count=0
        for i in stride(from:0,to:bytes.count,by:4) {
            if abs(Int(bytes[i])-201)<5 && abs(Int(bytes[i+1])-13)<5 && abs(Int(bytes[i+2])-183)<5 && bytes[i+3]>240 { count += 1 }
        }
        return count
    }
    if n<0 { throw FixtureFailure.imageUnavailable }
    return n
}

@main struct FullScreenOwnerControls {
    @MainActor static func main() async throws {
        let name=CommandLine.arguments[1]
        let mode:AnnotationEditorPresentationMode=name.hasPrefix("sidebar-") ? .sidebar : name.hasPrefix("window-") ? .window : .fullScreen
        let f=ChoiceCarrier(mode:mode), factory=FixtureFactory()
        try AnnotationEditorViewRegistry.shared.register(factory)
        var failures:[String]=[],assertions=0,witness:[String:Any]=[:]
        func check(_ value:Bool,_ message:String) { assertions += 1; if !value { failures.append(message) } }
        if name.hasPrefix("dirty-") { f.makeDirtyInput() }
        if name == "dirty-native-refusal" { f.admitSavedPlainDraft={_ in throw FixtureFailure.refused} }
        if name == "dirty-invalidated-before-delivery" { factory.beforeOpened={f.workspace?.invalidate("profile")} }
        if name == "dirty-cancelled-before-delivery" { factory.beforeOpened={f.cancel()} }
        if name == "missing-presenter" { f.presenter=nil }
        if name == "invalidation-during-delivery" {
            f.present={view in f.output=view;f.workspace?.invalidate("profile")}
        }
        if name == "stale-before-opening" {
            f.workspace?.invalidate("profile");f.open()
            check(factory.made==0 && f.output==nil,"captured stale owner must refuse before factory or callback")
        } else {
            f.open()
            await f.draftSwitchTask?.value
            if ["dirty-native-refusal","dirty-invalidated-before-delivery","dirty-cancelled-before-delivery","missing-presenter"].contains(name) {
                check(f.output==nil,"a refused or obsolete original delivery must not publish a private viewport")
                check(f.presenter?.presentation==nil,"refused native delivery must not strand the original scene")
                check(factory.boundary.beginCalls==0,"a refused native callback must not start original opening")
                check(factory.boundary.retireCalls==1,"the exact undelivered candidate is retired once")
                check(!f.inputLocked && f.originalDraft==Data("synthetic private note — טיוטה\n".utf8),"rejected handoff restores exact original input lock and draft")
                if let p=factory.last {
                    check(AnnotationEditorWindowRegistry.shared.presentation(for:p.id)==nil,"refused candidate is absent from original registry")
                }
                let row:[String:Any]=["case":name,"status":failures.isEmpty ? "PASS":"FAIL","assertions":assertions,"failures":failures,"witness":witness]
                print(String(decoding:try JSONSerialization.data(withJSONObject:row,options:[.sortedKeys]),as:UTF8.self));exit(failures.isEmpty ? 0:1)
            }
            guard let p=factory.last else { throw FixtureFailure.refused }
            let originalDraft=factory.boundary.draft
            let view:AnyView
            if mode == .fullScreen {
                guard let output=f.output else { throw FixtureFailure.refused }
                view=output
            } else {
                check(f.presenter?.presentation === p,"original scene retains admitted presentation")
                view=originalGuardedViewport(p)
            }
            let before=try canaryPixels(view)
            if name != "invalidation-during-delivery" {
                check(before>=9000,"current original owner must render the synthetic private viewport")
            }
            witness["initialCanaryPixels"]=before
            if name == "current-owner" || name == "dirty-current-owner" {
                check(p.mayRenderOriginalContent,"same captured owner remains current")
                check(factory.boundary.retireCalls==0,"opening is not retirement")
                if name.hasPrefix("dirty-") {
                    check(factory.boundary.draft==f.originalDraft,"original coordinator delivers the complete unchanged draft")
                    check(factory.originalReadRetireCalls==1,"successful switch retires exactly the outgoing original read owner")
                }
            } else {
                if name.contains("busy") { factory.boundary.busy=true;factory.boundary.unconfirmed=true }
                if name.contains("uncertain") { factory.boundary.unconfirmed=true;factory.boundary.refuseDiscard=true }
                let kind=name.split(separator:"-").last.map(String.init) ?? "profile"
                if name != "invalidation-during-delivery" { f.workspace?.invalidate(kind) }
                check(!p.mayRenderOriginalContent,"real original mapping rejects the old account/workspace/scene/epoch")
                let after=try canaryPixels(view)
                witness["afterCanaryPixels"]=after
                witness["ownerFlagAfterInvalidation"]=p.isOwnerCurrent
                witness["originalOpeningCalls"]=factory.boundary.beginCalls
                check(after==0,"published editor must conceal the old owner's private viewport")
                check(factory.boundary.draft==originalDraft && factory.boundary.retireCalls==0 && factory.boundary.discardCalls==0,
                      "owner invalidation must retain exact draft and must not retire/discard or imply a save")
                do {
                    check(!p.isOwnerCurrent,"original subscription revokes the retained presentation synchronously")
                    check(AnnotationEditorWindowRegistry.shared.presentation(for:p.id) === p,"original registry keeps unavailable original custody")
                    if name == "invalidation-during-delivery" {
                        check(factory.boundary.beginCalls==0,"a reentrant owner change must not open the now-unavailable source")
                    }
                    if factory.boundary.busy {
                        check(!p.mayDiscardUnavailableDraft,"active original write cannot close")
                        var refused=false
                        do { try p.discardUnavailableDraft() } catch { refused=true }
                        check(refused && !p.isClosed && factory.boundary.discardCalls==0,"busy discard must refuse and retain custody")
                    } else if factory.boundary.unconfirmed {
                        check(p.hasUnconfirmedSave,"unresolved original receipt stays visible to original close guard")
                        check(!p.mayDiscardUnavailableDraft,"unconfirmed original save cannot be discarded by the host")
                        var refused=false
                        do { try p.discardUnavailableDraft() } catch { refused=true }
                        check(refused && !p.isClosed && factory.boundary.discardCalls==0,"original unresolved discard refusal must preserve custody")
                    } else {
                        var discardError:Error?
                        do { try p.discardUnavailableDraft() } catch { discardError=error }
                        check(discardError==nil,"available original discard action must complete without a refusal")
                        check(p.isClosed && factory.boundary.discardCalls==1,"explicit original discard releases exactly once")
                        check(AnnotationEditorWindowRegistry.shared.presentation(for:p.id)==nil,"closed presentation releases original registry")
                    }
                }
            }
        }
        let row:[String:Any]=["case":name,"status":failures.isEmpty ? "PASS":"FAIL","assertions":assertions,"failures":failures,"witness":witness]
        print(String(decoding:try JSONSerialization.data(withJSONObject:row,options:[.sortedKeys]),as:UTF8.self))
        exit(failures.isEmpty ? 0:1)
    }
}
