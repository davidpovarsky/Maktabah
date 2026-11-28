from pathlib import Path
import subprocess,json,hashlib,shutil,time,re
root=Path('/home/ubuntu/.codex/worktrees/Maktabah-wave3-integration-rootfs-20261127')
proposal=Path('/mnt/development/projects/evidence/otzaria-inspector-completion-integration-20261128-r2')
work=Path('/mnt/development/projects/worktrees/Maktabah-inspector-completion-20261128')
evidence=Path('/mnt/development/projects/evidence/otzaria-inspector-completion-publication-20261128')
base='7b0ec73c13a8e3a9d59521042ee9d122bceee6e2';branch='codex/otzaria-inspector-completion-20261128';integration='codex/otzaria-wave3-integration-20261127'
start=time.monotonic();cap=64*1024**2
review=Path('/mnt/development/projects/agent-workspaces/cherri-macro-completion-20261127/integration-evidence/peer-review-inspector-integration-20261128/result.original.json')
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def digest(b):return {'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
def guard():
 assert time.monotonic()-start<300
 assert shutil.disk_usage('/').free>2*1024**3 and shutil.disk_usage('/mnt/development').free>2*1024**3
 if work.exists():assert sum(p.lstat().st_blocks*512 for p in work.rglob('*'))<cap

def git(p,*args):
 guard();r=subprocess.run(['git','-C',str(p),*args],capture_output=True,text=True,timeout=60)
 assert r.returncode==0,('git',args,r.stderr[:1000]);guard();return r.stdout.strip()
def save(name,value):
 p=evidence/name;assert not p.exists();p.write_text(json.dumps(value,indent=2,sort_keys=True)+'\n')
def checkbase():
 assert git(root,'rev-parse','HEAD')==base and git(root,'branch','--show-current')==integration
 assert not git(root,'status','--porcelain','--untracked-files=no')
 for x in join['product_paths']:
  p=root/x['path'];actual=digest(p.read_bytes()) if p.exists() else None;assert actual==x['before'],x['path']
assert work.is_dir() and evidence.is_dir()
assert git(work,'rev-parse','HEAD')==base and git(work,'branch','--show-current')==branch
assert git(work,'ls-files','--stage')==''
assert {p.name for p in evidence.iterdir()}=={'SOURCE_BEFORE.json'}
for x in json.loads((proposal/'SOURCE_JOIN.json').read_bytes())['product_paths']:assert not (work/x['path']).exists()
(evidence/'PUBLICATION_ATTEMPT1.py').write_text("from pathlib import Path\nimport subprocess,json,hashlib,shutil,time,re\nroot=Path('/home/ubuntu/.codex/worktrees/Maktabah-wave3-integration-rootfs-20261127')\nproposal=Path('/mnt/development/projects/evidence/otzaria-inspector-completion-integration-20261128-r2')\nwork=Path('/mnt/development/projects/worktrees/Maktabah-inspector-completion-20261128')\nevidence=Path('/mnt/development/projects/evidence/otzaria-inspector-completion-publication-20261128')\nbase='7b0ec73c13a8e3a9d59521042ee9d122bceee6e2';branch='codex/otzaria-inspector-completion-20261128';integration='codex/otzaria-wave3-integration-20261127'\nstart=time.monotonic();cap=64*1024**2\nreview=Path('/mnt/development/projects/agent-workspaces/cherri-macro-completion-20261127/integration-evidence/peer-review-inspector-integration-20261128/result.original.json')\ndef sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()\ndef digest(b):return {'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}\ndef guard():\n assert time.monotonic()-start<300\n assert shutil.disk_usage('/').free>2*1024**3 and shutil.disk_usage('/mnt/development').free>2*1024**3\n if work.exists():assert sum(p.lstat().st_blocks*512 for p in work.rglob('*'))<cap\n\ndef git(p,*args):\n guard();r=subprocess.run(['git','-C',str(p),*args],capture_output=True,text=True,timeout=60)\n assert r.returncode==0,('git',args,r.stderr[:1000]);guard();return r.stdout.strip()\ndef save(name,value):\n p=evidence/name;assert not p.exists();p.write_text(json.dumps(value,indent=2,sort_keys=True)+'\\n')\ndef checkbase():\n assert git(root,'rev-parse','HEAD')==base and git(root,'branch','--show-current')==integration\n assert not git(root,'status','--porcelain','--untracked-files=no')\n for x in join['product_paths']:\n  p=root/x['path'];actual=digest(p.read_bytes()) if p.exists() else None;assert actual==x['before'],x['path']\nassert not work.exists() and not evidence.exists()\nassert sha(proposal/'RESULT.json')=='84ee8c24945d2d6b33e54dd753ad882d0c25424e71a02c72810aeeeee4bdf72d'\nassert sha(proposal/'MANIFEST.json')=='5e9a526b05070363020ce74fb394acd04912caa3505dae3e74a8c80d67727ad3'\nassert sha(proposal/'INTEGRATION.patch')=='d6ef9f2260bf79fb4545284395003c675cb036e63e5c5edd2e42ffd65d92986c'\nassert sha(review)=='4225371100e1bd655a97879966608e4d9ca85bf9bd7a3cfdc32cc595a01911d5'\nmanifest=json.loads((proposal/'MANIFEST.json').read_bytes());join=json.loads((proposal/'SOURCE_JOIN.json').read_bytes())\nfor x in manifest['files']:assert digest((proposal/x['path']).read_bytes())=={k:x[k] for k in ('bytes','sha256')}\ncheckbase();save('RESUME_BEFORE.json',{'head':base,'branch':integration,'source_tree':git(root,'rev-parse','HEAD:Source'),'join':join,'review_sha256':sha(review)})\ngit(root,'worktree','add','--no-checkout','-b',branch,str(work),base)\ngit(work,'sparse-checkout','init','--no-cone')\ndoc='docs/hq-integration/inspector-completion-20261128'\npaths=[x['path'] for x in join['product_paths']]\npatterns='\\n'.join('/'+x for x in paths)+'\\n/'+doc+'/\\n'\nr=subprocess.run(['git','-C',str(work),'sparse-checkout','set','--no-cone','--stdin'],input=patterns,text=True,capture_output=True,timeout=30);assert r.returncode==0,r.stderr\nfor x in join['product_paths']:\n p=work/x['path'];actual=digest(p.read_bytes()) if p.exists() else None;assert actual==x['before'],x['path']\n p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes((proposal/'candidate'/x['path']).read_bytes());assert digest(p.read_bytes())==x['final_after']\npacket=work/doc\nshutil.copytree(proposal,packet)\nshutil.copyfile(review,packet/'INDEPENDENT_REVIEW.json')\nold=Path('/mnt/development/projects/evidence/otzaria-inspector-completion-integration-20261128')\nfor name in ('AUTHOR_ATTEMPT1.py','AUTHOR_FAILURE.json'):\n p=packet/'authoring-first-failure'/name;p.parent.mkdir(exist_ok=True);shutil.copyfile(old/name,p)\n(packet/'INTEGRATION_SCOPE.json').write_text(json.dumps({'status':'REVIEWED_SOURCE_AND_COMPONENT_EVIDENCE_INTEGRATION','base':base,'product_paths':paths,'completion_repairs_within_same11_paths':3,'independent_review_sha256':sha(review),'source_patch_sha256':sha(proposal/'INTEGRATION.patch'),'close_drain_7b_source_disjoint_unchanged':True,'full_app_accepted':False,'native_accepted':False,'physical_device_accepted':False,'new_tests':0},indent=2,sort_keys=True)+'\\n')\nfor name in ('PUBLICATION_ATTEMPT1.py','PUBLICATION_ATTEMPT1_FAILURE.json'):
 p=packet/'publication-materialization-first-failure'/name;p.parent.mkdir(exist_ok=True);shutil.copyfile(evidence/name,p)
all_docs=[p.relative_to(work).as_posix() for p in packet.rglob('*') if p.is_file()]\ngit(work,'add','-f','--',*paths,doc)\nassert set(git(work,'diff','--cached','--name-only').splitlines())==set(paths+all_docs)\ngit(work,'-c','user.name=Codex','-c','user.email=codex@openai.com','commit','-m','Bind Inspector completion to its original owner and adopt qualified Kit source')\nhead=git(work,'rev-parse','HEAD');assert git(work,'rev-parse','HEAD^')==base\nassert not git(work,'status','--porcelain','--untracked-files=no')\nassert set(git(work,'diff','--name-only',base,head).splitlines())==set(paths+all_docs)\nsource_tree=git(work,'rev-parse','HEAD:Source')\nfor x in join['product_paths']:assert digest((work/x['path']).read_bytes())==x['final_after']\ncheckbase();save('ISOLATED_COMMIT.json',{'head':head,'base':base,'branch':branch,'source_tree':source_tree,'product_paths':paths,'docs_files':len(all_docs),'close_drain_7b_source_disjoint_unchanged':True,'actual_current_source_matched':True})\nremote=git(work,'ls-remote','origin','refs/heads/'+branch);assert not remote or remote.split()[0]==head,'foreign destination branch'\nif not remote:\n r=subprocess.run(['git','-C',str(work),'push','origin','HEAD:refs/heads/'+branch],capture_output=True,text=True,timeout=60)\n scrub=lambda s:re.sub(r'https://[^/@]+@','https://[redacted]@',s)\n save('ISOLATED_PUBLICATION_ATTEMPT.json',{'exit':r.returncode,'stdout':scrub(r.stdout),'stderr':scrub(r.stderr)})\n assert r.returncode==0,'isolated normal push failed'\npublished=git(work,'ls-remote','origin','refs/heads/'+branch);assert published.split()[0]==head\ncheckbase();git(root,'merge','--ff-only',head)\nassert git(root,'rev-parse','HEAD')==head and not git(root,'status','--porcelain','--untracked-files=no')\nfor x in join['product_paths']:assert digest((root/x['path']).read_bytes())==x['final_after']\nassert git(root,'rev-parse','HEAD:Source')==source_tree\nr=subprocess.run(['git','-C',str(root),'push','origin',integration+':refs/heads/'+integration],capture_output=True,text=True,timeout=60)\nscrub=lambda s:re.sub(r'https://[^/@]+@','https://[redacted]@',s)\nsave('INTEGRATION_PUBLICATION_ATTEMPT.json',{'exit':r.returncode,'stdout':scrub(r.stdout),'stderr':scrub(r.stderr)})\nassert r.returncode==0,'integration normal push failed'\nremote_integration=git(root,'ls-remote','origin','refs/heads/'+integration);assert remote_integration.split()[0]==head\nassert git(root,'rev-parse','HEAD')==head and not git(root,'status','--porcelain','--untracked-files=no')\nresult={'schema':'otzaria.inspector-completion-final-source-publication/1','status':'PUBLISHED_AND_FAST_FORWARDED_EXACT_REVIEWED_SOURCE','head':head,'base':base,'source_tree':source_tree,'canonical_root':str(root),'isolated_root':str(work),'published_branch':published,'published_integration':remote_integration,'kit_revision':'414e0d3e95d53509381d233a23fcdd28ef24167a','source_patch_sha256':sha(proposal/'INTEGRATION.patch'),'review_sha256':sha(review),'product_paths':11,'completion_repairs':3,'close_drain_source_preserved':True,'new_tests':0,'new_compilers':0,'new_native_runs':0,'full_app_accepted':False,'elapsed_seconds':time.monotonic()-start}\nsave('FINAL_READBACK.json',result);guard();print(json.dumps({'result':result,'receipt':str(evidence/'FINAL_READBACK.json'),'sha256':sha(evidence/'FINAL_READBACK.json')}))\n")
save('PUBLICATION_ATTEMPT1_FAILURE.json',json.loads("{\"id\":\"job_fabe9d49d828\",\"type\":\"job_result\",\"source\":\"script_run@host_299cf75f6b338ecd\",\"severity\":\"warning\",\"tool\":\"script_run\",\"host\":\"host_299cf75f6b338ecd\",\"status\":\"failed\",\"exit_code\":1,\"created_at\":1795895376.9943736,\"started_at\":\"2026-11-28T19:49:37.082385+00:00\",\"finished_at\":\"2026-11-28T19:49:37.606617+00:00\",\"duration_s\":0.52,\"error\":null,\"output_truncated\":false,\"timeout_s\":330,\"read\":false,\"notified\":{\"telegram\":null,\"resend\":null},\"notify_spec\":{},\"output\":\"Traceback (most recent call last):\\n  File \\\"<string>\\\", line 42, in <module>\\nAssertionError: Maktabah.xcodeproj/project.pbxproj\"}"))
assert sha(proposal/'RESULT.json')=='84ee8c24945d2d6b33e54dd753ad882d0c25424e71a02c72810aeeeee4bdf72d'
assert sha(proposal/'MANIFEST.json')=='5e9a526b05070363020ce74fb394acd04912caa3505dae3e74a8c80d67727ad3'
assert sha(proposal/'INTEGRATION.patch')=='d6ef9f2260bf79fb4545284395003c675cb036e63e5c5edd2e42ffd65d92986c'
assert sha(review)=='4225371100e1bd655a97879966608e4d9ca85bf9bd7a3cfdc32cc595a01911d5'
manifest=json.loads((proposal/'MANIFEST.json').read_bytes());join=json.loads((proposal/'SOURCE_JOIN.json').read_bytes())
for x in manifest['files']:assert digest((proposal/x['path']).read_bytes())=={k:x[k] for k in ('bytes','sha256')}
checkbase();evidence.mkdir();save('SOURCE_BEFORE.json',{'head':base,'branch':integration,'source_tree':git(root,'rev-parse','HEAD:Source'),'join':join,'review_sha256':sha(review)})
assert git(work,'config','core.sparseCheckout')=='true'
doc='docs/hq-integration/inspector-completion-20261128'
paths=[x['path'] for x in join['product_paths']]
patterns='\n'.join('/'+x for x in paths)+'\n/'+doc+'/\n'
r=subprocess.run(['git','-C',str(work),'sparse-checkout','set','--no-cone','--stdin'],input=patterns,text=True,capture_output=True,timeout=30);assert r.returncode==0,r.stderr
git(work,'read-tree','-mu','HEAD')
assert not git(work,'status','--porcelain','--untracked-files=no')
for x in join['product_paths']:
 p=work/x['path'];actual=digest(p.read_bytes()) if p.exists() else None;assert actual==x['before'],x['path']
 p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes((proposal/'candidate'/x['path']).read_bytes());assert digest(p.read_bytes())==x['final_after']
packet=work/doc
shutil.copytree(proposal,packet)
shutil.copyfile(review,packet/'INDEPENDENT_REVIEW.json')
old=Path('/mnt/development/projects/evidence/otzaria-inspector-completion-integration-20261128')
for name in ('AUTHOR_ATTEMPT1.py','AUTHOR_FAILURE.json'):
 p=packet/'authoring-first-failure'/name;p.parent.mkdir(exist_ok=True);shutil.copyfile(old/name,p)
(packet/'INTEGRATION_SCOPE.json').write_text(json.dumps({'status':'REVIEWED_SOURCE_AND_COMPONENT_EVIDENCE_INTEGRATION','base':base,'product_paths':paths,'completion_repairs_within_same11_paths':3,'independent_review_sha256':sha(review),'source_patch_sha256':sha(proposal/'INTEGRATION.patch'),'close_drain_7b_source_disjoint_unchanged':True,'full_app_accepted':False,'native_accepted':False,'physical_device_accepted':False,'new_tests':0},indent=2,sort_keys=True)+'\n')
all_docs=[p.relative_to(work).as_posix() for p in packet.rglob('*') if p.is_file()]
git(work,'add','-f','--',*paths,doc)
assert set(git(work,'diff','--cached','--name-only').splitlines())==set(paths+all_docs)
git(work,'-c','user.name=Codex','-c','user.email=codex@openai.com','commit','-m','Bind Inspector completion to its original owner and adopt qualified Kit source')
head=git(work,'rev-parse','HEAD');assert git(work,'rev-parse','HEAD^')==base
assert not git(work,'status','--porcelain','--untracked-files=no')
assert set(git(work,'diff','--name-only',base,head).splitlines())==set(paths+all_docs)
source_tree=git(work,'rev-parse','HEAD:Source')
for x in join['product_paths']:assert digest((work/x['path']).read_bytes())==x['final_after']
checkbase();save('ISOLATED_COMMIT.json',{'head':head,'base':base,'branch':branch,'source_tree':source_tree,'product_paths':paths,'docs_files':len(all_docs),'close_drain_7b_source_disjoint_unchanged':True,'actual_current_source_matched':True})
remote=git(work,'ls-remote','origin','refs/heads/'+branch);assert not remote or remote.split()[0]==head,'foreign destination branch'
if not remote:
 r=subprocess.run(['git','-C',str(work),'push','origin','HEAD:refs/heads/'+branch],capture_output=True,text=True,timeout=60)
 scrub=lambda s:re.sub(r'https://[^/@]+@','https://[redacted]@',s)
 save('ISOLATED_PUBLICATION_ATTEMPT.json',{'exit':r.returncode,'stdout':scrub(r.stdout),'stderr':scrub(r.stderr)})
 assert r.returncode==0,'isolated normal push failed'
published=git(work,'ls-remote','origin','refs/heads/'+branch);assert published.split()[0]==head
checkbase();git(root,'merge','--ff-only',head)
assert git(root,'rev-parse','HEAD')==head and not git(root,'status','--porcelain','--untracked-files=no')
for x in join['product_paths']:assert digest((root/x['path']).read_bytes())==x['final_after']
assert git(root,'rev-parse','HEAD:Source')==source_tree
r=subprocess.run(['git','-C',str(root),'push','origin',integration+':refs/heads/'+integration],capture_output=True,text=True,timeout=60)
scrub=lambda s:re.sub(r'https://[^/@]+@','https://[redacted]@',s)
save('INTEGRATION_PUBLICATION_ATTEMPT.json',{'exit':r.returncode,'stdout':scrub(r.stdout),'stderr':scrub(r.stderr)})
assert r.returncode==0,'integration normal push failed'
remote_integration=git(root,'ls-remote','origin','refs/heads/'+integration);assert remote_integration.split()[0]==head
assert git(root,'rev-parse','HEAD')==head and not git(root,'status','--porcelain','--untracked-files=no')
result={'schema':'otzaria.inspector-completion-final-source-publication/1','status':'PUBLISHED_AND_FAST_FORWARDED_EXACT_REVIEWED_SOURCE','head':head,'base':base,'source_tree':source_tree,'canonical_root':str(root),'isolated_root':str(work),'published_branch':published,'published_integration':remote_integration,'kit_revision':'414e0d3e95d53509381d233a23fcdd28ef24167a','source_patch_sha256':sha(proposal/'INTEGRATION.patch'),'review_sha256':sha(review),'product_paths':11,'completion_repairs':3,'close_drain_source_preserved':True,'new_tests':0,'new_compilers':0,'new_native_runs':0,'full_app_accepted':False,'elapsed_seconds':time.monotonic()-start}
save('FINAL_READBACK.json',result);guard();print(json.dumps({'result':result,'receipt':str(evidence/'FINAL_READBACK.json'),'sha256':sha(evidence/'FINAL_READBACK.json')}))
