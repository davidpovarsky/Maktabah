import pathlib,json,hashlib,subprocess,re,fcntl,time,datetime
root=pathlib.Path('/mnt/development/projects/otz-maya-v2-6302672b/inspector35-45-linux01')
e=root/'note-pair02'; rp=e/'RESULT.json'; raw=rp.read_bytes()
expected_sha='59459b0e39942d9cea27869ac84b7e2dfa0712528186122ea058713b4ebb6c4c'
assert hashlib.sha256(raw).hexdigest()==expected_sha
r=json.loads(raw); assert r['owner']=='agent-65fd71f2fada479eba99a2d312831a30'
assert r['status']=='PASS_COMPONENT_RED_GREEN' and r['physical_process_return'] is True and not r['finalizer_errors']
assert len(r['runs'])==1 and r['runs'][0]['phase']=='candidate'
run=r['runs'][0]; assert run['exit_code']==run['reaped_exit_code']==run['compile_exit']==0 and not run['failed']
assert len(run['passed'])==len(set(run['passed']))==45 and run['passed']==run['expected']==run['executed']
assert r['execution_mode']=='CANDIDATE_ONLY_WITH_ADOPTED_BASELINE'
assert r['adopted_baseline']['rerun'] is False and r['adopted_baseline']==r['adopted_baseline_after']
assert r['adopted_baseline']['adoption_sha256']=='918a2138bc69105fa851f75fc8d729346d14324720c1e8c7d2be04705036bd0e'
snapshot=json.loads((root/'INPUT-SNAPSHOTS.json').read_text())
n=0
for phase,record in snapshot['snapshots'].items():
 s=root/'snapshots'/phase
 assert subprocess.check_output(['/usr/bin/git','--no-optional-locks','-C',str(s),'rev-parse','HEAD'],text=True).strip()==record['head']
 assert subprocess.check_output(['/usr/bin/git','--no-optional-locks','-C',str(s),'status','--porcelain'],text=True).strip()==''
 for x in record['inputs']:
  b=(s/x['path']).read_bytes(); assert len(b)==x['bytes'] and hashlib.sha256(b).hexdigest()==x['sha256']; n+=1
assert n==50
pgids=[x['pgid'] for x in r['runs']]
known={(x['pid'],x['start']) for a in r['runs'] for x in a['observed_children']}
samples=[]
for i in range(2):
 lines=subprocess.check_output(['/bin/ps','-axo','pid=,ppid=,pgid=,rss=,lstart=,command='],text=True).splitlines()
 rows=[]
 for line in lines:
  p=line.split(None,9)
  if len(p)>=10:rows.append({'pid':int(p[0]),'pgid':int(p[2]),'start':' '.join(p[4:9])})
 controller_absent=all(x['pid']!=r['controller_pid'] for x in rows)
 children_absent=all((x['pid'],x['start']) not in known for x in rows)
 groups_absent=all(x['pgid'] not in pgids for x in rows)
 with (root/'component.lock').open('a+') as lock:
  fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB); fcntl.flock(lock,fcntl.LOCK_UN)
 sample={'observed_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'controller_absent':controller_absent,'original_child_identities_absent':children_absent,'owned_groups_absent':groups_absent,'lock_free':True}
 assert all(sample[k] is True for k in ['controller_absent','original_child_identities_absent','owned_groups_absent','lock_free'])
 samples.append(sample)
 if i==0:time.sleep(.25)
prior=root/'note-pair01'
for p,h in [('RESULT.json','bc49b36eca55b4d15e90e3e669d3e5dd4c52606a38c2c05bbe2f31ac7b3e95fc'),('ROOT-CLOSURE.json','786b2192e5e961d24e453aecc49f06d54577ddd949ec8acec1e76d24d4b5b74e'),('ADOPTED-BASELINE.json','918a2138bc69105fa851f75fc8d729346d14324720c1e8c7d2be04705036bd0e')]:
 assert hashlib.sha256((prior/p).read_bytes()).hexdigest()==h
closure={'owner':r['owner'],'suite':'note','observed_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'result_sha256':expected_sha,'controller_pid':r['controller_pid'],'controller_identity_absent':True,'observed_child_identity_count':len(known),'owned_pgids':pgids,'owned_process_groups_absent':True,'lock_free':True,'samples':samples,'source_unchanged':True,'source_input_count':n,'adopted_baseline_preserved':True,'remaining_forecast_ram_bytes':0,'remaining_forecast_new_bytes':0,'retained_inputs_evidence_bytes':sum(p.stat().st_size for p in root.rglob('*') if p.is_file() and not p.is_symlink()),'boundary':'Actual source-component original45 PASS; no app/NATIVE/PHYSICAL-device/TestFlight claim'}
cp=e/'ROOT-CLOSURE.json'; assert not cp.exists()
cp.write_text(json.dumps(closure,ensure_ascii=False,indent=2)+'\n')
files=[]
for rel in ['RESULT.json','ROOT-CLOSURE.json','candidate/RESULT.json','candidate/tests.log','candidate/compile.log']:
 p=e/rel;b=p.read_bytes();files.append({'name':rel,'path':str(p),'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest(),'text':b.decode()})
print(json.dumps({'status':r['status'],'passed_count':len(run['passed']),'baseline_rerun':False,'closure':closure,'files':files},ensure_ascii=False))
