import os,sys,pathlib,subprocess,json,hashlib,fcntl,argparse,signal,traceback
sys.dont_write_bytecode=True
root=pathlib.Path('/Users/m1/builds/otz-study-original-provider-recovery-e4c21e0a-01');out=root/'archive-discovery01';out.mkdir(exist_ok=False)
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as m
plan=m.plan(argparse.Namespace(workspace=str(root),project='Maktabah / Otzaria',profile='study-original-archive-metadata01',dependency_file=[]));lk=(m.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lk,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=sum(int(x.get('estimate_incremental_bytes',0)) for x in m.leases());assert m.free()>=4*1024**3+peers+64*1024**2
lease=m.STATE/'leases'/(plan['job_key']+'.json');rec={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':64*1024**2,'ephemeral':False};m.atomic(lease,rec)
r={'status':'RUNNING','started':m.utc(),'lease':str(lease),'files':[]};child=None
spec=[('otzaria-unified-study-release-20261129.tar.zst.offload-phase2-x20.json',886,'0bbf92404b32716bf68a6cd4581f42e98453a3bf8c09f71a2f96a085d5d80747'),('otzaria-unified-study-release-20261129.tar.zst.manifest.txt',6800827,'848adcb7cdbe7e01edcd0e009b3dba57828232f8e6e06e4ac5bdbf918b146f1e')]
try:
 for name,size,digest in spec:
  dest=out/name;assert not dest.exists()
  remote='archives/google-offload-20261202/archives/mac-offload-20261201-relief/'+name
  with (out/(name+'.helper.stdout')).open('w') as so,(out/(name+'.helper.stderr')).open('w') as se:
   child=subprocess.Popen(['/Users/m1/.local/bin/archive-object.py','get','--remote',remote,'--sha256',digest,'--dest',str(dest)],stdout=so,stderr=se,start_new_session=True)
   rec.update(child_pid=child.pid);m.atomic(lease,rec)
   try:code=child.wait(timeout=300)
   except subprocess.TimeoutExpired:
    os.killpg(child.pid,signal.SIGTERM)
    try:child.wait(timeout=10)
    except subprocess.TimeoutExpired:os.killpg(child.pid,signal.SIGKILL);child.wait()
    raise
   rec.update(child_pid=None);m.atomic(lease,rec)
  assert code==0,('ARCHIVE_GET_FAILED',name,code)
  data=dest.read_bytes();assert len(data)==size;assert hashlib.sha256(data).hexdigest()==digest
  row={'path':str(dest),'bytes':size,'sha256':digest}
  if name.endswith('.json'):row['locator']=json.loads(data)
  else:
   lines=data.decode().splitlines()
   row['matchingMembers']=[x for x in lines if any(k in x for k in ('seal_final_original_provider_pack','aggregate_original_otzaria_unit_capacity','provider-oracle/'))][:50]
   row['matchingCount']=sum(1 for x in lines if any(k in x for k in ('seal_final_original_provider_pack','aggregate_original_otzaria_unit_capacity','provider-oracle/')))
  r['files'].append(row)
 r['status']='PASS_ORIGINAL_ARCHIVE_METADATA_RECOVERED'
except BaseException as e:r['status']='FAILED_PRESERVED';r['error']=repr(e);r['traceback']=traceback.format_exc()
finally:
 assert child is None or child.poll() is not None
 r['ended']=m.utc();(out/'RESULT.json').write_text(json.dumps(r,indent=2)+'\n')
 rec.update(state='finished',finished=m.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if r['status'].startswith('PASS') else 1);m.atomic(lease,rec);lk.close()
print(json.dumps(r),flush=True)
