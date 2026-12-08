import pathlib,subprocess,json,hashlib,ast,runpy
w=pathlib.Path('/Users/m1/builds/otz-original-namespace-475cf768/source')
scope=json.loads((w.parent/'RELOCATION-SCOPE.json').read_text())
base=scope['base']; mapping={r['old']:r['new'] for r in scope['moves']}
def git(*a):return subprocess.check_output(['git','-C',str(w),*a])
def parse(raw):
 p=subprocess.run(['/usr/bin/plutil','-convert','json','-o','-','--','-'],input=raw,capture_output=True,check=True)
 return json.loads(p.stdout)
def rewrite(raw,relative=False):
 for old,new in mapping.items():
  raw=raw.replace(old.encode(),new.encode())
  if relative:raw=raw.replace(old.removeprefix('Source/').encode(),new.removeprefix('Source/').encode())
 return raw
project='Maktabah.xcodeproj/project.pbxproj'
oldraw=git('show',base+':'+project);newraw=(w/project).read_bytes()
assert rewrite(oldraw)==newraw
old=parse(oldraw);new=parse(newraw);assert old.keys()==new.keys() and set(old['objects'])==set(new['objects'])
changed_objects={}
for k,a in old['objects'].items():
 b=new['objects'][k]
 if a!=b:
  assert a['isa']==b['isa']=='PBXFileReference' and a['sourceTree']==b['sourceTree']=='SOURCE_ROOT'
  assert a['path'] in mapping and b['path']==mapping[a['path']]
  assert {p:v for p,v in a.items() if p!='path'}=={p:v for p,v in b.items() if p!='path'}
  changed_objects[k]={'before':a['path'],'after':b['path']}
members={}
for path,destination in mapping.items():
 refs={k for k,a in old['objects'].items() if a.get('isa')=='PBXFileReference' and a.get('path')==path}
 assert refs and refs=={k for k,a in new['objects'].items() if a.get('isa')=='PBXFileReference' and a.get('path')==destination}
 uses=[]
 for target_id,t in old['objects'].items():
  if t.get('isa')!='PBXNativeTarget':continue
  for phase_id in t.get('buildPhases',[]):
   phase=old['objects'][phase_id]
   if phase.get('isa')!='PBXSourcesBuildPhase':continue
   for build_id in phase.get('files',[]):
    build=old['objects'][build_id]
    if build.get('fileRef') in refs:
     assert t==new['objects'][target_id] and phase==new['objects'][phase_id] and build==new['objects'][build_id]
     uses.append({'target':t['name'],'target_id':target_id,'phase_id':phase_id,'build_id':build_id,'file_ref':build['fileRef']})
 assert uses
 members[path]={'destination':destination,'file_references':sorted(refs),'source_memberships':uses}
for r in scope['moves']:
 assert not (w/r['old']).exists()
 raw=(w/r['new']).read_bytes()
 assert raw==git('show',base+':'+r['old']) and hashlib.sha256(raw).hexdigest()==r['sha256']
for p in scope['active_path_updates']:
 assert (w/p).read_bytes()==rewrite(git('show',base+':'+p),relative=p=='Package.swift'),p
 if p.endswith('.py'):ast.parse((w/p).read_text())
for p in scope['historical_contracts_unchanged']:
 assert (w/p).read_bytes()==git('show',base+':'+p),p
pins=json.loads((w/'Scripts/CI/study-original-provider-derivation.inputs.json').read_text())
provider={}
for p in pins['providerObjects']:
 a=git('rev-parse',pins['derivationSource']+':'+p).decode().strip();b=git('rev-parse','HEAD:'+p).decode().strip()
 assert a==b
 # No staged or unstaged product changes under any pinned provider path.
 assert not git('diff','HEAD','--name-only','--',p).strip()
 provider[p]=a
result={'status':'EXACT_RELOCATION_AND_NATIVE_TARGET_MEMBERSHIP_PASS_NOT_COMPILED','base':base,'moved_files':scope['moves'],'pbx_object_count':len(old['objects']),'pbx_changed_objects':changed_objects,'pbx_all_other_objects_equal':True,'memberships':members,'active_path_updates':scope['active_path_updates'],'provider_derivation_source':pins['derivationSource'],'unchanged_provider_objects':provider,'provider_rederivation_required':False,'historical_contracts_unchanged':scope['historical_contracts_unchanged'],'native_compilation':'NOT_RUN','native_tests':'NOT_RUN','archive':False,'distribution':False}
out=w.parent/'validation01';out.mkdir(exist_ok=False)
for name,args in [('original-project-membership',['/opt/homebrew/opt/python@3.12/bin/python3.12','-B','Scripts/CI/verify-otzaria-xcode-project.py']),('original-source-separation',['/opt/homebrew/opt/python@3.12/bin/python3.12','-B','-c',"import pathlib,json,runpy; w=pathlib.Path.cwd(); m=runpy.run_path(str(w/'Tests/AnnotationComponents/verify_packet.py')); m['verify_separation'](w,json.loads((w/'Tests/AnnotationComponents/source-separation.json').read_text())); print('ORIGINAL_SOURCE_RECONSTRUCTION_PASS')"])]:
 p=subprocess.run(args,cwd=w,capture_output=True,text=True)
 (out/(name+'.stdout.log')).write_text(p.stdout);(out/(name+'.stderr.log')).write_text(p.stderr)
 result[name]={'returncode':p.returncode,'stdout':p.stdout,'stderr':p.stderr}
(out/'RESULT.json').write_text(json.dumps(result,sort_keys=True,indent=2)+'\n')
print(json.dumps({'status':result['status'],'project_objects':result['pbx_object_count'],'changed_file_refs':len(changed_objects),'memberships':{p:[r['target'] for r in v['source_memberships']] for p,v in members.items()},'provider_pins':len(provider),'original_project_gate':result['original-project-membership'],'original_source_reconstruction':result['original-source-separation'],'evidence':str(out)},indent=2))
