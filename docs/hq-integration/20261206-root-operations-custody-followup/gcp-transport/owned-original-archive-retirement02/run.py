import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,stat
sys.dont_write_bytecode=True
P=pathlib.Path
root=P('/Users/m1/builds/otz-study-original-provider-recovery-e4c21e0a-01')
archive=root/'archive-full01/original-study-workspace.tar.zst'
ev=P('/Users/m1/builds/otz-owned-original-archive-retirement-e4c21e0a-02')
remote='dev_archive_crypt:archives/cleanup-20261201-x20/phase2/development-server/c4895877438253d72939aa1d.archive'
expected='0f32327615302fa46d357205a4df246a2c2fdd344851ac9035dcf06c48ced156'
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as m
m.init();plan=m.plan(argparse.Namespace(workspace=str(root),project='Maktabah / Otzaria',profile='root-owned-archive-cache-retirement02',dependency_file=[]))
lock=(m.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=m.free();peers=sum(int(x.get('estimate_incremental_bytes',0)) for x in m.leases());growth=0
metadata_budget=2*1024**2
assert free>=metadata_budget,('MAINTENANCE_METADATA_CAPACITY_HOLD',free,metadata_budget)
ev.mkdir(exist_ok=False)
lease=m.STATE/'leases'/(plan['job_key']+'.json');rec={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':growth,'ephemeral':False};m.atomic(lease,rec)
result={'status':'RUNNING','started':m.utc(),'owner':'root/e4c21e0a','archive_cache':str(archive),'retained_encrypted_original':remote,'lease':str(lease),'free_before':free,'reserved_peer_bytes':peers,'forecast_bytes':growth,'admission_mode':'negative-growth maintenance; original native/source4Gi+peers admission is not applicable to retiring an owned already-archived cache','metadata_budget_bytes':metadata_budget,'prior_attempt':'attempt01 stopped before mutation because it incorrectly used source-allocation admission; all custody/pin/nohandle/identity guards unchanged','reader_owner_ack':'reader_study confirmed fresh derivation closed, no open/planned read of this local cache; only78 recovered files/42 copied inputs/receipts remain in use','native_or_provider_acceptance':False}
def wr(n,v):(ev/n).write_text(json.dumps(v,indent=2,sort_keys=True)+'\n')
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
def ident(p):
 s=os.lstat(p)
 return {'dev':s.st_dev,'ino':s.st_ino,'size':s.st_size,'mode':s.st_mode,'uid':s.st_uid,'gid':s.st_gid,'flags':s.st_flags,'nlink':s.st_nlink,'mtime_ns':str(s.st_mtime_ns),'ctime_ns':str(s.st_ctime_ns),'allocated_bytes':s.st_blocks*512}
try:
 assert archive.is_file() and not archive.is_symlink() and archive.resolve()==archive
 before=ident(archive)
 assert stat.S_ISREG(before['mode']) and before['size']==4433119550 and before['nlink']==1 and before['uid']==os.getuid()
 assert not m.pinned(archive),'PINNED_LOCAL_CACHE'
 rp=root/'archive-extract02/RESULT.json';raw=rp.read_bytes();receipt=json.loads(raw)
 assert receipt['status']=='PASS_ORIGINAL_SEALER_AND_PROVIDER_ORACLE_RECOVERED'
 assert receipt['archiveVerified'] is True and receipt['archiveSHA256']==expected and receipt['archiveBytes']==4433119550
 assert len(receipt['selectedFiles'])==78
 selected=[]
 for entry in receipt['selectedFiles']:
  p=P(entry['path']);assert p.is_relative_to(root/'archive-extract02/recovered') and p.resolve()==p and p.is_file() and not p.is_symlink()
  assert p.stat().st_size==entry['bytes'] and sha(p)==entry['sha256'],str(p)
  selected.append({'path':str(p),'bytes':entry['bytes'],'sha256':entry['sha256'],'identity':ident(p)})
 assert sum(x['bytes'] for x in selected)==46637242
 for name in ['archive-extract02/RESULT.json','archive-full01/RESULT.json','archive-full01/PROGRESS.json','archive-full01/archive-get.stdout','archive-discovery01/otzaria-unified-study-release-20261129.tar.zst.offload-phase2-x20.json']:
  p=root/name;dest=ev/name;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(p.read_bytes())
 assert sha(archive)==expected,'LOCAL_ARCHIVE_CHANGED'
 assert ident(archive)==before,'ARCHIVE_IDENTITY_CHANGED_DURING_HASH'
 probe=subprocess.run(['/usr/sbin/lsof','-nP','-Fpcfan','--',str(archive)],capture_output=True,text=True,timeout=20)
 (ev/'archive-lsof.stdout').write_text(probe.stdout);(ev/'archive-lsof.stderr').write_text(probe.stderr)
 assert probe.returncode==1 and not probe.stdout.strip() and not probe.stderr.strip(),'LOCAL_ARCHIVE_HAS_HANDLE_OR_INCOMPLETE_INVENTORY'
 assert not m.pinned(archive) and ident(archive)==before
 wr('PRE-RETIREMENT.json',{'archive_identity':before,'archive_sha256':expected,'encrypted_original':remote,'authenticated_readback_and_selective_recovery_receipt_sha256':hashlib.sha256(raw).hexdigest(),'selected_preserved_files':selected,'exact_operation':'unlink only this owned downloaded full archive cache; leave all recovered files/receipts and remote original unchanged'})
 archive.unlink()
 assert not archive.exists() and not archive.is_symlink()
 for entry in selected:assert ident(P(entry['path']))==entry['identity'],entry['path']
 assert rp.read_bytes()==raw
 result.update(status='PASS_OWNED_DOWNLOADED_ARCHIVE_CACHE_RETIRED',retired_logical_bytes=before['size'],retired_allocated_bytes=before['allocated_bytes'],archive_sha256=expected,preserved_recovered_files=78,preserved_recovered_bytes=46637242,remote_original_deleted=False,selected_inputs_deleted=False,prior_receipts_modified=False)
except BaseException as e:result.update(status='FAILED_PRESERVED',error=repr(e));raise
finally:
 result.update(finished=m.utc(),free_after=m.free());result['actual_free_delta']=result['free_after']-free;wr('RESULT.json',result)
 rec.update(state='finished',finished=m.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if result['status']=='PASS_OWNED_DOWNLOADED_ARCHIVE_CACHE_RETIRED' else 1);m.atomic(lease,rec);lock.close()
print(json.dumps(result),flush=True)
print(json.dumps({'result_sha256':sha(ev/'RESULT.json'),'result_path':str(ev/'RESULT.json')}))
