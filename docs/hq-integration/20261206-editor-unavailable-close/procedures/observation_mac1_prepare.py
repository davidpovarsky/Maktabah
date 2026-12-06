import pathlib,subprocess,json,hashlib,datetime,os,shutil
root=pathlib.Path('/Users/m1/builds/otz-editor-unavailable-observation01-e4c21e0a')
donor=pathlib.Path('/Users/m1/builds/otz-editor-unavailable-close-native01-e4c21e0a/source')
source="e3376a4ebd1b7bcf5136145ff2307e6727d5a40b"
assert not root.exists(),'Unique workspace exists; inspect'
def git(*args,cwd=donor,timeout=90):
 r=subprocess.run(['git',*args],cwd=cwd,text=True,capture_output=True,timeout=timeout)
 if r.returncode:raise RuntimeError(json.dumps({'args':args,'exit':r.returncode,'stderr':r.stderr}))
 return r.stdout
assert not git('status','--porcelain')
git('fetch','--depth=1','origin',source)
root.mkdir();(root/'evidence').mkdir()
repo=root/'source'
git('worktree','add','--detach','--no-checkout',str(repo),source)
git('read-tree','HEAD',cwd=repo)
paths=["AGENTS.md","PROJECT_AGENT_GUIDANCE.md","Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorDraftSwitch.swift","Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorPresentationHost.swift","Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorChoiceUI.swift","Source/ChavrusaText/Annotations/UnifiedEditors/Notebook/NotebookAnnotationEditorUI.swift","Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift","Source/ChavrusaText/StudyWorkspace/StudyWorkspaceMappingOwnership.swift","Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorPreferences.swift","Source/ChavrusaText/Annotations/UnifiedEditors/AnnotationEditorAvailability.swift","Source/LibraryBackend/LibraryBackendModels.swift","Tests/HQ/unified-editors/unavailable-close","docs/hq-integration/20261206-editor-unavailable-close"]
dirs=paths[-2:]
git('sparse-checkout','set','--no-cone',*['/'+p+('/' if p in dirs else '') for p in paths],cwd=repo)
git('restore','--source=HEAD','--worktree','--',*paths,cwd=repo)
assert not git('status','--porcelain',cwd=repo)
inputs=repo/'Tests/HQ/unified-editors/unavailable-close/observation-inputs-01'
packet=json.loads((inputs/'INPUTS.json').read_text())
for f in packet['files']:
 p=inputs/f['path'];assert p.stat().st_size==f['bytes'] and hashlib.sha256(p.read_bytes()).hexdigest()==f['sha256'],f['path']
for f in packet['sourceBindings']:
 if f['variant']=='candidate':assert hashlib.sha256((repo/f['path']).read_bytes()).hexdigest()==f['originalSHA256'],f['path']
r={'status':'IMMUTABLE_PACKET_PREPARED','source':source,'repo':str(repo),'owner':'/root/core_search','at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'inputManifestSHA256':hashlib.sha256((inputs/'INPUTS.json').read_bytes()).hexdigest(),'inputFiles':len(packet['files']),'nativeExecuted':False,'freeBytes':shutil.disk_usage(root).free,'host':os.uname().nodename}
(root/'evidence/PREPARATION01.json').write_text(json.dumps(r,indent=2)+'\n')
print(json.dumps(r))
