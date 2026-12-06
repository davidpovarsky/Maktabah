#!/usr/bin/env python3
"""Freeze exact source inputs for the new local→Notebook component only."""
from pathlib import Path
import argparse,gzip,hashlib,json,subprocess,datetime

def digest(data): return hashlib.sha256(data).hexdigest()
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--root",type=Path,required=True)
    ap.add_argument("--baseline",required=True)
    ap.add_argument("--sdk",type=Path,required=True)
    ap.add_argument("--output",type=Path,required=True)
    a=ap.parse_args();root=a.root.resolve();sdk=a.sdk.resolve();out=a.output.resolve()
    out.mkdir(parents=True,exist_ok=False)
    fixture=root/"Tests/HQ/unified-editors/plain-draft-handoff"
    files=[];extractions=[];sources={}
    def write(path,data):
        if isinstance(data,str): data=data.encode()
        p=out/(path+".gz");p.parent.mkdir(parents=True,exist_ok=True)
        p.write_bytes(gzip.compress(data,mtime=0))
        files.append({"path":path,"storedPath":path+".gz","bytes":len(data),"sha256":digest(data),
                      "storedBytes":p.stat().st_size,"storedSHA256":digest(p.read_bytes())})
    def source(variant,path):
        k=(variant,path)
        if k not in sources:
            if variant=="baseline":
                data=subprocess.check_output(["/usr/bin/git","show",a.baseline+":"+path],cwd=root)
            elif variant=="candidate":
                data=subprocess.check_output(["/usr/bin/git","show","HEAD:"+path],cwd=root)
                if (root/path).exists():assert (root/path).read_bytes()==data,path
            else:
                pin="7162a75e0c8d5783959aac69b7e049fea2c61165"
                assert subprocess.check_output(["/usr/bin/git","rev-parse","HEAD"],cwd=sdk,text=True).strip()==pin
                data=subprocess.check_output(["/usr/bin/git","show",pin+":"+path],cwd=sdk)
                assert (sdk/path).read_bytes()==data,path
            sources[k]=data.decode()
            write("original-source/"+variant+"/"+path,data)
        return sources[k]
    def excerpt(variant,path,marker):
        text=source(variant,path);start=text.index(marker);opening=text.index("{",start)
        depth=1;i=opening+1
        # Markers identify complete declarations. All selected source literals
        # have balanced braces; the byte range/hash is retained for review.
        while depth:
            if text[i]=="{":depth+=1
            elif text[i]=="}":depth-=1
            i+=1
        value=text[start:i]
        extractions.append({"variant":variant,"source":path,"sourceSHA256":digest(text.encode()),
                            "startCharacter":start,"endCharacter":i,"excerptSHA256":digest(value.encode()),
                            "bytes":len(value.encode()),"verbatim":True})
        return value
    ui="Source/ChavrusaText/Annotations/UnifiedEditors/"
    local="Source/ChavrusaText/Annotations/LocalEditor/"
    sdkbase="Packages/NotebookKit/Sources/NotebookKit/"
    for name in ["NotebookEditorSession.swift","NotebookEditorStorage.swift","NotebookEditorDraft.swift","EditorController+Embedding.swift"]:
        write("sdk/"+name,source("sdk",sdkbase+"EditorSDK/"+name))
    write("sdk/NoteSyntax.swift","import Foundation\n"+excerpt("sdk",sdkbase+"Markdown/NoteSyntax.swift","public enum NoteSyntax:")+"\n")
    write("sdk/EmbeddedReference.swift","import Foundation\n"+excerpt("sdk",sdkbase+"EditorSDK/NotebookEditorView.swift","public struct NotebookEditorEmbeddedContentReference:")+"\n")
    write("sdk/SDKViewportPorts.swift",(fixture/"SDKViewportPorts.swift").read_bytes())
    old=root/"Tests/HQ/unified-editors/unavailable-close/source-inputs-01/generated"
    host=gzip.decompress((old/"HostModels.swift.gz").read_bytes()).decode()
    mapping=gzip.decompress((old/"MappingOwnership.swift.gz").read_bytes()).decode()
    assert host in source("candidate",ui+"AnnotationEditorPresentationHost.swift")
    assert mapping in source("candidate","Source/ChavrusaText/StudyWorkspace/StudyWorkspaceMappingOwnership.swift")
    write("common/HostModels.swift",host)
    write("common/MappingOwnership.swift",mapping)
    write("common/HostPorts.swift",(fixture/"HostPorts.swift").read_bytes())
    models="\n\n".join(excerpt("candidate",local+"AnnotationLocalEditorModels.swift",m) for m in [
        "struct AnnotationLocalEditorSnapshot:","enum AnnotationLocalEditorNoteWritePolicy:",
        "struct AnnotationLocalEditorIntent:","struct AnnotationLocalEditorCommitted:",
        "enum AnnotationLocalEditorOutcome:"])
    models+="\n\n"+excerpt("candidate","Source/LibraryBackend/LibraryBackendModels.swift","enum LibraryBackendID:")
    write("common/OriginalModels.swift","import Foundation\n"+models+"\n")
    src=source("candidate",ui+"Notebook/NotebookAnnotationStorage.swift")
    start=src.index("/// One host presentation");end=src.index("// MARK: - Original unsaved draft")
    saved=src[start:end]
    extractions.append({"variant":"candidate","source":ui+"Notebook/NotebookAnnotationStorage.swift",
                        "sourceSHA256":digest(src.encode()),"excerptSHA256":digest(saved.encode()),
                        "startCharacter":start,"endCharacter":end,"verbatim":True})
    write("common/OriginalSavedStorage.swift","import Foundation\nimport NotebookKit\n"+saved)
    projection=excerpt("candidate",ui+"Notebook/NotebookAnnotationProjection.swift","enum NotebookAnnotationProjection {")
    write("common/OriginalProjection.swift","import Foundation\nimport NotebookKit\n"+projection+"\n")
    observer=excerpt("candidate",local+"AnnotationOriginalEditorSourceObservation.swift","@MainActor\nfinal class AnnotationOriginalEditorSourceObservation")
    write("common/OriginalSourceObservation.swift","import Foundation\n@preconcurrency import Combine\n"+observer+"\n")
    for variant in ["baseline","candidate"]:
        for name in ["AnnotationEditorPreferences.swift","AnnotationEditorAvailability.swift","AnnotationEditorDraftSwitch.swift"]:
            write(variant+"/"+name,source(variant,ui+name))
        choice=source(variant,ui+"AnnotationEditorChoiceUI.swift")
        request=excerpt(variant,ui+"AnnotationEditorChoiceUI.swift","@MainActor\nstruct AnnotationEditorViewRequest")
        if variant=="candidate":
            request="\n\n".join(excerpt(variant,ui+"AnnotationEditorChoiceUI.swift",m) for m in [
                "@MainActor\nstruct AnnotationEditorSavedPlainDraftInput",
                "@MainActor\nstruct AnnotationEditorPreparedDraftSwitch",
                "@MainActor\nprotocol AnnotationEditorSavedPlainDraftViewFactory",
                "@MainActor\nprotocol AnnotationEditorDraftPresentationSession"])+ "\n\n"+request
        write(variant+"/OriginalViewRequest.swift","import Foundation\nimport SwiftUI\n"+request+"\n")
        notebook=ui+"Notebook/NotebookAnnotationEditorUI.swift"
        entry=local+"AnnotationOriginalEditorProductionUI.swift"
        parts=["import Foundation\nimport SwiftUI\nimport Observation\nimport NotebookKit"]
        parts.append(excerpt(variant,entry,"enum AnnotationOriginalEditorAvailability:"))
        parts.append(excerpt(variant,entry,"struct AnnotationOriginalEditorEntryDraft {"))
        parts.append(excerpt(variant,entry,"private enum AnnotationOriginalEditorUIError:"))
        if variant=="candidate":
            parts.append(excerpt(variant,entry,"@MainActor @Observable\nfinal class AnnotationOriginalEditorPlainDraftControl"))
        factory=["@MainActor struct NotebookAnnotationViewFactory {",
                 "    let editor = AnnotationEditorKind.notebook",
                 "    let presentationModes = Set(AnnotationEditorPresentationMode.allCases)",
                 excerpt(variant,notebook,"    func availability(for request:")]
        if variant=="candidate":
            factory += [excerpt(variant,notebook,"    func prepareSavedPlainDraftHandoff("),
                        excerpt(variant,notebook,"    fileprivate static func plainDraftBaseline("),
                        excerpt(variant,notebook,"    fileprivate static func savedStorage(")]
        factory.append("}");parts.append("\n".join(factory))
        if variant=="candidate":
            parts += [excerpt(variant,notebook,"@MainActor\nprivate struct NotebookAnnotationPlainDraftFactory:"),
                      excerpt(variant,notebook,"@MainActor\nprivate final class NotebookAnnotationRestoredDraftSession:")]
        parts.append(excerpt(variant,notebook,"@MainActor @Observable\nfinal class NotebookAnnotationEditorPresentation"))
        carrier=(fixture/"EntryCarrier.txt").read_text()
        carrier=carrier.replace("/* ORIGINAL_INSPECTION */",excerpt(variant,entry,"    private func inspectSavedNote("))
        if variant=="candidate":
            carrier=carrier.replace("/* ORIGINAL_INPUT */",excerpt(variant,entry,"    private var savedPlainDraftInput:"))
        else:carrier=carrier.replace("/* ORIGINAL_INPUT */","")
        parts.append(carrier)
        if variant=="candidate":
            parts.append(excerpt(variant,entry,"@MainActor\nstruct AnnotationOriginalEditorModal:"))
            modal=excerpt(variant,"Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift","admitPlainDraft: { modal in")
            modalBody=modal.split(" in\n",1)[1][:-1]
            cleanup=excerpt(variant,ui+"AnnotationEditorChoiceUI.swift","            defer {\n                if draftSwitchID == operation")
            cleanupBody=cleanup[cleanup.index("{")+1:-1]
            admission=(fixture/"ModalCarrier.txt").read_text()
            admission=admission.replace("/* ORIGINAL_MODAL_ADMISSION */",modalBody)
            admission=admission.replace("/* ORIGINAL_OPERATION_CLEANUP */",cleanupBody)
            admission=admission.replace("/* ORIGINAL_CANCEL */",excerpt(variant,ui+"AnnotationEditorChoiceUI.swift","    private func cancelDraftSwitch()"))
            parts.append(admission)
        parts.append((fixture/"Controls.swift").read_text())
        write(variant+"/CombinedControls.swift","\n\n".join(parts)+"\n")
    ios=["import Foundation\nimport UIKit\n",
         excerpt("candidate",local+"AnnotationOriginalEditorProductionUI.swift","struct AnnotationOriginalEditorEntryDraft {"),
         excerpt("candidate",local+"AnnotationOriginalEditorProductionUI.swift","private enum AnnotationOriginalEditorUIError:"),
         excerpt("candidate",local+"AnnotationOriginalEditorProductionUI.swift","@MainActor @Observable\nfinal class AnnotationOriginalEditorPlainDraftControl")]
    write("ios/OriginalQuickEditorControl.swift","import Observation\n"+"\n\n".join(ios)+"\n")
    write("ios/Ports.swift",(fixture/"UIKitTypecheckPorts.swift").read_bytes())
    cases=json.loads((fixture/"CASES.json").read_text())
    write("CASES.json",json.dumps(cases,ensure_ascii=False,indent=2)+"\n")
    write("EXTRACTIONS.json",json.dumps(extractions,ensure_ascii=False,indent=2)+"\n")
    packet={"schema":"otzaria-original-plain-draft-handoff-inputs/v1",
            "preparedAt":datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "baseline":a.baseline,"candidateHEAD":subprocess.check_output(["/usr/bin/git","rev-parse","HEAD"],cwd=root,text=True).strip(),
            "sdkPin":"7162a75e0c8d5783959aac69b7e049fea2c61165",
            "scope":"new local→Notebook handoff only; full original Notebook session/storage/draft and host guards; explicit renderer/SQLite/native-window boundaries; no existing accepted suite replay",
            "sdkSources":[f["path"] for f in files if f["path"].startswith("sdk/")],
            "commonSources":[f["path"] for f in files if f["path"].startswith("common/")],
            "variantSources":{v:[f["path"] for f in files if f["path"].startswith(v+"/")] for v in ["baseline","candidate"]},
            "iosSources":["candidate/AnnotationEditorPreferences.swift","candidate/AnnotationEditorAvailability.swift",
                          "candidate/AnnotationEditorDraftSwitch.swift","ios/Ports.swift","ios/OriginalQuickEditorControl.swift"],
            "files":files}
    (out/"INPUTS.json").write_text(json.dumps(packet,ensure_ascii=False,indent=2)+"\n")
    print(json.dumps({"manifest":str(out/"INPUTS.json"),"sha256":digest((out/"INPUTS.json").read_bytes()),"files":len(files),"rawBytes":sum(f["bytes"] for f in files)}))
if __name__=="__main__":main()
