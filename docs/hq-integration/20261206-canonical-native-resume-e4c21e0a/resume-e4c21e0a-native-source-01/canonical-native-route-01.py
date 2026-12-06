from pathlib import Path
import datetime,fcntl,hashlib,json,os,runpy,shutil,subprocess,sys
ROOT=Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
BASE=Path('/Users/m1/builds/otz-integration-release-82e3b3e5')
OUT=BASE/'resume-e4c21e0a-native-source-01/canonical-native-route-01'
HEAD='04ec272b5d80e7edd294b232560a0532311feaaf'
TRACKED=['Maktabah.xcodeproj/project.pbxproj','Source/PrivacyInfo.xcprivacy']
GENERATED=TRACKED+['.xcode.env','.xcode.env.local','GoogleService-Info.plist','Maktabah.xcworkspace/contents.xcworkspacedata','Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved','Podfile.lock','app.json','babel.config.js','metro.config.js','node_modules','package.json']
def git(*a):return subprocess.check_output(['git','-c','gc.auto=0',*a],cwd=ROOT)
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def save(n,v):(OUT/n).write_text(json.dumps(v,sort_keys=True,indent=2)+'\n')
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
from types import SimpleNamespace
plan=storage.plan(SimpleNamespace(workspace=str(ROOT),project='Maktabah / Otzaria',profile='otz-canonical-native-route-e4c21e0a-01',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert git('rev-parse','HEAD').decode().strip()==HEAD
closed=json.loads((BASE/'runtime-execution/hq-debug-app-e4c21e0a-02/SUPERVISOR-RESULT.json').read_bytes())
assert closed['state']=='finished' and closed['child_still_alive'] is False and closed['exit_code']==-2
OUT.mkdir(exist_ok=False)
rec={**plan,'state':'running','pid':os.getpid(),'owner':'/root/build_release','started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'estimate_incremental_bytes':64*1024**2,'source':HEAD,'source_changed':False,'native_build_accepted':False}
lp=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lp.exists();storage.atomic(lp,rec);save('START.json',rec)
rc=1
try:
 old=ROOT/'build/hq-stage2';report=json.loads((old/'result.json').read_bytes());assert report['status']=='FAILED' and report['checkout_sha']==HEAD
 config=json.loads((ROOT/'Scripts/CI/hq-stage2-focused-apple.inputs.json').read_bytes())
 sys.path.insert(0,str(ROOT/'Scripts/CI'))
 gate=runpy.run_path(str(ROOT/'Scripts/CI/final_integration_source.py'));gate['prepared_native_host_source']=(config,report)
 status=runpy.run_path(str(ROOT/'Scripts/CI/reviewed_composed_notebook_vendor.py'))['application_host_status'](ROOT,gate)
 assert status==' M Vendor/HanlinSDK\0'
 save('AUTHENTICATED-GENERATED-SOURCE.json',{'schema':report['prepared_native_host_source']['schema'],'scope':report['prepared_native_host_source']['scope'],'source':HEAD,'actual_verified_outputs':list(report['prepared_native_host_source']['outputs']),'original_failed_report_sha256':sha(old/'result.json'),'app_build_accepted':False,'runtime_accepted':False,'result':'EXACT_ORIGINAL_GENERATED_OUTPUTS_REVERIFIED_BEFORE_CUSTODY'})
 rows=[]
 for name in GENERATED:
  p=ROOT/name;rows.append({'path':name,'tracked':name in TRACKED,'bytes':p.lstat().st_size,'symlink':os.readlink(p) if p.is_symlink() else None,'sha256':None if p.is_symlink() else sha(p)})
 partial=old/'DerivedData';canonical=ROOT/'build/DerivedData'
 assert partial.is_dir() and not partial.is_symlink() and not canonical.exists()
 cache={'previous':str(partial),'canonical':str(canonical),'directory_inode':partial.stat().st_ino,'disk_usage_kib':int(subprocess.check_output(['du','-sk',str(partial)],text=True).split()[0]),'acceptance':'NONE; interrupted compiler cache only, Xcode owns validity and any reuse'}
 save('CUSTODY-PLAN.json',{'source':HEAD,'generated_outputs':rows,'interrupted_result_sha256':sha(old/'result.json'),'partial_compiler_cache':cache,'old_hq_target':str(OUT/'failed-original-hq-e4-02'),'no_product_or_gate_source_changes':True})
 partial.rename(canonical);assert canonical.stat().st_ino==cache['directory_inode']
 for row in rows:
  p=ROOT/row['path'];q=OUT/'generated-inputs'/row['path'];q.parent.mkdir(parents=True,exist_ok=True)
  if row['tracked']:shutil.copy2(p,q)
  else:p.rename(q)
  assert (q.is_symlink() and os.readlink(q)==row['symlink']) if row['symlink'] else (q.is_file() and sha(q)==row['sha256'])
 old.rename(OUT/'failed-original-hq-e4-02')
 subprocess.run(['git','restore','--source='+HEAD,'--worktree','--',*TRACKED],cwd=ROOT,check=True)
 assert git('status','--porcelain=v1','--untracked-files=all')==b' M Vendor/HanlinSDK\n'
 rec.update(status='CANONICAL_NATIVE_INPUT_ROUTE_READY',partial_compiler_cache=cache,generated_outputs_preserved=len(rows),original_report_preserved=sha(OUT/'failed-original-hq-e4-02/result.json'),final_status=' M Vendor/HanlinSDK\n',source_changed=False)
 rc=0
finally:
 rec.update(state='finished',finished=datetime.datetime.now(datetime.timezone.utc).isoformat(),exit_code=rc,free_bytes=shutil.disk_usage(ROOT).free);storage.atomic(lp,rec);save('RESULT.json',rec);lock.close();print(json.dumps(rec))
raise SystemExit(rc)
