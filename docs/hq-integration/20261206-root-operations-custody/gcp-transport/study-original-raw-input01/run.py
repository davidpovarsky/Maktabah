import os,sys,pathlib,json,subprocess,hashlib,shutil,argparse,fcntl,datetime,traceback
sys.dont_write_bytecode=True
P=pathlib.Path;root=P('/Users/m1/builds/otz-study-original-provider-recovery-e4c21e0a-01');root.mkdir(exist_ok=False);(root/'inputs').mkdir()
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as m
plan=m.plan(argparse.Namespace(workspace=str(root),project='Maktabah / Otzaria',profile='original-study-raw-input-recovery01',dependency_file=[]))
lk=(m.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lk,fcntl.LOCK_EX|fcntl.LOCK_NB)
peers=sum(int(x.get('estimate_incremental_bytes',0)) for x in m.leases());free=m.free();growth=64*1024**2
assert free>=4*1024**3+peers+growth,('CAPACITY_HOLD',free,peers,growth)
lease=m.STATE/'leases'/(plan['job_key']+'.json');rec={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':growth,'ephemeral':False};m.atomic(lease,rec)
r={'schema':1,'status':'RUNNING','started':m.utc(),'freeBefore':free,'peers':peers,'growth':growth,'lease':str(lease),'sourceURL':'https://github.com/davidpovarsky/Maktabah/releases/download/otzaria-miniTest10-v6/miniTest10-seforim.db.zst','scope':'recover exact originally published two-provider oracle input, no new provider pack, native test or installed corpus'}
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
try:
 gh=shutil.which('gh') or '/opt/homebrew/bin/gh'
 meta=subprocess.run([gh,'api','repos/davidpovarsky/Maktabah/releases/tags/otzaria-miniTest10-v6'],capture_output=True,text=True,timeout=45)
 (root/'release-query.stderr').write_text(meta.stderr)
 assert meta.returncode==0,('GITHUB_RELEASE_LOOKUP_FAILED',meta.returncode,meta.stderr[-500:])
 release=json.loads(meta.stdout);matches=[a for a in release['assets'] if a['name']=='miniTest10-seforim.db.zst']
 assert len(matches)==1,len(matches)
 a=matches[0];assert a['size']==7774478,a['size'];assert a['browser_download_url']==r['sourceURL']
 r['release']={k:release.get(k) for k in ('id','tag_name','created_at','published_at','draft','prerelease','target_commitish')}
 r['asset']={k:a.get(k) for k in ('id','name','size','digest','created_at','updated_at','content_type','browser_download_url')}
 (root/'ORIGINAL-RELEASE-LOCATOR.json').write_text(json.dumps({'release':r['release'],'asset':r['asset']},indent=2)+'\n')
 p=root/'inputs/otzaria-official-miniTest10.db.zst'
 with p.open('xb') as out,(root/'download.stderr').open('w') as err:
  child=subprocess.Popen([gh,'api','repos/davidpovarsky/Maktabah/releases/assets/'+str(a['id']),'-H','Accept: application/octet-stream'],stdout=out,stderr=err)
  rec.update(child_pid=child.pid);m.atomic(lease,rec);code=child.wait(timeout=120);rec.update(child_pid=None);m.atomic(lease,rec)
 assert code==0,('DOWNLOAD_FAILED',code)
 assert p.stat().st_size==7774478,p.stat().st_size
 digest=sha(p);assert digest=='e9e6dedd2ceaadbe46234612c359e5bd8add00c348be8eaeba85cf029fa5c4d3',digest
 r['compressed']={'path':str(p),'bytes':p.stat().st_size,'sha256':digest}
 zstd=shutil.which('zstd') or '/opt/homebrew/bin/zstd';db=root/'inputs/otzaria-official-miniTest10.db'
 with db.open('xb') as out,(root/'zstd.stderr').open('w') as err:
  child=subprocess.Popen([zstd,'-d','-q','-c',str(p)],stdout=out,stderr=err)
  rec.update(child_pid=child.pid);m.atomic(lease,rec);code=child.wait(timeout=45);rec.update(child_pid=None);m.atomic(lease,rec)
 assert code==0,('ZSTD_FAILED',code)
 assert db.stat().st_size==15470592,db.stat().st_size
 digest=sha(db);assert digest=='d3d9bfcc2320a987a0391ad23fa72abcf6fd1fa0f3cba95adc05096e05a9edef',digest
 r['originalDatabase']={'path':str(db),'bytes':db.stat().st_size,'sha256':digest}
 r['status']='PASS_ORIGINAL_RAW_INPUT_RECOVERED'
except BaseException as e:r['status']='FAILED_PRESERVED';r['error']=repr(e);r['traceback']=traceback.format_exc()
finally:
 r['ended']=m.utc();r['freeAfter']=m.free()
 (root/'RESULT.json').write_text(json.dumps(r,indent=2)+'\n')
 rec.update(state='finished',finished=m.utc(),estimate_incremental_bytes=0,child_pid=None,exit_code=0 if r['status']=='PASS_ORIGINAL_RAW_INPUT_RECOVERED' else 1);m.atomic(lease,rec);lk.close()
print(json.dumps(r),flush=True)
