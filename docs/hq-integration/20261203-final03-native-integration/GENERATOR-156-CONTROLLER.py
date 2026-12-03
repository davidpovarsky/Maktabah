import subprocess,json,pathlib,hashlib,time,importlib.util,os,signal
root=pathlib.Path('/mnt/development/projects/worktrees/Maktabah-otz-final03-native-20261203')
base=['git','-c','gc.auto=0','-c','safe.directory='+str(root),'-c','user.name=OTZ FINAL 03','-c','user.email=otz-final03@localhost','-C',str(root)]
def g(*args):
 r=subprocess.run(base+list(args),capture_output=True,timeout=25)
 if r.returncode: raise RuntimeError(str(args)+': '+r.stderr.decode())
 return r.stdout
assert g('rev-parse','HEAD').decode().strip()=='14dae8a269fc1d6c1907365126a1c79bedf2a67e'
manifest_path='Source/ChavrusaText/SystemIntegration/Targets/targets.json';m=json.loads((root/manifest_path).read_text());engine_path=m['engineSources']
assert len([x for x in (root/engine_path).read_text().splitlines() if x.strip() and not x.startswith('#')])==156
leaf='Source/Otzaria/Storage/ITorahAppGroupIdentifiers.swift';leaf_raw=(root/leaf).read_bytes()
assert hashlib.sha256(leaf_raw).hexdigest()=='22bbf13b90e8caa66ab628c3cb0ffa36697b27719bd1b1d916a372eca3063130'
record=json.loads((root/'docs/hq-integration/20261203-final03-native-integration/SOURCE-MATERIALIZATION.json').read_text())
for entry in g('ls-tree','-r','-z','HEAD').split(b'\0'):
 if not entry:continue
 meta,rawpath=entry.split(b'\t',1);mode,typ,oid=meta.decode().split();path=rawpath.decode()
 if path in record['manifest_inputs'] and typ=='blob' and mode in ['100644','100755']:
  os.chmod(root/path,int(mode,8)&0o777)
cmd=['/usr/bin/python3',str(root/'Scripts/CI/system-integration-targets.py'),'--root',str(root)]
start=time.monotonic();p=subprocess.Popen(cmd,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,start_new_session=True)
try: stdout,stderr=p.communicate(timeout=95)
except subprocess.TimeoutExpired:
 os.killpg(p.pid,signal.SIGTERM);stdout,stderr=p.communicate(timeout=10);raise RuntimeError('Owned generator timed out: '+stdout+stderr)
elapsed=time.monotonic()-start
folder=root/'docs/hq-integration/20261203-final03-native-integration';folder.mkdir(parents=True,exist_ok=True)
(folder/'GENERATOR-156.log').write_text(stdout+stderr)
assert p.returncode==0,(p.returncode,stdout,stderr)
spec=importlib.util.spec_from_file_location('final_targets',root/'Scripts/CI/system-integration-targets.py');gen=importlib.util.module_from_spec(spec);spec.loader.exec_module(gen)
spec=importlib.util.spec_from_file_location('final_project',root/'Scripts/CI/system-integration-project.py');mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod)
project=mod.Project(root/'Maktabah.xcodeproj/project.pbxproj')
coverage={name:sorted(gen.targets_compiling(project,name)) for name in ['ITorahAppGroupIdentifiers.swift','SourceTextIdentity.swift','AnnotationFirstSavePersistence.swift','AnnotationFirstSaveSession.swift']}
expected=sorted(['Maktabah','Maktabah-Direct','Maktabah-iOS','MaktabahSystemIntents','MaktabahAction','MaktabahShare','MaktabahSpotlightPreview'])
assert coverage['ITorahAppGroupIdentifiers.swift']==expected,coverage
assert coverage['SourceTextIdentity.swift']==sorted(expected+['Maktabah-iOSUITests']),coverage
for name in ['AnnotationFirstSavePersistence.swift','AnnotationFirstSaveSession.swift']: assert coverage[name]==['Maktabah-iOS'],coverage
view='Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift'
view_before=hashlib.sha256((root/view).read_bytes()).hexdigest()
parsecmd=['/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc','-frontend','-parse','-target','arm64-apple-ios27.0',str(root/view)]
t=time.monotonic();v=subprocess.run(parsecmd,capture_output=True,text=True,timeout=25)
assert hashlib.sha256((root/view).read_bytes()).hexdigest()==view_before
view_result={'source_sha256':view_before,'command':parsecmd,'exit_code':v.returncode,'duration_seconds':time.monotonic()-t,'stdout':v.stdout,'stderr':v.stderr,'scope':'Changed final auto-merged View syntax only. Session unchanged from prior recorded parse and not repeated; no typecheck or UI acceptance.'}
(folder/'FINAL-HOST-VIEW-SYNTAX.json').write_text(json.dumps(view_result,ensure_ascii=False,indent=2)+'\n')
assert v.returncode==0,view_result
result={'schema':'otz-final03-original-target-projection/1','source_before_projection':'14dae8a269fc1d6c1907365126a1c79bedf2a67e','incoming_original_shared':'d7bf37267f4a26878146a45133292a5352f9ae3d','command':cmd,'exit_code':p.returncode,'elapsed_seconds':elapsed,'engine_source_count':156,'canonical_leaf_sha256':hashlib.sha256(leaf_raw).hexdigest(),'targets':coverage,'pbx_sha256':hashlib.sha256((root/'Maktabah.xcodeproj/project.pbxproj').read_bytes()).hexdigest(),'native_build':'NOT_RUN','native_os_acceptance':'NOT_RUN','package_owned_four_added_to_app':False,'original_component22_repeated':False,'scope':'Existing original generator and source graph only. Seven actual consumer targets receive the original canonical leaf; two original FirstSave sources belong to iOS only.'}
(folder/'PROJECT-156.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
paths=[str((folder/'GENERATOR-156-SPARSE-FAILURE.log').relative_to(root)),str((folder/'SOURCE-MATERIALIZATION.json').relative_to(root)),manifest_path,engine_path,'Maktabah.xcodeproj/project.pbxproj',str((folder/'GENERATOR-156.log').relative_to(root)),str((folder/'FINAL-HOST-VIEW-SYNTAX.json').relative_to(root)),str((folder/'PROJECT-156.json').relative_to(root))]
g('add','--sparse',*paths);g('diff','--cached','--check')
print(g('commit','-m','Project original storage identity into all seven native consumers').decode())
print(json.dumps(result))
print(json.dumps({'head':g('rev-parse','HEAD').decode().strip(),'tree':g('rev-parse','HEAD^{tree}').decode().strip(),'status':g('status','--short').decode()}))
