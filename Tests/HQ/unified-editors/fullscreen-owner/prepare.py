#!/usr/bin/env python3
"""Prepare a bounded original-host component, with explicit viewport/native UI ports."""
import argparse, hashlib, json
from pathlib import Path

def sha(b): return hashlib.sha256(b).hexdigest()

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--source', type=Path, required=True)
    ap.add_argument('--output', type=Path, required=True)
    ap.add_argument('--source-commit')
    ap.add_argument('--source-state',required=True)
    a=ap.parse_args(); out=a.output; out.mkdir(parents=True, exist_ok=False)
    rows=[]
    def read(path):
        b=(a.source/path).read_bytes()
        rows.append({'path':path,'bytes':len(b),'sha256':sha(b)})
        return b.decode()
    base='Source/ChavrusaText/Annotations/UnifiedEditors/'
    host=read(base+'AnnotationEditorPresentationHost.swift')
    choice=read(base+'AnnotationEditorChoiceUI.swift')
    mapping=read('Source/ChavrusaText/StudyWorkspace/StudyWorkspaceMappingOwnership.swift')
    read(base+'Notebook/NotebookAnnotationEditorUI.swift')
    extractions=[]
    def portion(source,label,start,end):
        first=source.index(start); last=source.index(end, first)
        text=source[first:last]
        extractions.append({'label':label,'startByte':len(source[:first].encode()),'endByte':len(source[:last].encode()),'bytes':len(text.encode()),'sha256':sha(text.encode())})
        return text
    h=portion(host,'complete original presentation/admission/registry/retained content','import SwiftUI','@MainActor\nprivate struct AnnotationEditorPresentationHost: ViewModifier')
    # Fixture access to the original private View; none of its body is replaced.
    h+='\n@MainActor func originalGuardedViewport(_ p: AnnotationEditorHostedPresentation) -> AnyView {\n AnyView(AnnotationRetainedEditorContent(presentation: p, closeContainer: {}, hideContainer: {}))\n}\n'
    (out/'OriginalHost.swift').write_text(h)
    (out/'OriginalMapping.swift').write_text(portion(mapping,'complete original source, subscriptions and mapping DTOs','import Foundation','struct StudyWorkspaceNativeMappingTab'))
    declaration_end=choice.index('\n#if canImport(AnytypeOriginalEditor)\n/// Uses the already integrated')
    declarations=choice[choice.index('import SwiftUI'):declaration_end]
    extractions.append({'label':'original request/factory/registry declarations','bytes':len(declarations.encode()),'sha256':sha(declarations.encode())})
    (out/'OriginalDeclarations.swift').write_text(declarations)
    for filename in ['AnnotationEditorPreferences.swift','AnnotationEditorAvailability.swift','AnnotationEditorDraftSwitch.swift']:
        (out/filename).write_text(read(base+filename))
    carrier=(Path(__file__).parent/'Controls.swift').read_text()
    choose=portion(choice,'whole original choose and awaited draft handoff/cancel methods','    private func choose(','    private func refreshScope()')
    attempt=portion(choice,'whole original attempt identity and preference error methods','    private func attemptID(','    private struct IdentityRefresh:')
    carrier=carrier.replace('__ORIGINAL_CHOOSE_AND_HANDOFF__',choose).replace('__ORIGINAL_ATTEMPT_AND_ERROR__',attempt)
    assert '__ORIGINAL_' not in carrier
    (out/'Controls.swift').write_text(carrier)
    manifest={'sourceCommit':a.source_commit,'sourceBaseCommit':'5cf3521ad13dfd80679193f0d0174aa783a06dc2','sourceState':a.source_state,'scope':'Original presentation host, original mapping source, original chooser publication and original draft coordinator. Synthetic editor viewport, native sheet/window callbacks, workspace adapter and storage are explicit ports. No iOS/application/SDK/data-store acceptance.','sourceInputs':rows,'extractions':extractions,'generated':[]}
    for p in sorted(out.glob('*.swift')):
        b=p.read_bytes();manifest['generated'].append({'path':p.name,'bytes':len(b),'sha256':sha(b)})
    (out/'INPUTS.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print(json.dumps(manifest,indent=2))
if __name__=='__main__': main()
