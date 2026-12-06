import os,sys,pathlib,json,subprocess,hashlib,argparse,fcntl,ctypes,stat,base64
sys.dont_write_bytecode=True
P=pathlib.Path
root=P('/Users/m1/validation/otz-final01-corpus-v40-20261203')
ev=P('/Users/m1/builds/otz-canonical-v40-additive-recovery-e4c21e0a-01')
src=P('/Users/m1/validation/otz-final01-library-20261203/managed-corpus/Otzaria/seforim.db')
peer=P('/Users/m1/validation/otz-final01-library-integration-82e3b3e5/managed-corpus/Otzaria/seforim.db')
dst=root/'seforim.db'
expected='8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01'
size=4355063808
sys.path.insert(0,'/Users/m1/.local/share/mac-storage')
import mac_storage as m
assert hashlib.sha256(P(m.__file__).read_bytes()).hexdigest()=='612cb6b337fb1d7dca01f2d9bf361cc7d6462c6297431c2717528918a20bc2b9'
m.init()
plan=m.plan(argparse.Namespace(workspace=str(root),project='Maktabah / Otzaria',profile='canonical-v40-additive-cow01',dependency_file=[]))
lock=(m.STATE/'locks'/plan['workspace_lock_key']).open('a')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
free=m.free(); peers=m.leases();reserved=sum(int(x.get('estimate_incremental_bytes',0)) for x in peers);growth=64*1024**2
assert free>=4*1024**3+reserved+growth,('CAPACITY_HOLD',free,reserved,growth)
ev.mkdir(exist_ok=False)
lease=m.STATE/'leases'/(plan['job_key']+'.json')
rec={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':growth,'ephemeral':False}
m.atomic(lease,rec)
result={'status':'RUNNING','started':m.utc(),'source':str(src),'preserved_second_managed_copy':str(peer),'target':str(dst),'lease':str(lease),'free_before':free,'growth_forecast_bytes':growth,'reserved_peer_bytes':reserved,'restoration_kind':'additive same-volume clonefile only; no ordinary-copy fallback','prior_native_credit_reused':False,'installer_or_test_executed':False,'lexical_or_parts_restored':False}
def wr(n,v):(ev/n).write_text(json.dumps(v,indent=2,sort_keys=True)+'\n')
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
def identity(p):
 s=os.lstat(p)
 return {'dev':s.st_dev,'ino':s.st_ino,'size':s.st_size,'mode':s.st_mode,'uid':s.st_uid,'gid':s.st_gid,'flags':s.st_flags,'nlink':s.st_nlink,'mtime_ns':str(s.st_mtime_ns),'ctime_ns':str(s.st_ctime_ns),'birth_raw_base64':base64.b64encode(m.birth(p)).decode(),'allocated_bytes':s.st_blocks*512}
def no_journal(p):
 for suffix in ['-wal','-shm','-journal']:
  assert not os.path.lexists(str(p)+suffix),('LIVE_SIDECAR',str(p)+suffix)
try:
 assert not os.path.lexists(dst),('TARGET_ALREADY_EXISTS',str(dst))
 assert not root.is_symlink() and not src.is_symlink() and not peer.is_symlink()
 assert os.path.realpath(src)==str(src) and os.path.realpath(root)==str(root)
 assert stat.S_ISREG(os.lstat(src).st_mode) and src.stat().st_size==size
 assert src.stat().st_dev==ev.stat().st_dev==root.stat().st_dev
 no_journal(src);no_journal(peer);no_journal(dst)
 initial_names=sorted(x.name for x in root.iterdir())
 metadata={x.name:{'identity':identity(x),'sha256':sha(x)} for x in root.iterdir() if x.is_file()}
 manifest=json.loads((root/'FULLV40-RESTORE.json').read_text())
 assert manifest['database']==str(dst) and manifest['databaseBytes']==size and manifest['databaseSHA256']==expected
 assert metadata['FULLV40-RESTORE.json']['sha256']=='5d5327162b0fc773a270d5f2f1f0f5d3cb36f9ff3524225dfb31a0def99580cf'
 source_before=identity(src);peer_before=identity(peer)
 attrs=m.attrs(src);acl=m.acl(src)
 wr('ADMISSION.json',{'plan':plan,'free':free,'reserved':reserved,'growth':growth,'peers':peers,'source_before':source_before,'second_copy_before':peer_before,'canonical_metadata':metadata,'source_xattrs':attrs,'source_acl':acl})
 p=subprocess.run(['/usr/sbin/lsof','-nP','-Fpcfan','--',str(src)],capture_output=True,text=True,timeout=20)
 (ev/'source-lsof.stdout').write_text(p.stdout);(ev/'source-lsof.stderr').write_text(p.stderr)
 assert p.returncode in (0,1),('LSOF_ERROR',p.returncode,p.stderr)
 assert not p.stderr.strip(),('LSOF_INCOMPLETE',p.stderr)
 assert not any(x in ('aw','au') for x in p.stdout.splitlines()),'SOURCE_OPEN_FOR_WRITE'
 assert p.returncode==0 or not p.stdout.strip(),'LSOF_INCONSISTENT'
 source_hash=sha(src)
 assert source_hash==expected,('SOURCE_HASH_MISMATCH',source_hash)
 assert identity(src)==source_before,'SOURCE_CHANGED_DURING_HASH'
 no_journal(src)
 assert not os.path.lexists(dst),'TARGET_CREATED_BY_OTHER_OWNER'
 tmp=ev/'verified-seforim.db'
 assert not os.path.lexists(tmp)
 if m.clone(os.fsencode(src),os.fsencode(tmp),9):raise OSError(ctypes.get_errno(),'clonefile exclusive no-follow')
 assert tmp.stat().st_ino!=src.stat().st_ino
 m.setbirth(tmp,m.birth(src))
 ss=os.lstat(src);os.utime(tmp,ns=(ss.st_atime_ns,ss.st_mtime_ns),follow_symlinks=False)
 clone_hash=sha(tmp)
 assert clone_hash==expected and tmp.stat().st_size==size,'CLONE_HASH_MISMATCH'
 assert m.meta(os.lstat(tmp))==m.meta(ss) and os.lstat(tmp).st_mtime_ns==ss.st_mtime_ns,'CLONE_METADATA_MISMATCH'
 assert m.birth(tmp)==m.birth(src) and m.attrs(tmp)==attrs and m.acl(tmp)==acl,'CLONE_EXTENDED_METADATA_MISMATCH'
 assert identity(src)==source_before and identity(peer)==peer_before,'MANAGED_COPY_CHANGED'
 no_journal(src);no_journal(dst)
 assert sorted(x.name for x in root.iterdir())==initial_names,'CANONICAL_ROOT_CHANGED'
 for name,old in metadata.items():
  assert identity(root/name)==old['identity'] and sha(root/name)==old['sha256'],('METADATA_CHANGED',name)
 lib=ctypes.CDLL('/usr/lib/libSystem.B.dylib',use_errno=True)
 rename=lib.renamex_np;rename.argtypes=[ctypes.c_char_p,ctypes.c_char_p,ctypes.c_uint];rename.restype=ctypes.c_int
 if rename(os.fsencode(tmp),os.fsencode(dst),4):raise OSError(ctypes.get_errno(),'renamex_np RENAME_EXCL')
 target_identity=identity(dst)
 assert target_identity['ino']!=source_before['ino'] and target_identity['size']==size
 assert sha(dst)==expected,'PUBLISHED_TARGET_HASH_MISMATCH'
 assert identity(dst)==target_identity,'TARGET_CHANGED_AFTER_PUBLICATION'
 assert identity(src)==source_before and identity(peer)==peer_before,'SOURCE_OR_SECOND_COPY_CHANGED'
 for name,old in metadata.items():
  assert identity(root/name)==old['identity'] and sha(root/name)==old['sha256'],('OLD_RECEIPT_OR_PIN_CHANGED',name)
 assert sorted(x.name for x in root.iterdir())==sorted(initial_names+['seforim.db'])
 result.update(status='PASS_ADDITIVE_CANONICAL_DATABASE_RESTORED',source_sha256=source_hash,target_sha256=expected,database_bytes=size,source_before=source_before,source_after=identity(src),second_copy_before=peer_before,second_copy_after=identity(peer),target_identity=target_identity,old_metadata_records_preserved=len(metadata),source_and_second_copy_retired=False)
except BaseException as e:
 result.update(status='FAILED_PRESERVED',error=repr(e));raise
finally:
 result.update(finished=m.utc(),free_after=m.free());wr('RESULT.json',result)
 rec.update(state='finished',finished=m.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if result['status']=='PASS_ADDITIVE_CANONICAL_DATABASE_RESTORED' else 1);m.atomic(lease,rec)
 lock.close()
print(json.dumps({k:v for k,v in result.items() if k not in ['source_before','source_after','second_copy_before','second_copy_after','target_identity']}),flush=True)
print(json.dumps({'result_sha256':sha(ev/'RESULT.json'),'result_path':str(ev/'RESULT.json')}))
