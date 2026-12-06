import os,sys
PY='/opt/homebrew/opt/python@3.12/bin/python3.12'
if sys.executable!=PY: os.execv(PY,[PY,'-B',__file__])
import datetime,fcntl,hashlib,json,pathlib,re,shutil,signal,subprocess,time,traceback,types
P=pathlib.Path;W=P('/Users/m1/builds/otz-integration-prepared-source-82e3b3e5/source');R=P('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer');B=P('/Users/m1/builds/otz-glog-modulemap-e4c21e0a');prior=B/'native02';O=B/'native03';O.mkdir()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def save(n,v):(O/n).write_text(json.dumps(v,sort_keys=True,indent=2)+'\n')
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
plan=storage.plan(types.SimpleNamespace(workspace=str(W),project='Maktabah / Otzaria',profile='glog-original-probe-native03-e4c21e0a',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lease=storage.STATE/'leases'/(plan['job_key']+'.json');child=None;rc=1;start=time.monotonic()
rec={**plan,'owner':'/root/build_release','pid':os.getpid(),'child_pid':None,'state':'preparing','started':now(),'estimate_incremental_bytes':512*1024**2,'scope':'Namespace/API import proof using the unchanged Swift PCM driver; reuse prior23 generator controls and successful glog PCM'}
try:
 peers=storage.leases();free=shutil.disk_usage(W).free;required=512*1024**2+4*1024**3+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in peers)
 ps=subprocess.check_output(['ps','-axo','pid,ppid,etime,command'],text=True);native=[x for x in ps.splitlines() if any(z in x for z in ['/usr/bin/xcodebuild','/usr/bin/swift-frontend','/usr/bin/swiftc','/usr/bin/clang -cc1'])]
 vm=subprocess.check_output(['vm_stat'],text=True);page=int(re.search(r'page size of (\d+) bytes',vm).group(1));ram=sum(int(re.search(r'^'+re.escape(n)+r':\s+(\d+)\.',vm,re.M).group(1))*page for n in ['Pages free','Pages inactive','Pages speculative'])
 save('ADMISSION.json',{'at':now(),'free_bytes':free,'required_bytes':required,'peers':peers,'own_bytes':512*1024**2,'os_margin_bytes':4*1024**3,'actual_native':native,'reclaimable_ram_bytes':ram,'minimum_ram_bytes':1024**3});assert free>=required and ram>=1024**3 and not native
 assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=W,text=True).strip()=='38f90968eb4962ae39b1a01b672c8ad9f87e65cc'
 previous=json.loads((prior/'CANDIDATE-SOURCE.json').read_bytes())
 for f,v in previous['files'].items():assert sha(W/f)==v['sha256']
 assert sha(prior/'glog.pcm')=='ac1c9d27e1c53cd1f0527cb69db4b8152ea67823aaa44cd7a6bcd682d070012d'
 assert json.loads((prior/'PCM-RESULT.json').read_bytes())['exit_code']==0
 assert json.loads((prior/'generator/GENERATOR-RESULT.json').read_bytes())['passed']==23
 rec['state']='running';storage.atomic(lease,rec);save('RUNNING.json',rec)
 testpath=W/'Scripts/CI/test-prepared-native-host-source.py';text=testpath.read_text();needle='    def test_exact_original_outputs_and_failed_parent_stay_source_only(self):'
 assert text.count(needle)==1 and 'def test_glog_modulemap_producer_identity_is_required' not in text
 testpath.write_text(text.replace(needle,"    def test_glog_modulemap_producer_identity_is_required(self):\n        import ast\n        name = \"Scripts/CI/glog-textual-headers.rb\"\n        self.assertIn(name, H.PRODUCERS)\n        module = ast.parse((CI / \"reviewed_selected15_vendor.py\").read_text())\n        local_inputs = next(ast.literal_eval(node.value) for node in module.body\n            if isinstance(node, ast.Assign) and any(isinstance(target, ast.Name)\n                and target.id == \"LOCAL_RELEASE_INPUTS\" for target in node.targets))\n        self.assertIn(name, local_inputs)\n        self.capture()\n        self.verify()\n        path = self.f.root / name\n        raw = path.read_bytes()\n        path.write_bytes(raw + b\"\\n# changed producer\\n\")\n        with self.assertRaisesRegex(RuntimeError, \"Prepared producer source changed\"):\n            self.verify()\n        path.write_bytes(raw)\n        path.unlink()\n        with self.assertRaisesRegex(RuntimeError, \"Missing or aliased original prepared input\"):\n            self.verify()\n        path.write_bytes(raw)\n\n"+needle,1))
 env=os.environ.copy();env['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer';env['SDKROOT']='/Applications/Xcode_27.2.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/SDKs/iPhoneSimulator27.2.sdk';env['PYTHONDONTWRITEBYTECODE']='1'
 def execute(name,argv,wd,limit=60):
  global child
  t=time.monotonic()
  with (O/(name+'.stdout.log')).open('xb') as out,(O/(name+'.stderr.log')).open('xb') as err:
   child=subprocess.Popen(argv,cwd=wd,env=env,stdout=out,stderr=err,start_new_session=True)
   rec['child_pid']=child.pid;storage.atomic(lease,rec)
   while child.poll() is None:
    assert shutil.disk_usage(O).free>=4*1024**3
    if time.monotonic()-t>limit:raise TimeoutError(name)
    time.sleep(.2)
  result={'argv':argv,'cwd':str(wd),'exit_code':child.returncode,'elapsed_seconds':round(time.monotonic()-t,4),'stderr_bytes':(O/(name+'.stderr.log')).stat().st_size,'stderr_sha256':sha(O/(name+'.stderr.log'))}
  save(name+'-RESULT.json',result);rec['child_pid']=None;storage.atomic(lease,rec);return result
 identity=execute('PREPARED-IDENTITY',[PY,'-B','Scripts/CI/test-prepared-native-host-source.py','PreparedControls.test_glog_modulemap_producer_identity_is_required','-v'],W)
 assert identity['exit_code']==0,(O/'PREPARED-IDENTITY.stderr.log').read_text()
 view=prior/'candidate-headers';probe=O/'NAMESPACE-PROBE.mm';probe.write_bytes((prior/'NAMESPACE-PROBE.mm').read_bytes())
 modulemap=O/'namespace-probe.modulemap';modulemap.write_text('module GlogNamespaceProbe {\n  header "NAMESPACE-PROBE.mm"\n  export *\n}\n')
 argv=json.loads((prior/'PCM-COMMAND.json').read_bytes())['argv'];oldmap=str(view/'glog.modulemap');oldpcm=str(prior/'glog.pcm')
 changes=[]
 for i,a in enumerate(argv):
  v=str(modulemap) if a==oldmap else str(O/'GlogNamespaceProbe.pcm') if a==oldpcm else 'GlogNamespaceProbe' if i>0 and argv[i-1]=='-module-name' else '-fmodule-name=GlogNamespaceProbe' if a=='-fmodule-name=glog' else a
  if a!=v:changes.append({'index':i,'before':a,'after':v});argv[i]=v
 argv+=['-Xcc','-fmodule-map-file='+oldmap,'-Xcc','-fmodule-file=glog='+oldpcm]
 save('NAMESPACE-COMMAND.json',{'argv':argv,'changes':changes,'added_exact_candidate_import':['-fmodule-map-file='+oldmap,'-fmodule-file=glog='+oldpcm],'probe_sha256':sha(probe),'scope':'Same original Swift driver/module language configuration, assertions in dependent module; no compatibility option removed'})
 outcome=execute('NAMESPACE',argv,O)
 assert outcome['exit_code']==0,(O/'NAMESPACE.stderr.log').read_text()
 failure=json.loads((prior/'ORIGINAL-FAILURE.json').read_bytes())
 for f,v in failure['source_inputs'].items():assert sha(R/f)==v['sha256']
 files=[*previous['files'],'Scripts/CI/test-prepared-native-host-source.py']
 source={f:{'sha256':sha(W/f),'bytes':(W/f).stat().st_size} for f in files}
 (O/'IMPLEMENTATION.patch').write_bytes(subprocess.check_output(['git','diff','--','Podfile','Scripts/CI/prepared_native_host_source.py','Scripts/CI/reviewed_selected15_vendor.py','Scripts/CI/test-prepared-native-host-source.py'],cwd=W))
 result={'status':'PASS','finished':now(),'source':source,'generator_result':{'path':str(prior/'generator/GENERATOR-RESULT.json'),'sha256':sha(prior/'generator/GENERATOR-RESULT.json'),'passed':23,'reused_without_reexecution':True},'glog_pcm':{'path':str(prior/'glog.pcm'),'sha256':sha(prior/'glog.pcm'),'bytes':(prior/'glog.pcm').stat().st_size,'command_result':str(prior/'PCM-RESULT.json'),'reused_without_reexecution':True},'namespace_pcm':{**outcome,'path':str(O/'GlogNamespaceProbe.pcm'),'sha256':sha(O/'GlogNamespaceProbe.pcm'),'bytes':(O/'GlogNamespaceProbe.pcm').stat().st_size},'source_identity_control':identity,'original_hq09_failure_reused':True,'all_original_header_bytes_unchanged':True,'scope':'ORIGINAL_GLOG_GENERATOR_REQUIRED_27_2_PCM_AND_NAMESPACE_API_DELTA','full_app_acceptance':False,'link_runtime_binary_ownership_acceptance':False,'ui_acceptance':False}
 save('RESULT.json',result);rc=0
except BaseException as e:
 save('FAILURE.json',{'at':now(),'error':type(e).__name__+': '+str(e),'traceback':traceback.format_exc()})
 if child is not None and child.poll() is None:
  os.killpg(child.pid,signal.SIGINT)
  try:child.wait(timeout=5)
  except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGTERM);child.wait(timeout=5)
finally:
 rec.update(state='finished',finished=now(),exit_code=rc,child_pid=None,estimate_incremental_bytes=0,elapsed_seconds=round(time.monotonic()-start,4),free_bytes_after=shutil.disk_usage(W).free)
 if lease.exists():storage.atomic(lease,rec)
 save('LEASE-CLOSED.json',rec);lock.close()
 print(json.dumps({'exit_code':rc,'out':str(O),'failure':json.loads((O/'FAILURE.json').read_bytes()) if (O/'FAILURE.json').exists() else None}))
raise SystemExit(rc)
