#!/usr/bin/env python3
"""Compile exact original callback bodies, complete original preference/identity sources.
UI/SDK construction and mapping event sources are declared test boundaries only.
"""
import argparse,hashlib,json,os,re,subprocess,sys,time
from pathlib import Path
def sha(data):return hashlib.sha256(data).hexdigest()
def block(text, marker, opening='{', closing='}'):
    start=text.index(marker);brace=text.index(opening,start);depth=0;i=brace;quote=False;comment=False
    while i<len(text):
        c=text[i]
        if comment:
            if c=='\n':comment=False
            i+=1;continue
        if quote:
            if c=='\\':i+=2;continue
            if c=='"':quote=False
            i+=1;continue
        if text[i:i+2]=='//':comment=True;i+=2;continue
        if c=='"':quote=True;i+=1;continue
        if c==opening:depth+=1
        elif c==closing:
            depth-=1
            if depth==0:return text[start:i+1]
        i+=1
    raise RuntimeError('Unclosed original source: '+marker)
def main():
    p=argparse.ArgumentParser();p.add_argument('--source',required=True,type=Path);p.add_argument('--output',required=True,type=Path);p.add_argument('--source-ref');args=p.parse_args()
    root=args.source.resolve();out=args.output;assert not out.exists();out.mkdir(parents=True)
    owner='Source/ChavrusaText/Annotations/UnifiedEditors/'
    names=[owner+'AnnotationEditorChoiceUI.swift',owner+'AnnotationEditorPreferences.swift',
           owner+'AnnotationEditorAvailability.swift',owner+'AnnotationEditorDraftSwitch.swift',
           owner+'Notebook/NotebookAnnotationEditorUI.swift',
           'Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorSession.swift',
           'Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift']
    originals={}
    for n in names:
        originals[n]=(subprocess.check_output(['git','show',args.source_ref+':'+n],cwd=root)
                      if args.source_ref else (root/n).read_bytes())
    source=originals[names[0]].decode()
    replacements={
      '__ORIGINAL_REQUEST__':block(source,'@MainActor\nstruct AnnotationEditorViewRequest'),
      '__ORIGINAL_FACTORY_PROTOCOL__':block(source,'@MainActor\nprotocol AnnotationEditorViewFactory'),
      '__ORIGINAL_PREFERRED__':block(source,'    private var preferred:'),
      '__ORIGINAL_PRESENTATION_MODE__':block(source,'    private var presentationMode:'),
      '__ORIGINAL_REQUEST_GETTER__':block(source,'    private var request:'),
      '__ORIGINAL_CAN_CHOOSE__':block(source,'    private func canChoose('),
      '__ORIGINAL_CHOOSE__':block(source,'    private func choose('),
      '__ORIGINAL_AUTOMATIC_AND_ATTEMPT__':block(source,'    private func openPreferredSavedEditorIfReady(')+'\n\n'+block(source,'    private func attemptID('),
      '__ORIGINAL_SHOW_ERROR__':block(source,'    private func showPreferenceError('),
      '__ORIGINAL_AUTOMATIC_ID_TYPE__':block(source,'    private struct AutomaticOpen:'),
    }
    start=source.index('.task(id: AutomaticOpen(')+len('.task(id: ')
    replacements['__ORIGINAL_AUTOMATIC_TASK_ID__']=block(source[start:],'AutomaticOpen(', '(', ')')
    fixture=(root/'Tests/HQ/unified-editors/PreferredOriginalEditorOpeningControls.swift').read_text()
    for token,body in replacements.items():
        assert fixture.count(token)==(2 if token=='__ORIGINAL_AUTOMATIC_TASK_ID__' else 1),(token,fixture.count(token))
        fixture=fixture.replace(token,body)
    assert '__ORIGINAL_' not in fixture
    generated=out/'ExactOriginalCallbacks.swift';generated.write_text(fixture)
    inputs=out/'inputs';inputs.mkdir()
    compiled=[]
    for n in names[1:4]:
        target=inputs/Path(n).name;target.write_bytes(originals[n]);compiled.append(str(target))
    source_identity={'source_ref':args.source_ref or 'WORKTREE','head':subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip(),
                     'inputs':{n:{'sha256':sha(b),'bytes':len(b)} for n,b in originals.items()},
                     'compiled_complete_original_units':names[1:4],
                     'exact_original_members':{token:{'sha256':sha(value.encode()),'bytes':len(value.encode())} for token,value in replacements.items()},
                     'fixture_sha256':sha((root/'Tests/HQ/unified-editors/PreferredOriginalEditorOpeningControls.swift').read_bytes()),
                     'generated_sha256':sha(generated.read_bytes())}
    (out/'SOURCE.json').write_text(json.dumps(source_identity,sort_keys=True,indent=2)+'\n')
    binary=out/'preferred-original-editor-controls';cache=out/'module-cache';cache.mkdir()
    command=['xcrun','swiftc','-parse-as-library','-swift-version','6','-module-cache-path',str(cache),
             *compiled,str(generated),'-o',str(binary)]
    (out/'compile-command.json').write_text(json.dumps({'argv':command,'DEVELOPER_DIR':os.environ.get('DEVELOPER_DIR')},indent=2)+'\n')
    started=time.monotonic()
    with (out/'compile.stdout.log').open('wb') as stdout,(out/'compile.stderr.log').open('wb') as stderr:
        compile_result=subprocess.run(command,cwd=root,stdout=stdout,stderr=stderr)
    receipt={'compile_exit_code':compile_result.returncode,'compile_seconds':round(time.monotonic()-started,3)}
    if compile_result.returncode==0:
        with (out/'runtime.stdout.json').open('wb') as stdout,(out/'runtime.stderr.log').open('wb') as stderr:
            runtime=subprocess.run([str(binary)],cwd=root,stdout=stdout,stderr=stderr)
        receipt['runtime_exit_code']=runtime.returncode
        receipt['result']=json.loads((out/'runtime.stdout.json').read_bytes())
        receipt['executable_sha256']=sha(binary.read_bytes())
    receipt['scope']='ORIGINAL_HOST_CALLBACK_COMPONENT_ONLY_NO_NATIVE_EDITOR_OR_APP_CREDIT'
    (out/'RESULT.json').write_text(json.dumps(receipt,indent=2,sort_keys=True)+'\n')
    print(json.dumps(receipt))
    return compile_result.returncode if compile_result.returncode else receipt['runtime_exit_code']
if __name__=='__main__':raise SystemExit(main())
