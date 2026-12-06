import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,shutil,re
sys.dont_write_bytecode=True
P=pathlib.Path;root=P('/Users/m1/builds/otz-resume-integration-e4c21e0a');ev=P('/Users/m1/builds/otz-r03-next-integration-e4c21e0a-01')
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as s
s.init();plan=s.plan(argparse.Namespace(workspace=str(root),project='Maktabah / Otzaria',profile='root-r03-next-source01',dependency_file=[]))
lock=(s.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=s.free();peers=sum(int(x.get('estimate_incremental_bytes',0)) for x in s.leases());growth=512*1024**2
assert free>=4*1024**3+peers+growth,('CAPACITY_HOLD',free,peers,growth)
ev.mkdir(exist_ok=False)
lease=s.STATE/'leases'/(plan['job_key']+'.json');rec={**plan,'state':'running','pid':os.getpid(),'started':s.utc(),'estimate_incremental_bytes':growth,'ephemeral':False};s.atomic(lease,rec)
base='7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f';head_in='f95cebc4ed37df84151fe59a694c29727682eced'
frozen_branch='otz/continuation-next-e4c21e0a';branch='otz/continuation-product-next-e4c21e0a'
product='Source/Otzaria/Search/OtzariaTextSearchViewModel.swift';expected='ffa889ae7f570b58506d51633ed526fd4f26b069efda185b40a2c51b43d2f3b3'
events=[];result={'status':'RUNNING','started':s.utc(),'base':base,'r03':head_in,'frozen_release_source':base,'frozen_prepared_source':'cfd745723ca6ed532b6c7b39e01c34c922bb42e1','lease':str(lease),'free_before':free,'peer_bytes':peers,'growth_bytes':growth,'native_tests_replayed':False,'release_retargeted':False}
def wr(n,v):(ev/n).write_text(json.dumps(v,indent=2,sort_keys=True)+'\n')
def run(args):
 n=len(events)+1;op=ev/(str(n).zfill(2)+'.stdout');ep=ev/(str(n).zfill(2)+'.stderr')
 with op.open('w') as out,ep.open('w') as err:
  p=subprocess.Popen(['git','-C',str(root),*args],stdout=out,stderr=err,env={**os.environ,'GIT_TERMINAL_PROMPT':'0'})
  rec.update(child_pid=p.pid);s.atomic(lease,rec)
  try:code=p.wait(timeout=240)
  except subprocess.TimeoutExpired:p.terminate();p.wait(timeout=20);raise
  finally:rec.update(child_pid=None);s.atomic(lease,rec)
 events.append({'args':args,'returncode':code});wr('COMMANDS.json',events)
 assert code==0,{'args':args,'stderr':ep.read_text()[:2000]}
 return op.read_text().strip()
try:
 assert run(['status','--porcelain=v1'])==''
 assert run(['rev-parse','HEAD'])==base
 assert run(['branch','--show-current'])==frozen_branch
 assert run(['ls-remote','--heads','origin','refs/heads/'+frozen_branch]).split()[0]==base
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch])==''
 assert run(['branch','--list',branch])==''
 run(['fetch','--no-tags','origin',head_in])
 files=run(['diff','--name-only','ef56aa2107fa8c240929a89f9aa036d3f4750b14',head_in]).splitlines()
 assert {p for p in files if p.startswith('Source/')}=={product},files
 assert all(p==product or p.startswith('Tests/HQ/') or p.startswith('docs/hq-integration/') for p in files),files
 blob=subprocess.run(['git','-C',str(root),'show',head_in+':'+product],capture_output=True,check=True).stdout
 assert hashlib.sha256(blob).hexdigest()==expected
 run(['checkout','-b',branch])
 run(['merge','--no-ff','--no-edit',head_in,'-m','Bind original Otzaria search continuation pages to accepted first-page source'])
 changed=run(['diff','--name-only',base,'HEAD']).splitlines()
 assert {p for p in changed if p.startswith('Source/')}=={product}
 assert all(p==product or p.startswith('Tests/HQ/') or p.startswith('docs/hq-integration/') for p in changed)
 assert hashlib.sha256((root/product).read_bytes()).hexdigest()==expected
 run(['diff','--check',base,'HEAD','--','Source','Scripts','Tests'])
 assert run(['status','--porcelain=v1'])==''
 result.update(status='SOURCE_MERGED',source_merge_head=run(['rev-parse','HEAD']),product=product,product_sha256=expected,changed_paths=changed)
 wr('INTEGRATION.json',result)
 target=root/'docs/hq-integration/20261206-r03-next-integration';target.mkdir(parents=True,exist_ok=False)
 for p in ev.iterdir():
  if p.is_file():shutil.copy2(p,target/p.name)
 (target/'README.md').write_text("""# Next product integration: original search pagination source ownership

This next-product branch integrates f95cebc4ed37df84151fe59a694c29727682eced on top of the accepted 7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f source. It does not retarget the separately prepared cfd745723ca6ed532b6c7b39e01c34c922bb42e1 application or alter its frozen release branch.

The sole product delta is Source/Otzaria/Search/OtzariaTextSearchViewModel.swift, SHA256 ffa889ae7f570b58506d51633ed526fd4f26b069efda185b40a2c51b43d2f3b3. Root reviewed the complete patch and the actual committed pre-query and post-query/MainActor publication checks. The accepted first page captures the original repository revision and fingerprint only after resultStore.apply succeeds. A continuation uses that same witness before the query and again against a fresh observation after the query. Source replacement clears the original result owner and invalidates readiness instead of mixing generations. Original engines, stable record mapping, ledger, consumed offsets and retry flow remain in use.

The original macOS27.2/Swift6.4.2 component run passed24/24 controls with202 assertions; the baseline passed16 and failed the8 expected regression predicates. All30 source inputs remained bound. No native suite was replayed by this integration.

The retained run has an operational limitation: the supplemental pgrep expression ended in an invalid clang++ regular expression and exited2 while its stdout-only check interpreted no match. The retained actual process snapshot contained foreign Swift work. The source/native functional observations are preserved, but this packet does not claim exclusive-host admission, uncontended performance, full application compilation, UIKit/Study acceptance, SDK Release, signing or TestFlight delivery. The original failure and corrected read-only diagnostic remain part of the agent's evidence. Further runs must use checked exit status and a valid literal process match.

The release branch stays at7fb6edf9 and prepared cfd745 while original HQ capacity and native acceptance proceed separately.11301 remains the last actually verified TestFlight/Chavruta build.
""")
 run(['add','--sparse','--','docs/hq-integration/20261206-r03-next-integration'])
 run(['commit','-m','Record reviewed pagination source and preserved native admission limitation'])
 final=run(['rev-parse','HEAD'])
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch])==''
 run(['push','origin','HEAD:refs/heads/'+branch])
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch]).split()[0]==final
 assert run(['ls-remote','--heads','origin','refs/heads/'+frozen_branch]).split()[0]==base
 assert run(['status','--porcelain=v1'])==''
 result.update(status='PUBLISHED_NEXT_PRODUCT_SOURCE',head=final,branch=branch,remote_verified=True,dirty=False)
except BaseException as e:result.update(status='FAILED_PRESERVED',error=repr(e));raise
finally:
 result.update(finished=s.utc(),free_after=s.free());wr('RESULT.json',result)
 rec.update(state='finished',finished=s.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if result['status']=='PUBLISHED_NEXT_PRODUCT_SOURCE' else 1);s.atomic(lease,rec)
 lock.close()
print(json.dumps({k:v for k,v in result.items() if k!='changed_paths'}),flush=True)
