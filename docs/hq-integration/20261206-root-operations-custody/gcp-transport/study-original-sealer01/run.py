import os,sys,pathlib,subprocess,json,hashlib,fcntl,argparse,signal,traceback,tarfile,stat
sys.dont_write_bytecode=True;os.nice(10)
root=pathlib.Path('/Users/m1/builds/otz-study-original-provider-recovery-e4c21e0a-01');out=root/'archive-full01';out.mkdir(exist_ok=False)
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as m
plan=m.plan(argparse.Namespace(workspace=str(root),project='Maktabah / Otzaria',profile='study-original-archive-selective-recovery01',dependency_file=[]));lk=(m.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lk,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=sum(int(x.get('estimate_incremental_bytes',0)) for x in m.leases());growth=6*1024**3;free=m.free();assert free>=4*1024**3+peers+growth,('CAPACITY_HOLD',free,peers,growth)
lease=m.STATE/'leases'/(plan['job_key']+'.json');rec={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':growth,'ephemeral':False};m.atomic(lease,rec)
r={'schema':1,'status':'RUNNING','started':m.utc(),'freeBefore':free,'growth':growth,'peerBytes':peers,'lease':str(lease),'archiveRemote':'archives/cleanup-20261201-x20/phase2/development-server/c4895877438253d72939aa1d.archive','archiveBytes':4433119550,'archiveSHA256':'0f32327615302fa46d357205a4df246a2c2fdd344851ac9035dcf06c48ced156','scope':'recover exact historical provider-oracle files only; no code execution, modified input pack or native acceptance'}
child=None;zf=None
def stop(p):
 if p and p.poll() is None:
  os.killpg(p.pid,signal.SIGTERM)
  try:p.wait(timeout=10)
  except subprocess.TimeoutExpired:os.killpg(p.pid,signal.SIGKILL);p.wait()
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
try:
 dest=out/'original-study-workspace.tar.zst'
 with (out/'archive-get.stdout').open('w') as so,(out/'archive-get.stderr').open('w') as se:
  child=subprocess.Popen(['/Users/m1/.local/bin/archive-object.py','get','--remote',r['archiveRemote'],'--sha256',r['archiveSHA256'],'--dest',str(dest)],stdout=so,stderr=se,start_new_session=True)
  rec.update(child_pid=child.pid);m.atomic(lease,rec)
  try:code=child.wait(timeout=1200)
  except subprocess.TimeoutExpired:stop(child);raise
  rec.update(child_pid=None);m.atomic(lease,rec)
 assert code==0,('ARCHIVE_GET_FAILED',code)
 assert dest.stat().st_size==r['archiveBytes']
 assert sha(dest)==r['archiveSHA256']
 r['archiveVerified']=True
 (out/'PROGRESS.json').write_text(json.dumps(r,indent=2)+'\n')
 manifest=(root/'archive-discovery01/otzaria-unified-study-release-20261129.tar.zst.manifest.txt').read_text().splitlines()
 prefix='otzaria-unified-study-release-20261129/provider-oracle/'
 allowed={x for x in manifest if x.startswith(prefix)}
 assert any(x.endswith('/seal_final_original_provider_pack.py') for x in allowed),('SEALER_NOT_IN_ORIGINAL_MANIFEST',sorted(x for x in allowed if x.endswith('.py')))
 recovery=out/'recovered';recovery.mkdir()
 rows=[];total=0;names=set()
 zf=(out/'zstd-reader.stderr').open('w')
 child=subprocess.Popen(['/opt/homebrew/bin/zstd','-d','-q','-c',str(dest)],stdout=subprocess.PIPE,stderr=zf,start_new_session=True)
 rec.update(child_pid=child.pid);m.atomic(lease,rec)
 with tarfile.open(fileobj=child.stdout,mode='r|') as tf:
  for member in tf:
   name=member.name
   if not name.startswith(prefix):continue
   assert name in allowed,('UNMANIFESTED_MEMBER',name)
   rel=pathlib.PurePosixPath(name[len(prefix):])
   assert not rel.is_absolute() and '..' not in rel.parts
   if member.isdir():continue
   assert member.isfile(),('NON_REGULAR_SELECTED_MEMBER',name)
   assert name not in names,('DUPLICATE_MEMBER',name);names.add(name)
   total+=member.size;assert total<=128*1024**2,('SELECTED_SIZE_BOUND',total)
   target=recovery.joinpath(*rel.parts);target.parent.mkdir(parents=True,exist_ok=True)
   h=hashlib.sha256();count=0;f=tf.extractfile(member)
   with target.open('xb') as g:
    while True:
     b=f.read(1024*1024)
     if not b:break
     count+=len(b);h.update(b);g.write(b)
   assert count==member.size
   os.chmod(target,stat.S_IMODE(member.mode)&0o777)
   rows.append({'originalMember':name,'path':str(target),'bytes':count,'sha256':h.hexdigest()})
 child.stdout.close();code=child.wait(timeout=180);rec.update(child_pid=None);m.atomic(lease,rec);assert code==0,('ZSTD_STREAM_FAILED',code)
 seal=[x for x in rows if x['path'].endswith('/seal_final_original_provider_pack.py')];assert len(seal)==1,seal
 assert seal[0]['bytes']==12485 and seal[0]['sha256']=='a080b0b244d3efb1ad40543a68245fbdfc6fd6bfd3553794805de1ee2d8f09eb',seal
 r.update(status='PASS_ORIGINAL_SEALER_AND_PROVIDER_ORACLE_RECOVERED',selectedFiles=rows,selectedBytes=total,sealer=seal[0])
except BaseException as e:r['status']='FAILED_PRESERVED';r['error']=repr(e);r['traceback']=traceback.format_exc();stop(child)
finally:
 if zf:zf.close()
 assert child is None or child.poll() is not None
 r['ended']=m.utc();r['freeAfter']=m.free();(out/'RESULT.json').write_text(json.dumps(r,indent=2)+'\n')
 rec.update(state='finished',finished=m.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if r['status'].startswith('PASS') else 1);m.atomic(lease,rec);lk.close()
print(json.dumps({**{k:v for k,v in r.items() if k!='selectedFiles'},'selectedFileCount':len(r.get('selectedFiles',[]))}),flush=True)
