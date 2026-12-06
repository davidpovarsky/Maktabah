import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,shutil,signal
sys.dont_write_bytecode=True
P=pathlib.Path;root=P('/Users/m1/builds/otz-resume-integration-e4c21e0a');ev=P('/Users/m1/builds/otz-custody-provider-publication-e4c21e0a-01')
source=P('/Users/m1/builds/otz-pinned-sourcepackages-custody-e4c21e0a-01/publication02/docs/hq-integration/20261206-pinned-sourcepackages-custody')
expected={"EXACT-FILE-BINDINGS.json":{"bytes":14582,"sha256":"a250f6ecbce3454cab112a9d9ce8b311420614d45552abb0468720c6e33a2dec"},"HANDOFF.md":{"bytes":5836,"sha256":"2024206bc1d546d2800515e5110998d717f5d20390e4737e0824ed6242db9ca7"},"raw/publication/pack-custody-evidence.py":{"bytes":10986,"sha256":"b70c3ad0014cad441030afd0be73c9925a4226f5739b5951920b3a7c6746e81a"},"raw/publication/SETUP-FAILURE01.log":{"bytes":614,"sha256":"184c45da60cf9e62e875f86dd3f052fe373499a46602fc14e356b372a057c3dc"},"raw/metadata-exact02/supervisor.stdout.log":{"bytes":1081,"sha256":"8afc5a9398f6851ae066af0d68b0b87a46a5fbb837f6cffd4b93b3b167126624"},"raw/metadata-exact02/RESULT.json":{"bytes":1602,"sha256":"c8d75d3f499fd79346fe97cbbab9f7ef8b40e9a581cbc302774b7cb4fb4a4b0f"},"raw/metadata-exact02/verify-exact-original-source.py":{"bytes":14895,"sha256":"f20878135b2133b99143f4f00748da05c6685ee3f3490d47d3c752ceffca56a8"},"raw/metadata-exact02/observe-original-source-readonly.py":{"bytes":5600,"sha256":"771a2c91d2adff9dbd3d904cf83e515061ad25229fa0938bc0c098a54d7d9b47"},"raw/metadata-exact02/SOURCE.json":{"bytes":10382,"sha256":"66d2fe915bb180d4c620990fe7792bb7f74532e0fc6ca71c1b856cef0679278f"},"raw/metadata-exact02/EXACT-DARWIN-METADATA-RESTORE.json":{"bytes":6404,"sha256":"33ea52086687547520350cdb17a5fff8ca1f0dacc20df4342a94a59e55de03d9"},"raw/metadata-exact02/LEASE-CLOSED.json":{"bytes":1125,"sha256":"35601e9a3ee4574b9c61efc376ab024c156e766f2d0ab40e763ce467b960fa32"},"raw/metadata-exact02/MAC2-FINAL-SOURCE.json":{"bytes":3325,"sha256":"af805b0e8b18d2e7241b0281b7043acd6aea2cb89917ccee7d8cd3df8db95262"},"raw/metadata-exact02/START.json":{"bytes":1034,"sha256":"d0632a0178deaf23dacd2b5695cfdd1c3c435dd52995ef04a5d12cbdb4d9074a"},"raw/metadata-exact02/PRECISION-FAILURE-DIAGNOSIS.json":{"bytes":6804,"sha256":"a894d1d2f01fc5e61e28ce037e33ec28ffeafd393d49a5fd411954917b94968f"},"raw/metadata-exact02/restore-exact-metadata.py":{"bytes":8350,"sha256":"4d88729728c143c1c870ff0b17b1bd7ede769e2a1cc5df986dc824e78c8b5c49"},"raw/metadata-exact02/attempt01-final-equality-failure.log":{"bytes":358,"sha256":"175fdf3379c4726dbf28c5c489f8adbfb194b1c90b1b6a67c0acc8641712dd9a"},"raw/metadata-exact02/attempt01-final-delta.json":{"bytes":5203,"sha256":"3fda5b92fb4d9200f4dfc2ac79657c087829b1a9cd9d5f1e71550f4a3337b17b"},"raw/metadata-exact02/ADMISSION.json":{"bytes":181,"sha256":"5f102bf7dbb9e4233fdff55490b31e4de66b25a3bc032da04db3da8a88bec541"},"raw/attempt01/supervisor.stdout.log":{"bytes":1258,"sha256":"923c42234dbc1e6240b54e0387c04ae893c24295f124335a15e4720919f4cbb5"},"raw/attempt01/ZIP-MEMBERSHIP.json":{"bytes":416,"sha256":"ee2ac85bc223b6667203e00e76258ad3b1caf8d5c384d2c00ede17724eafd6b5"},"raw/attempt01/RESULT.json":{"bytes":1445,"sha256":"e75412fa08f76fa71fe676c767cde58d793be82201452c6789b3bf7cdb0b51f1"},"raw/attempt01/observe-original-source-readonly.py":{"bytes":5600,"sha256":"771a2c91d2adff9dbd3d904cf83e515061ad25229fa0938bc0c098a54d7d9b47"},"raw/attempt01/archive-get.stdout":{"bytes":452,"sha256":"28a4b0ee5e667f02846c66c8194c21c85ae29dee266cebf007bc4a4c894ba536"},"raw/attempt01/SOURCE.json":{"bytes":12379,"sha256":"8cfdc1bae0d8702c03fd69bf9267d612328f8f6baab4c258974e8822a679c887"},"raw/attempt01/archive-get.stderr":{"bytes":263,"sha256":"505dfe2050d5498d539af4c6483d6c03dde3a3ae790b22ae21c8f4ad72b616c3"},"raw/attempt01/LEASE-CLOSED.json":{"bytes":1199,"sha256":"1888d30b46e16b55713f9578720c92b001e4657e5325af0aac996f564deb8c6a"},"raw/attempt01/DARWIN-METADATA-RESTORE.json":{"bytes":6581,"sha256":"641816e9691b3ddc6c4f24daf94c976d82ca0f9cc0ca9120f22518a7a22e0ed7"},"raw/attempt01/TAR-MEMBERSHIP.json.gz":{"bytes":112634,"sha256":"77fe4d43e184601d606b595d28da922f7d0c36f5a074f812e563abf59ef52b2d"},"raw/attempt01/START.json":{"bytes":1110,"sha256":"cde680d4a54878897ced37c55db614231dba2a4b7728f888e30724ecc7b93d90"},"raw/attempt01/ARCHIVE-GET-COMMAND.json":{"bytes":605,"sha256":"3358c988ec0ec71f523794425e5f670dce7a7ab22e027abceffebbcd38fc8b7c"},"raw/attempt01/qualify-pinned-custody.py":{"bytes":10785,"sha256":"631bcdaea871945909a04da7215809ca863987aaabdf8b3efb44df2f2eeb2959"},"raw/attempt01/OUTER-ARCHIVE-MEMBERS.json":{"bytes":759,"sha256":"ebfda70a913a65ab26b2e31e470015375215e1630c7e60b00c0113f95bee1a5e"},"raw/attempt01/ADMISSION.json":{"bytes":404,"sha256":"bca8fe7dc7b4633e3ab8df08ba72e751f54b8dac97ed1ad3db233a6d57f3e8eb"}}
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as m
plan=m.plan(argparse.Namespace(workspace=str(root),project='Maktabah / Otzaria',profile='custody-provider-docs01',dependency_file=[]));lk=(m.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lk,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=sum(int(x.get('estimate_incremental_bytes',0)) for x in m.leases());free=m.free();growth=128*1024**2;assert free>=4*1024**3+peers+growth
ev.mkdir(exist_ok=False);lease=m.STATE/'leases'/(plan['job_key']+'.json');rec={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':growth,'ephemeral':False};m.atomic(lease,rec)
base='7435c958ab546777ca45786670a01a1210dd0757';branch='otz/continuation-product-next-e4c21e0a';intake='0ea6c43bbf36c819c83126de07595a4350b1ccce';frozen='7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f'
r={'status':'RUNNING','started':m.utc(),'base':base,'intake':intake,'custodyFiles':33,'lease':str(lease),'freeBefore':free,'peerBytes':peers,'scope':'documentation and immutable custody evidence only; no retirement or native replay'};events=[]
def run(a):
 n=len(events)+1
 with (ev/(str(n).zfill(2)+'.stdout')).open('w') as so,(ev/(str(n).zfill(2)+'.stderr')).open('w') as se:
  p=subprocess.Popen(['git','-C',str(root),*a],stdout=so,stderr=se,start_new_session=True,env={**os.environ,'GIT_TERMINAL_PROMPT':'0'});rec.update(child_pid=p.pid);m.atomic(lease,rec)
  try:code=p.wait(timeout=240)
  except subprocess.TimeoutExpired:
   os.killpg(p.pid,signal.SIGTERM)
   try:p.wait(timeout=10)
   except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait()
   raise
  finally:rec.update(child_pid=None);m.atomic(lease,rec)
 events.append({'args':a,'returncode':code});(ev/'COMMANDS.json').write_text(json.dumps(events,indent=2)+'\n')
 assert code==0,{'args':a,'stderr':(ev/(str(n).zfill(2)+'.stderr')).read_text()[:1500]}
 return (ev/(str(n).zfill(2)+'.stdout')).read_text().strip()
try:
 assert run(['status','--porcelain=v1'])=='';assert run(['rev-parse','HEAD'])==base;assert run(['branch','--show-current'])==branch
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch]).split()[0]==base
 run(['fetch','--no-tags','origin',intake]);common=run(['merge-base','HEAD',intake])
 names=run(['diff','--name-only',common,intake]).splitlines();assert len(names)==4 and all(x.startswith('docs/hq-integration/20261206-study-provider-intake/') for x in names),names
 run(['merge','--no-ff','--no-edit',intake,'-m','Preserve original Study provider derivation recovery map'])
 actual={str(p.relative_to(source)) for p in source.rglob('*') if p.is_file()};assert actual==set(expected)
 target=root/'docs/hq-integration/20261206-pinned-sourcepackages-custody';assert not target.exists()
 for name,info in expected.items():
  src=source/name;data=src.read_bytes();assert len(data)==info['bytes'] and hashlib.sha256(data).hexdigest()==info['sha256'],name
  dst=target/name;dst.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(src,dst);assert hashlib.sha256(dst.read_bytes()).hexdigest()==info['sha256']
 run(['add','--sparse','--','docs/hq-integration/20261206-pinned-sourcepackages-custody'])
 staged=run(['diff','--cached','--name-only']).splitlines();assert len(staged)==33 and all(x.startswith('docs/hq-integration/20261206-pinned-sourcepackages-custody/') for x in staged)
 assert run(['diff','--name-only',base,'HEAD','--','Source','Scripts','Tests'])==''
 run(['commit','-m','Preserve authenticated SourcePackages custody and exact Darwin metadata correction'])
 final=run(['rev-parse','HEAD'])
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch]).split()[0]==base
 run(['push','origin','HEAD:refs/heads/'+branch])
 assert run(['ls-remote','--heads','origin','refs/heads/'+branch]).split()[0]==final
 assert run(['ls-remote','--heads','origin','refs/heads/otz/continuation-next-e4c21e0a']).split()[0]==frozen
 assert run(['status','--porcelain=v1'])==''
 r.update(status='PUBLISHED_EVIDENCE_ONLY',head=final,branch=branch,remoteVerified=True,dirty=False,sourceUnchanged=True,retirementAuthorized=False)
except BaseException as e:r.update(status='FAILED_PRESERVED',error=repr(e));raise
finally:
 r['ended']=m.utc();r['freeAfter']=m.free();(ev/'RESULT.json').write_text(json.dumps(r,indent=2)+'\n')
 rec.update(state='finished',finished=m.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if r['status']=='PUBLISHED_EVIDENCE_ONLY' else 1);m.atomic(lease,rec);lk.close()
print(json.dumps(r),flush=True)
