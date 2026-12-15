#!/usr/bin/env python3
"""Finite current-source Firefox acceptance using the unchanged V4 browser gates.

The explicit build binding and manifest must identify the new captured artifact.
The retained original authority database and room quota cannot be replaced.
"""
import argparse,datetime,hashlib,ipaddress,json,os,pathlib,re,secrets,shutil,signal,socket,sqlite3,subprocess,sys,time,urllib.request
P=pathlib.Path
os.umask(0o077)
ROOT=P(__file__).resolve().parents[2]
EXPECTED_PACKAGER='5a2a196ae72381ab116838a8236ec44bae779894c81ba9527ba9592cc1284810'
EXPECTED_DRIVER='78b7241e5101f5029e7af4bf3b704f7c7cdad23a4df0303db8d5de7a76a70fc8'
ORIGINAL_AUTHORITY=P('/mnt/development/projects/itorah-meetings-f3696f61/Meetings')
EXPECTED_BACKEND={'server/store.py':'a033da0441f1cc1fa8d071024509023aed25a506707028f000b93edf736f0a9e','server/broker.py':'536c76b92d8bf9d8d367ab9cb95f11fce7fbb048c2e8c5429f7766245c4b17fd'}
def sha(p):return hashlib.sha256(P(p).read_bytes()).hexdigest()
def now():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def write(p,v):p.write_text(json.dumps(v,ensure_ascii=False,indent=2)+'\n')
def require(v,m):
 if not v:raise RuntimeError(m)
def info(pid):
 try:
  s=(P('/proc')/str(pid)/'stat').read_text().rsplit(')',1)[1].split()
  return {'pid':pid,'start':s[19],'state':s[0],'parent':int(s[1]),'group':int(s[2])}
 except (FileNotFoundError,ProcessLookupError,IndexError):return None
def alive(row):
 actual=info(row['pid']);return actual is not None and actual['start']==row['start'] and actual['state']!='Z'
def capacity(db):
 with sqlite3.connect(db.as_uri()+'?mode=ro',uri=True) as c:
  t=int(time.time());used,oldest=c.execute('SELECT count(*),min(issued) FROM rooms WHERE issued>=?',(t-86400,)).fetchone()
 return {'observedUnix':t,'used':used,'limit':16,'windowSeconds':86400,'remaining':16-used,'nextNaturalSlotUnix':oldest+86401 if used>=16 and oldest else None,'readOnly':True}
def rtc_interface_binding(name):
 if name is None:return {'interface':None,'nodeIP':'127.0.0.1'}
 require(re.fullmatch(r'[A-Za-z0-9_.:-]{1,32}',name) is not None,'invalid RTC interface name')
 result=subprocess.run(['ip','-j','-4','address','show','dev',name],capture_output=True,text=True,check=True,timeout=5)
 rows=json.loads(result.stdout)
 require(len(rows)==1 and rows[0].get('ifname')==name and 'UP' in rows[0].get('flags',[]),'RTC interface is not uniquely active')
 addresses=[x['local'] for x in rows[0].get('addr_info',[]) if x.get('family')=='inet' and x.get('scope')=='global']
 require(len(addresses)==1,'RTC interface needs exactly one global-scope IPv4 address')
 address=ipaddress.IPv4Address(addresses[0])
 require(address.is_private and not address.is_loopback and not address.is_link_local and not address.is_multicast and not address.is_unspecified,'RTC comparison requires a private non-loopback interface address')
 return {'interface':name,'nodeIP':str(address)}
def probe(port,udp=False,address='127.0.0.1'):
 with socket.socket(socket.AF_INET,socket.SOCK_DGRAM if udp else socket.SOCK_STREAM) as s:
  if not udp:s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
  s.bind((address,port))
def verify_package(source,candidate):
 result=subprocess.run([sys.executable,str(source/'deploy/package-candidate.py'),'verify','--candidate',str(candidate)],cwd=source,capture_output=True,text=True,timeout=20)
 require(result.returncode==0,'original candidate verifier failed')
 return json.loads(result.stdout)
class CompletedPhase(Exception):pass

def main():
 ap=argparse.ArgumentParser()
 ap.add_argument('--source-root',required=True,type=P);ap.add_argument('--candidate',required=True,type=P)
 ap.add_argument('--playwright-package',required=True,type=P);ap.add_argument('--livekit-client-license',required=True,type=P)
 ap.add_argument('--build-binding',required=True,type=P);ap.add_argument('--manifest-sha256',required=True)
 ap.add_argument('--authority-root',required=True,type=P)
 ap.add_argument('--execute',action='store_true')
 ap.add_argument('--rtc-mdns',action='store_true',help='Enable original LiveKit mDNS support for this private diagnostic attempt only')
 ap.add_argument('--rtc-interface',help='Align original RTC advertisement with one measured private local interface')
 ap.add_argument('--rtc-debug',action='store_true',help='Keep private original LiveKit/Pion diagnostic logs; no raw trace publication')
 args=ap.parse_args()
 source=args.source_root.resolve(strict=True);candidate=args.candidate.resolve(strict=True)
 package=args.playwright_package.resolve(strict=True);licensefile=args.livekit_client_license.resolve(strict=True)
 run='firefox-current-source-v5-'+datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'-'+secrets.token_hex(3)
 out=ROOT/'docs/evidence/ui'/run;out.mkdir(parents=True,exist_ok=False)
 private=ROOT/'.runtime/firefox-v4'/run
 report={'schemaVersion':1,'run':run,'startedAtUTC':now(),'executeRequested':args.execute,'rtcMDNSEnabled':args.rtc_mdns,'rtcInterfaceRequested':args.rtc_interface,'rtcDebugLogging':args.rtc_debug,'networkIsolationClaimed':False,'publicInternetAcceptanceClaimed':False,'status':'PREPARING','roomCreated':False,'issuerInvoked':False,'publicDeployment':False,'newBuild':True,'ownedProcesses':[],'cleanupSignals':[]}
 started=time.monotonic();jobs=[];known={};logs=[];proof=None;binding=None
 def track():
  queue=[r for r in [*report['ownedProcesses'],*known.values()] if alive(r)];seen=set()
  while queue:
   parent=queue.pop();pid=parent['pid']
   if pid in seen or not alive(parent):continue
   seen.add(pid)
   try:children=(P('/proc')/str(pid)/'task'/str(pid)/'children').read_text().split()
   except (FileNotFoundError,ProcessLookupError):continue
   for child in children:
    row=info(int(child))
    if row is not None and row['parent']==pid:
     known[row['pid']]=row;queue.append(row)
 def signal_exact(row,sig):
  if alive(row):
   try:os.kill(row['pid'],sig);report['cleanupSignals'].append({'pid':row['pid'],'start':row['start'],'signal':int(sig)})
   except ProcessLookupError:pass
 def start(name,command,env=None):
  log=(private/(name+'.log')).open('wb');logs.append(log)
  proc=subprocess.Popen(command,cwd=source,env=env,stdin=subprocess.DEVNULL,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
  row=info(proc.pid);require(row is not None,name+' vanished on launch')
  row.update({'name':name})
  jobs.append(proc);report['ownedProcesses'].append(row);return proc
 def healthy(ports,seconds):
  pending=set(ports);deadline=time.monotonic()+seconds
  while pending and time.monotonic()<deadline:
   track();require(all(p.poll() is None for p in jobs),'owned service exited during readiness')
   for port in list(pending):
    try:
     with socket.create_connection(('127.0.0.1',port),timeout=.2):pending.remove(port)
    except OSError:pass
   if pending:time.sleep(.1)
  require(not pending,'private endpoint readiness timeout')
 try:
  require(source==ROOT,'current source must match the V5 evidence checkout')
  authority=args.authority_root.resolve(strict=True)
  require(authority==ORIGINAL_AUTHORITY.resolve(strict=True),'original authority root must be retained')
  require(re.fullmatch(r'[a-f0-9]{64}',args.manifest_sha256) is not None,'explicit manifest hash required')
  report['sourceRoot']=str(source);report['candidate']=str(candidate)
  require(sha(candidate/'candidate-manifest.json')==args.manifest_sha256,'sealed manifest differs from explicit acceptance binding')
  require(sha(source/'deploy/package-candidate.py')==EXPECTED_PACKAGER,'original verifier changed')
  report['sealedBefore']=verify_package(source,candidate)
  binding_path=args.build_binding.resolve(strict=True)
  require(binding_path.is_relative_to(source/'docs/evidence/build'),'new binding must belong to the source build evidence')
  binding=json.loads(binding_path.read_text())
  require(binding.get('schemaVersion')==1 and binding.get('kind')=='itorah-meetings-final-scroll-binding','unsupported build binding')
  require(report['sealedBefore']['buildID']==binding['expectedBuildID'],'candidate build differs from explicit binding')
  evidence=(source/binding['evidenceDirectory']).resolve(strict=True)
  require(evidence.is_relative_to(source/'docs/evidence/build'),'build evidence must remain in source checkout')
  require(sha(evidence/'build-source.json')==binding['expectedBuildSourceSHA256'],'build source receipt changed')
  require(sha(evidence/'build-artifact.json')==binding['expectedBuildArtifactSHA256'],'build artifact receipt changed')
  snapshot=json.loads((evidence/'build-source.json').read_text());inputs=snapshot['source']
  require(snapshot['sourceCommit']==binding['expectedProductSourceCommit'],'product source commit differs')
  require(binding['expectedSourceInputCount']==39 and len(inputs)==39 and all(sha(source/p)==h for p,h in inputs.items()),'39 accepted current source inputs changed')
  require(binding['roomCapacity']=={'limit':16,'windowSeconds':86400,'resetAllowed':False},'original room quota must be preserved')
  report['buildBinding']={'path':str(binding_path),'sha256':sha(binding_path),'buildID':binding['expectedBuildID'],'sourceCommit':binding['expectedProductSourceCommit']}
  require(all(sha(source/p)==h for p,h in EXPECTED_BACKEND.items()),'original canonical backend changed')
  require(sha(source/'upstream/livekit-meet/LICENSE')=='cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30','first original fixture changed')
  require(sha(licensefile)=='09e8a9bcec8067104652c168685ab0931e7868f9c8284b66f5ae6edae5f1130b','second original fixture changed')
  driver=ROOT/'tests/e2e/study-sync-firefox-v4.mjs'
  require(sha(driver)==EXPECTED_DRIVER,'original Firefox acceptance driver changed')
  subprocess.run(['/usr/local/bin/node','--check',str(driver)],check=True,capture_output=True,timeout=5)
  original_db=authority/'.runtime/acceptance/meetings.sqlite3'
  require(original_db.is_file(),'retained original authority database unavailable')
  acceptance=source/'.runtime/acceptance'
  if not acceptance.exists() and not acceptance.is_symlink():acceptance.symlink_to(authority/'.runtime/acceptance',target_is_directory=True)
  db=source/'.runtime/acceptance/meetings.sqlite3'
  require(db.samefile(original_db),'refuse an alternate authority database or a reset quota')
  report['originalAuthority']={'root':str(authority),'databasePath':str(original_db),'sameFile':True,'databaseCopied':False,'quotaReset':False}
  report['capacityBefore']=capacity(db);report['sourceInputsVerified']=39
  rtc_binding=rtc_interface_binding(args.rtc_interface);report['rtcBinding']={'interface':rtc_binding['interface'],'addressClass':'private-ipv4' if rtc_binding['interface'] else 'loopback-ipv4','addressSelection':'exactly-one-active-interface-global-ipv4' if rtc_binding['interface'] else 'original-loopback-default'}
  report['driverSHA256']=sha(driver);report['runnerSHA256']=sha(P(__file__))
  report['rtcMetadataSHA256']=sha(ROOT/'tests/e2e/rtc-stats-metadata.mjs')
  report['livekitBinarySHA256']=sha(authority/'.runtime/bin/livekit-1.14.0/livekit-server')
  report['packagerSHA256']=EXPECTED_PACKAGER;report['backendSource']=EXPECTED_BACKEND
  mem=int(next(x.split()[1] for x in P('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')))*1024
  report['resources']={'MemAvailable':mem,'diskFree':shutil.disk_usage(ROOT).free}
  require(mem>3*1024**3 and report['resources']['diskFree']>256*1024**2,'insufficient measured resource margin')
  if not args.execute:
   report['status']='PREFLIGHT_PASS';report['executionReady']=report['capacityBefore']['remaining']>=1
   raise CompletedPhase()
  if report['capacityBefore']['remaining']<1:
   report['status']='BLOCKED_ORIGINAL_ROOM_CAP';raise CompletedPhase()
  require(not (source/'.runtime/acceptance/processes.json').exists(),'another original stack receipt exists')
  for port in (4317,4318,18496,18497,18498):probe(port)
  probe(18499,True)
  if rtc_binding['interface'] is not None:
   probe(18498,address=rtc_binding['nodeIP']);probe(18499,True,rtc_binding['nodeIP'])
  private.mkdir(parents=True,exist_ok=False)
  (private/'.storage-pin').write_text('Aviv V5 current-source Firefox acceptance; original authority/quota preserved.\n')
  execution=private/'execution';shutil.copytree(candidate,execution,symlinks=True)
  report['executionBefore']=verify_package(source,execution)
  artifact=execution/'web/apps/meetings/.next'
  key='test_'+secrets.token_hex(12);secret=secrets.token_urlsafe(36)
  config={'mode':'private-staging','key':key,'secret':secret,'url':'wss://localhost:18496','adminURL':'http://127.0.0.1:18497','allowLocalhost':True,'origins':['http://127.0.0.1:4317','http://localhost:4317'],'pathPrefix':'','maxFileBytes':20971520,'maxRoomBytes':104857600,'roomTTL':86400}
  write(private/'broker.json',config)
  (private/'livekit.yaml').write_text('port: 18497\nbind_addresses:\n  - 127.0.0.1\nrtc:\n  tcp_port: 18498\n  udp_port: 18499\n  use_external_ip: false\n  node_ip: '+rtc_binding['nodeIP']+'\n  enable_loopback_candidate: true\n  use_mdns: '+str(args.rtc_mdns).lower()+('\n  interfaces:\n    includes:\n      - '+rtc_binding['interface'] if rtc_binding['interface'] else '')+'\nkeys:\n  '+key+': '+secret+'\nlogging:\n  level: '+('debug' if args.rtc_debug else 'error')+'\n  pion_level: '+('debug' if args.rtc_debug else 'error')+'\n')
  subprocess.run(['openssl','req','-x509','-newkey','ec','-pkeyopt','ec_paramgen_curve:P-256','-nodes','-keyout',str(private/'tls-key.pem'),'-out',str(private/'tls-cert.pem'),'-days','1','-subj','/CN=localhost','-addext','subjectAltName=DNS:localhost,IP:127.0.0.1'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True,timeout=10)
  start('livekit',[str(authority/'.runtime/bin/livekit-1.14.0/livekit-server'),'--config',str(private/'livekit.yaml')])
  start('tls',[sys.executable,str(source/'tests/e2e/tls-proxy.py'),str(private/'tls-cert.pem'),str(private/'tls-key.pem')])
  start('broker',[sys.executable,str(source/'server/broker.py'),'--db',str(db),'serve','--config',str(private/'broker.json'),'--storage',str(source/'.runtime/acceptance/content'),'--port','4318'])
  env=os.environ.copy();env.update({'HOSTNAME':'127.0.0.1','PORT':'4317','MEETINGS_WEB_ORIGIN':'http://127.0.0.1:4317','MEETINGS_BROKER_ORIGIN':'http://127.0.0.1:4318','NEXT_TELEMETRY_DISABLED':'1'})
  start('web',['/usr/local/bin/node',str(execution/'web/apps/meetings/server.js')],env)
  healthy((4317,4318,18496,18497),12)
  with urllib.request.urlopen('http://127.0.0.1:4317/',timeout=5) as response:require(response.status==200,'original frontend HTTP readiness failed')
  # /proc/cmdline can briefly be empty while exec is still settling.
  # Bind it only after the exact owned services reached readiness, and retain
  # the mandatory nonempty digest comparison in the browser driver.
  for row in report['ownedProcesses']:
   require(alive(row),'owned process identity changed before cmdline binding')
   command_bytes=(P('/proc')/str(row['pid'])/'cmdline').read_bytes()
   require(command_bytes and alive(row),'empty cmdline or changed owned process after readiness')
   row['commandSHA256']=hashlib.sha256(command_bytes).hexdigest()
   row['commandBoundAfterReadiness']=True
  proof={'kind':'orly-v4-owned-firefox-stack','state':'active','createdAtUTC':now(),'sourceRoot':str(source),'artifactRoot':str(artifact),'databasePath':str(db),'roomLimit':16,'windowSeconds':86400,'driverSHA256':sha(driver),'processes':report['ownedProcesses'].copy()}
  write(private/'owned-stack.json',proof)
  binding={k:v for k,v in binding.items() if k not in ('loadedWebReceipt','loadedBrokerReceipt','readOnlyPreparation','expectedUsedRoomReservationsBeforeEngine','preparedAt')}
  binding.update({'preparedAt':now(),'approvedDriverSHA256':sha(driver),'loadedStackReceipt':str(private/'owned-stack.json'),'originalBuildReused':False,'unchangedV4FirefoxDriver':True})
  write(private/'binding.json',binding);write(out/'binding.json',binding)
  env.update({'MEETINGS_SOURCE_ROOT':str(source),'MEETINGS_WEB_ARTIFACT':str(artifact),'MEETINGS_PLAYWRIGHT_PACKAGE':str(package),'MEETINGS_LIVEKIT_CLIENT_LICENSE':str(licensefile),'MEETINGS_OWNED_STACK_RECEIPT':str(private/'owned-stack.json'),'PLAYWRIGHT_BROWSERS_PATH':'/opt/sentinelx-cloud-core/.cache/ms-playwright'})
  before=set((ROOT/'docs/evidence/ui').glob('study-sync-firefox-v4-firefox-*'))
  report['issuerInvoked']=None;report['roomCreated']=None
  child=start('driver',['/usr/local/bin/node',str(driver),'firefox','--binding',str(private/'binding.json')],env)
  deadline=min(started+210,time.monotonic()+180)
  while child.poll() is None and time.monotonic()<deadline:
   track();time.sleep(.1)
  report['driverTimedOut']=child.poll() is None;report['driverExit']=child.poll()
  found=list(set((ROOT/'docs/evidence/ui').glob('study-sync-firefox-v4-firefox-*'))-before)
  if len(found)==1 and (found[0]/'result.json').is_file():
   raw=found[0]/'result.json';actual=json.loads(raw.read_text())
   report['browserResult']={'path':str(raw),'sha256':sha(raw),'status':actual.get('status'),'steps':[{'name':s.get('name'),'status':s.get('status'),'error':s.get('error')} for s in actual.get('steps',[])],'error':actual.get('error')}
   report['issuerInvoked']=True if actual.get('ownerTicketIssued') is True else None
   report['ownerTicketRequestRecorded']=actual.get('ownerTicketRequests',0)>0
   report['roomCreated']=True if actual.get('roomCreated') is True else None
  report['status']='PASS' if report['driverExit']==0 and report.get('browserResult',{}).get('status')=='PASS' else 'DIAGNOSED_NOT_ACCEPTED'
 except CompletedPhase:
  pass
 except BaseException as e:
  report['status']='PREPARATION_OR_EXECUTION_FAILED';report['failureType']=type(e).__name__
  report['safeFailure']=str(e)[:300] if isinstance(e,RuntimeError) else 'See bounded private runner state; raw exception is not published'
 finally:
  track()
  for row in report['ownedProcesses']:signal_exact(row,signal.SIGSTOP)
  track()
  rows={r['pid']:r for r in [*known.values(),*report['ownedProcesses']]}
  for row in reversed(list(rows.values())):signal_exact(row,signal.SIGTERM);signal_exact(row,signal.SIGCONT)
  end=time.monotonic()+6
  while any(alive(r) for r in rows.values()) and time.monotonic()<end:time.sleep(.1)
  for row in rows.values():signal_exact(row,signal.SIGKILL)
  for p in jobs:
   try:p.wait(timeout=1)
   except subprocess.TimeoutExpired:pass
  for log in logs:log.close()
  report['remainingOwnedIdentities']=[r for r in rows.values() if alive(r)]
  report['allOwnedProcessesStopped']=not report['remainingOwnedIdentities']
  if proof is not None:proof['state']='closed';proof['closedAtUTC']=now();write(private/'owned-stack.json',proof)
  if report.get('sealedBefore'):
   try:report['sealedAfter']=verify_package(source,candidate)
   except Exception as e:report['sealedAfter']={'status':'FAIL','type':type(e).__name__}
  if 'capacityBefore' in report:
   report['capacityAfter']=capacity(source/'.runtime/acceptance/meetings.sqlite3')
  if report['remainingOwnedIdentities'] or report.get('sealedAfter',{}).get('status')=='FAIL':report['status']='CLEANUP_OR_INPUT_INTEGRITY_FAILED'
  report['finishedAtUTC']=now();report['durationSeconds']=round(time.monotonic()-started,3)
  write(out/'runner-result.json',report)
  print(json.dumps({'status':report['status'],'receipt':str(out/'runner-result.json'),'receiptSHA256':sha(out/'runner-result.json'),'driverResult':report.get('browserResult'),'capacity':report.get('capacityAfter'),'allOwnedProcessesStopped':report['allOwnedProcessesStopped']}))
 return 0 if report['status'] in ('PASS','PREFLIGHT_PASS') else 2 if report['status']=='BLOCKED_ORIGINAL_ROOM_CAP' else 1
if __name__=='__main__':sys.exit(main())
