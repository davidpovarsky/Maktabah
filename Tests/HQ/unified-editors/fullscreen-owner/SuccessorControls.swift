import Foundation
import SwiftUI

// These additional controls exercise the actual retained full-screen API.
// The shared carrier's editor viewport, native callback and storage ports are
// unchanged from the separately preserved original23-case paired proof.
@main struct FullScreenSuccessorControls {
    @MainActor static func main() throws {
        let name=CommandLine.arguments[1]
        let f=ChoiceCarrier(mode:.fullScreen), factory=FixtureFactory()
        try AnnotationEditorViewRegistry.shared.register(factory)
        var failures:[String]=[],assertions=0,witness:[String:Any]=[:]
        func check(_ value:Bool,_ message:String) { assertions += 1;if !value { failures.append(message) } }
        let originalScene=f.workspace!.scene
        if name == "published-aba-remains-unavailable" {
            f.present={view in f.output=view;f.workspace?.invalidate("aba")}
        }
        if name == "unpublished-gap-latches-unavailable" {
            // Deliberately malformed workspace port: omit the original change
            // event. A failed owner read must still become a permanent refusal.
            f.present={view in f.output=view;f.workspace?.scene += "-unpublished"}
        }
        if name == "callback-refusal-no-reservation" {
            let p=try factory.makePresentation(for:f.request)
            var caught:Error?
            do {try f.presenter!.presentFullScreen(p,deliver:{_ in throw FixtureFailure.refused})}
            catch {caught=error}
            check(caught != nil,"real native callback refusal must propagate")
            check(p.isClosed && factory.boundary.retireCalls==1,"only the undelivered model is retired once")
            check(factory.boundary.beginCalls==0,"no original opening precedes successful native delivery")
            check(f.presenter!.canPresent && AnnotationEditorWindowRegistry.shared.presentation(for:p.id)==nil,
                  "refusal releases scene and registry reservation")
            let replacement=FixtureFactory(),next=try replacement.makePresentation(for:f.request)
            try f.presenter!.presentFullScreen(next,deliver:{f.output=$0})
            check(replacement.boundary.beginCalls==1 && f.presenter!.presentation === next,
                  "a valid original successor can occupy the released scene")
            try replacement.boundary.discard();next.originalEditorDidClose()
        } else {
            f.open()
            guard let p=factory.last,let view=f.output else {throw FixtureFailure.refused}
            let originalDraft=factory.boundary.draft
            if name == "unpublished-gap-latches-unavailable" { f.workspace!.scene=originalScene }
            if name == "published-aba-remains-unavailable" || name == "unpublished-gap-latches-unavailable" {
                check(factory.boundary.beginCalls==0,"no opening of the unavailable captured source")
                check(!p.isOwnerCurrent && !p.mayRenderOriginalContent,"restoring the old projection never revives a failed captured owner")
                var caught:Error?
                do {try f.presenter!.resumeFullScreen()} catch {caught=error}
                check((caught as? AnnotationEditorSwitchError) == .wrongIdentity,
                      "resume refuses the exact retired captured owner instead of stranding a visible unopened model")
                check(!f.presenter!.isFullScreenPresented,"invalidated owner cannot publish another native cover")
                let pixels=try canaryPixels(view);witness["afterRestorationCanaryPixels"]=pixels
                check(pixels==0,"restored account/projection must not reveal the old private viewport")
                check(factory.boundary.draft==originalDraft && factory.boundary.retireCalls==0,
                      "failed opening retains draft custody until original explicit discard")
                var discardError:Error?
                do {try p.discardUnavailableDraft()}catch{discardError=error}
                check(discardError==nil && p.isClosed && factory.boundary.discardCalls==1,"unavailable unopened draft has an explicit original close route")
            } else if name == "existing-reservation-refuses-second" {
                let second=FixtureFactory(),next=try second.makePresentation(for:f.request)
                var caught:Error?,deliveries=0
                do {try f.presenter!.presentFullScreen(next,deliver:{_ in deliveries += 1})}
                catch {caught=error}
                next.abandonBeforePresentation()
                check((caught as? AnnotationEditorSwitchError) == .unavailable && deliveries==0,
                      "one original scene never admits a competing full-screen editor")
                check(f.presenter!.presentation === p && AnnotationEditorWindowRegistry.shared.presentation(for:p.id) === p,
                      "existing private draft remains the sole original scene/registry owner")
                check(next.isClosed && second.boundary.retireCalls==1,"only unopened competing candidate retires")
                check(factory.boundary.draft==originalDraft && factory.boundary.retireCalls==0,"first editor remains untouched")
                try factory.boundary.discard();p.originalEditorDidClose()
            } else {
                if name == "pending-hide-retains-and-resumes" {factory.boundary.busy=true;factory.boundary.unconfirmed=true}
                if name == "uncertain-hide-retains-and-refuses-close" {factory.boundary.unconfirmed=true;factory.boundary.refuseDiscard=true}
                p.appeared();p.disappeared()
                check(!p.isVisible && !p.isClosed,"container disappearance hides, never closes")
                check(AnnotationEditorWindowRegistry.shared.presentation(for:p.id) === p && f.presenter!.presentation === p,
                      "original registry and scene keep exact hidden presentation")
                try f.presenter!.resumeFullScreen()
                check(f.presenter!.isFullScreenPresented && factory.boundary.beginCalls==1,
                      "same-owner resume reuses model and never opens twice")
                check(try canaryPixels(view)>=9000,"same current owner retains a renderable private viewport")
                check(factory.boundary.draft==originalDraft && factory.boundary.retireCalls==0,
                      "hide/resume keeps exact draft and active or uncertain save")
                if factory.boundary.unconfirmed {
                    f.workspace?.invalidate("profile")
                    check(!p.mayDiscardUnavailableDraft && p.hasUnconfirmedSave,
                          "original pending/unresolved close refusal survives hiding and invalidation")
                    var caught:Error?
                    do {try p.discardUnavailableDraft()}catch{caught=error}
                    check((caught as? AnnotationEditorSwitchError) == .busy && !p.isClosed,
                          "failed close cannot release retained unresolved receipt")
                    check(factory.boundary.retireCalls==0 && factory.boundary.discardCalls==0 && factory.boundary.draft==originalDraft,
                          "no cancel/rollback/discard is inferred from owner invalidation")
                } else {
                    try factory.boundary.discard();p.originalEditorDidClose();p.originalEditorDidClose()
                    check(!f.presenter!.isFullScreenPresented && f.presenter!.canPresent && factory.boundary.discardCalls==1,
                          "actual original close clears native resume state exactly once")
                    check(AnnotationEditorWindowRegistry.shared.presentation(for:p.id)==nil,"actual close releases process-local custody")
                }
            }
        }
        let row:[String:Any]=["case":name,"status":failures.isEmpty ? "PASS":"FAIL","assertions":assertions,"failures":failures,"witness":witness]
        print(String(decoding:try JSONSerialization.data(withJSONObject:row,options:[.sortedKeys]),as:UTF8.self))
        exit(failures.isEmpty ? 0:1)
    }
}
