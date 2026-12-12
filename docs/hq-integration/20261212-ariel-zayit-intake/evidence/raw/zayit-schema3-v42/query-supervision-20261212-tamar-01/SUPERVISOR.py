import os,sys,json,time,signal,pathlib,subprocess,hashlib,shutil,datetime
B=pathlib.Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
W=B/'search-zayit-publication'
RUNNER=W/'Tests/HQ/search/run_current_zayit_schema3_queries.py'
O=B/'native-build/zayit-schema3-v42/native-query-01'
E=B/'native-build/zayit-schema3-v42/query-supervision-20261212-tamar-01'
START=time.monotonic()
WHOLE=240
CLOSE=15
WORK=WHOLE-CLOSE
ENTRY_MEMORY=int(2.5*1024**3)
RUN_MEMORY=1024**3
MAX_RSS=768*1024**2
MAX_NEW=16*1024**2
DISK_MIN=1024**3
PAGE=os.sysconf('SC_PAGE_SIZE')
CONV,AGENT,RUN=sys.argv[1:4]
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1048576),b''):h.update(b)
 return h.hexdigest()
def available():
 for s in open('/proc/meminfo'):
  if s.startswith('MemAvailable:'):return int(s.split()[1])*1024
 raise RuntimeError('MemAvailable missing')
def processes(pgid=None):
 rows=[]
 for d in pathlib.Path('/proc').iterdir():
  if not d.name.isdigit():continue
  try:
   fields=(d/'stat').read_text().rsplit(') ',1)[1].split()
   pid=int(d.name);grp=int(fields[2]);cmd=(d/'cmdline').read_bytes().replace(b'\x00',b' ').decode(errors='replace')
   if pgid is not None and grp!=pgid:continue
   rss=int((d/'statm').read_text().split()[1])*PAGE
   rows.append({'pid':pid,'ppid':int(fields[1]),'pgid':grp,'state':fields[0],'rss':rss,'command':cmd[:500]})
  except (FileNotFoundError,ProcessLookupError,PermissionError,IndexError):pass
 return rows
def owned_rows(pgid):
 rows=processes(pgid)
 me=next((r for r in processes(os.getpgrp()) if r['pid']==os.getpid()),None)
 if me and all(r['pid']!=os.getpid() for r in rows):rows.append(me)
 return rows
def new_size():
 return sum(p.stat().st_size for root in (E,O) if root.exists() for p in root.rglob('*') if p.is_file())
def save(n,obj):
 (E/n).write_text(json.dumps(obj,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
entry={'utc':now(),'diskFree':shutil.disk_usage(B).free,'memAvailable':available(),'load':os.getloadavg(),'supervisorPid':os.getpid()}
assert not O.exists(),'original query output already exists'
assert not E.exists(),'supervision evidence already exists'
assert entry['diskFree']>=DISK_MIN,entry
assert entry['memAvailable']>=ENTRY_MEMORY,entry
conflicts=[r for r in processes() if r['pid']!=os.getpid() and any(t in r['command'] for t in ('current-zayit-ffi-consumer','zayit-index-builder','run_current_zayit_schema3_queries.py'))]
assert not conflicts,conflicts
assert sha(RUNNER)=='44faa1ec6eaded7664ce8060ca174e9b14723cd441746acca3f00bb259dc75f3'
head=subprocess.check_output(['git','-C',str(W),'rev-parse','HEAD'],text=True).strip()
assert head=='3faf1eaa236deff7c24a3e76a51340c289089171',head
assert not subprocess.check_output(['git','-C',str(W),'status','--porcelain']).strip()
consumer=B/'native-build/zayit-source-admission/build-01/closed-binaries/current-zayit-ffi-consumer'
lex=B/'datasets/lexical-v0.4.1/lexical.db'
assert sha(consumer)=='1d632308e1c6b2a501dec2aacf6d6a931bc04eb839d32412a957f276d5756554'
assert sha(lex)=='b42e36626802629fed178068e8cf11f0f034d6f24ae3b72ac9999b9311bf299f'
assert shutil.disk_usage(B).free>=DISK_MIN and available()>=ENTRY_MEMORY,'admission resources changed'
E.mkdir()
(E/'SUPERVISOR.py').write_bytes(pathlib.Path(__file__).read_bytes())
admission={'identity':{'name':'תמר','conversation_id':CONV,'agent_id':AGENT,'run_id':RUN},'entry':entry,'limits':{'cpuAffinity':[2],'wholeSeconds':WHOLE,'workSeconds':WORK,'closureSeconds':CLOSE,'entryMemAvailableBytes':ENTRY_MEMORY,'runtimeMemAvailableBytes':RUN_MEMORY,'maxOwnedRSSBytes':MAX_RSS,'minimumDiskFreeBytes':DISK_MIN,'maximumNewEvidenceBytes':MAX_NEW},'originalRunner':{'path':str(RUNNER),'sha256':sha(RUNNER),'head':head,'assertionsUnchanged':True,'frameSeconds':120,'processWaitSeconds':15},'producerMinimumDiskReserveBytes':7*1024**3,'producerRerun':False,'producerReserveAltered':False,'scope':'One previously unexecuted original schema3 full-v42 query. No compile, index rebuild, package, Apple or release.'}
save('ADMISSION.json',admission)
cmd=['taskset','-c','2','/usr/bin/python3',str(RUNNER)]
proc=None;points=[];peak=0;stop=None;exitcode=None;beforeClosed=None
try:
 with (E/'stdout.log').open('wb') as out,(E/'stderr.log').open('wb') as err:
  proc=subprocess.Popen(cmd,cwd=str(W),stdout=out,stderr=err,start_new_session=True,env=dict(os.environ,PYTHONDONTWRITEBYTECODE='1'))
  save('START.json',{'utc':now(),'pid':proc.pid,'pgid':proc.pid,'command':cmd,'supervisorPid':os.getpid()})
  print(json.dumps({'event':'started','utc':now(),'pid':proc.pid,'pgid':proc.pid,'evidence':str(E)}),flush=True)
  while proc.poll() is None:
   rows=owned_rows(proc.pid);rss=sum(r['rss'] for r in rows if r['state']!='Z');peak=max(peak,rss)
   mem=available();disk=shutil.disk_usage(B).free;size=new_size();elapsed=time.monotonic()-START
   points.append({'elapsed':round(elapsed,3),'rss':rss,'memAvailable':mem,'diskFree':disk,'newBytes':size,'pids':[r['pid'] for r in rows]})
   if rss>MAX_RSS:stop='owned RSS exceeded768MiB'
   elif mem<RUN_MEMORY:stop='MemAvailable below1GiB'
   elif disk<DISK_MIN:stop='disk free below1GiB'
   elif size>MAX_NEW:stop='new evidence exceeded16MiB'
   elif elapsed>=WORK:stop='external whole240s cap with15s closure reserve'
   if stop:
    os.killpg(proc.pid,signal.SIGTERM)
    break
   time.sleep(0.25)
  remaining=max(0.1,WHOLE-(time.monotonic()-START))
  try:exitcode=proc.wait(timeout=min(CLOSE,remaining))
  except subprocess.TimeoutExpired:
   stop=stop or 'terminal closure timeout'
   os.killpg(proc.pid,signal.SIGKILL)
   exitcode=proc.wait(timeout=max(0.1,WHOLE-(time.monotonic()-START)))
 finallyRows=processes(proc.pid)
 if any(r['state']!='Z' for r in finallyRows):
  stop=stop or 'remaining native process after runner exit'
  os.killpg(proc.pid,signal.SIGTERM)
  deadline=min(START+WHOLE,time.monotonic()+CLOSE)
  while time.monotonic()<deadline and any(r['state']!='Z' for r in processes(proc.pid)):time.sleep(0.25)
  if any(r['state']!='Z' for r in processes(proc.pid)):os.killpg(proc.pid,signal.SIGKILL)
 beforeClosed=processes(proc.pid);time.sleep(0.25);afterClosed=processes(proc.pid)
 live=[r for r in afterClosed if r['state']!='Z']
 original=json.loads((O/'RESULT.json').read_text()) if (O/'RESULT.json').is_file() else None
 originalPass=bool(original and original.get('status')=='PASS' and original.get('failed')==0)
 summary={'status':'PASS' if exitcode==0 and originalPass and not stop and not live else 'FAILED','utc':now(),'exit':exitcode,'stopReason':stop,'elapsedSeconds':time.monotonic()-START,'peakOwnedRSSBytes':peak,'newEvidenceBytesBeforeFinalReceipt':new_size(),'diskFreeAfter':shutil.disk_usage(B).free,'memAvailableAfter':available(),'pid':proc.pid,'pgid':proc.pid,'originalResult':{'path':str(O/'RESULT.json'),'sha256':sha(O/'RESULT.json'),'status':original.get('status'),'passed':original.get('passed'),'failed':original.get('failed')} if original else None,'closureSamples':[beforeClosed,afterClosed],'allOwnedProcessesClosed':not beforeClosed and not afterClosed,'originalRunnerUnchanged':sha(RUNNER)==admission['originalRunner']['sha256'],'newSourceOrCorpusBuild':False,'scope':admission['scope']}
 save('RESOURCE-SAMPLES.json',points)
 save('RESULT.json',summary)
 print(json.dumps(summary,ensure_ascii=False),flush=True)
 raise SystemExit(0 if summary['status']=='PASS' else 1)
except Exception as e:
 if proc and proc.poll() is None:
  try:os.killpg(proc.pid,signal.SIGTERM);proc.wait(timeout=10)
  except Exception:
   try:os.killpg(proc.pid,signal.SIGKILL);proc.wait(timeout=2)
   except Exception:pass
 save('SUPERVISOR-ERROR.json',{'utc':now(),'error':repr(e),'elapsedSeconds':time.monotonic()-START,'pid':proc.pid if proc else None,'peakRSS':peak})
 raise
