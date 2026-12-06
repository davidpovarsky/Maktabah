import pathlib,subprocess,json,hashlib,datetime
top=pathlib.Path('/Users/m1/builds/otz-g5-revision-close-recovery-native-e4c21e0a')
root=top/'source';source='f6b71e8a2768562161f7ca42febf7407f1d47a8f'
donor=pathlib.Path('/Users/m1/builds/otz-g4-save-recovery-native-e4c21e0a/source')
assert not top.exists(),'preserve prior stage'
top.mkdir();(top/'evidence').mkdir()
def run(a,cwd=None,timeout=120):
 p=subprocess.run(a,cwd=cwd,text=True,capture_output=True,timeout=timeout)
 if p.returncode:raise RuntimeError(json.dumps({'argv':a,'exit':p.returncode,'stdout':p.stdout,'stderr':p.stderr}))
 return p.stdout
origin=run(['git','config','--get','remote.origin.url'],donor).strip()
run(['git','clone','--shared','--no-checkout',str(donor),str(root)])
run(['git','remote','set-url','origin',origin],root)
run(['git','fetch','--no-tags','--filter=blob:none','origin',source],root)
run(['git','sparse-checkout','init','--no-cone'],root)
run(['git','sparse-checkout','set','--no-cone','/AGENTS.md','/PROJECT_AGENT_GUIDANCE.md','/Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorRevision.swift','/Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorReceive.swift','/Tests/HQ/annotation-revision-close-recovery/'],root)
run(['git','checkout','--detach',source],root)
assert not run(['git','status','--porcelain'],root).strip()
record={'source':source,'root':str(root),'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'clean':True,
'files':{str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in (root/'Tests/HQ/annotation-revision-close-recovery').iterdir() if p.is_file()}}
(top/'evidence/SOURCE-STAGING.json').write_text(json.dumps(record,indent=2)+'\n')
print(json.dumps(record))
