import pathlib,json,os,subprocess,shutil,datetime,time,hashlib,re,signal,traceback
base=pathlib.Path('/Users/m1/builds/otz-final04-native-20261203')
consumer=base/'consumer-git';provider=base/'provider-git';scratch=base/'annotation-component-build'
ev=base/'annotation-components/resume-3'
ev.mkdir(parents=True,exist_ok=False)
env=dict(os.environ,OTZARIA_COMPONENT_SHARED_ROOT=str(provider))
state={'startedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'consumerCommit':'a7f000545982e5b371e25094add6c4e5d122c4ca','providerCommit':'4cfeb1941dbe84778e04e46b2b13fe1a901f9688','scratchPath':str(scratch),'reuseWarmCompile':True,'expectedTests':{'AnnotationFirstSaveAcceptanceTests':9,'UnifiedAnnotationLedgerAcceptanceTests':13},'commands':[],'commandInvoked':False,'executedTestCases':0,'scope':'Actual original production annotation component and SQLite; not UIKit or full three-app acceptance'}
def stamp():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(): (ev/'result.json').write_text(json.dumps(state,indent=2)+'\n')
def run(name,args,limit):
 s=time.monotonic(); entry={'name':name,'command':args,'startedAt':stamp()};state['commands'].append(entry);save()
 with (ev/(name+'.log')).open('wb') as f:
  proc=subprocess.Popen(args,stdout=f,stderr=subprocess.STDOUT,env=env,start_new_session=True)
  entry['pid']=proc.pid;save()
  try:code=proc.wait(timeout=limit)
  except subprocess.TimeoutExpired:
   entry['timedOut']=True
   os.killpg(proc.pid,signal.SIGTERM)
   try:proc.wait(timeout=5)
   except subprocess.TimeoutExpired:os.killpg(proc.pid,signal.SIGKILL);proc.wait()
   code=124
 entry.update(exitCode=code,durationSeconds=round(time.monotonic()-s,3),finishedAt=stamp());save();return code
try:
 assert subprocess.check_output(['git','-C',str(consumer),'rev-parse','HEAD'],text=True).strip()==state['consumerCommit']
 assert subprocess.check_output(['git','-C',str(provider),'rev-parse','HEAD'],text=True).strip()==state['providerCommit']
 prior=json.loads((base/'annotation-components/ATTEMPT-1-QUALIFICATION.json').read_text())
 assert prior['executedTestCases']==0
 failed=json.loads((base/'annotation-components/resume-2/result.json').read_text())
 assert failed['executedTestCases']==0 and failed['testExitCode']==1
 state['correction']='Canonical original App Group identifiers separated with exact reconstruction; all six complete original storage and identity sources included;86 frozen inputs,32 production; original22 test bodies unchanged'
 state['previousFailureReceipt']=str(base/'annotation-components/resume-2/result.json')
 active=subprocess.run(['pgrep','-fl',str(scratch)],capture_output=True,text=True)
 assert active.returncode==1 and not active.stdout,active.stdout
 mem=subprocess.run(['memory_pressure','-Q'],capture_output=True,text=True,timeout=8)
 match=re.search(r'free percentage:\s*(\d+)%',mem.stdout)
 capacity={'atUTC':stamp(),'freeBytes':shutil.disk_usage(base).free,'load':list(os.getloadavg()),'memoryPressure':mem.stdout,'memoryFreePercentage':int(match.group(1)) if match else None}
 state['capacity']=capacity;save()
 assert capacity['freeBytes']>=8*1024**3,capacity
 assert capacity['memoryFreePercentage'] is not None and capacity['memoryFreePercentage']>=20,capacity
 state['toolchain']={'swift':subprocess.check_output(['swift','--version'],text=True,timeout=20).strip(),'xcode':subprocess.check_output(['xcodebuild','-version'],text=True,timeout=20).strip()};save()
 verify=['python3',str(consumer/'Tests/AnnotationComponents/verify_packet.py'),'--shared-root',str(provider),'--resolved',str(consumer/'Package.resolved')]
 assert run('source-before',verify+['--output',str(ev/'source-before.json')],120)==0
 state['sourcePacketSHA256']=hashlib.sha256((consumer/'Tests/AnnotationComponents/source-inputs.json').read_bytes()).hexdigest()
 assert state['sourcePacketSHA256']=='d780e1f04e95c0e03079eb4e8e8d9a880f32ae78ee98da5cedaacb2b1676a80d'
 state['commandInvoked']=True;save()
 state['testExitCode']=run('native-22',['swift','test','--package-path',str(consumer),'--scratch-path',str(scratch),'-j','1','--filter','AnnotationFirstSaveAcceptanceTests|UnifiedAnnotationLedgerAcceptanceTests','--xunit-output',str(ev/'tests.xml')],900)
 state['afterVerificationExit']=run('source-after',verify+['--output',str(ev/'source-after.json')],120)
 shutil.copyfile(consumer/'Package.resolved',ev/'Package.resolved')
 log=(ev/'native-22.log').read_text()
 state['executedTestCaseStartLines']=[x for x in log.splitlines() if 'Test Case ' in x and ' started' in x]
 state['executedTestCaseOutcomeLines']=[x for x in log.splitlines() if 'Test Case ' in x and (' passed ' in x or ' failed ' in x)]
 state['executedTestCases']=len(state['executedTestCaseStartLines'])
 state['summaryLines']=[x for x in log.splitlines() if 'Executed ' in x or 'Test Suite ' in x or 'error:' in x]
 state['nativeTestLogContains22Pass']=('Executed 22 tests, with 0 failures' in log)
 state['xmlProduced']=(ev/'tests.xml').exists()
except Exception as e:
 state['controllerError']=str(e);state['traceback']=traceback.format_exc()
finally:
 state['finishedAt']=stamp();state['freeAfterBytes']=shutil.disk_usage(base).free
 state['outputs']=[{'path':p.name,'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted(ev.iterdir()) if p.is_file() and p.name!='result.json']
 save()
 print(json.dumps(state))
