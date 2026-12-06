from pathlib import Path
import datetime,fcntl,hashlib,json,os,runpy,shutil,subprocess,sys,stat,tarfile,zipfile
ROOT=Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer')
BASE=Path('/Users/m1/builds/otz-integration-release-82e3b3e5')
OUT=BASE/'resume-e4c21e0a-native-source-01/original-package-recovery-03'
HEAD='cfd745723ca6ed532b6c7b39e01c34c922bb42e1'
GENERATED=['GoogleService-Info.plist','app.json','babel.config.js','metro.config.js','node_modules','package.json']
def git(*a,cwd=ROOT):return subprocess.check_output(['git','-c','gc.auto=0',*a],cwd=cwd)
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def save(n,v):(OUT/n).write_text(json.dumps(v,sort_keys=True,indent=2)+'\n')
sys.path.insert(0,'/Users/m1/.local/share/mac-storage');import mac_storage as storage
from types import SimpleNamespace
plan=storage.plan(SimpleNamespace(workspace=str(ROOT),project='Maktabah / Otzaria',profile='otz-original-package-recovery-e4c21e0a-03',dependency_file=[]))
lock=(storage.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert git('rev-parse','HEAD').decode().strip()==HEAD
closed=json.loads((BASE/'runtime-execution/hq-debug-app-e4c21e0a-07/SUPERVISOR-RESULT.json').read_bytes())
assert closed['state']=='finished' and closed['child_still_alive'] is False and closed['exit_code']==1
assert not [x for x in storage.leases() if x.get('workspace')==str(ROOT)]
OUT.mkdir(exist_ok=False)
peers=storage.leases();free=shutil.disk_usage(ROOT).free;required=64*1024**2+4*1024**3+sum(max(0,int(x.get('estimate_incremental_bytes',0))) for x in peers)
save('ADMISSION.json',{'free_bytes':free,'required_bytes':required,'peers':peers,'incremental_bytes':64*1024**2,'os_margin_bytes':4*1024**3,'scope':'Same-filesystem custody only; original extractor/resolver not launched.'})
assert free>=required
rec={**plan,'state':'running','pid':os.getpid(),'owner':'/root/build_release','started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'estimate_incremental_bytes':64*1024**2,'source':HEAD,'source_changed':False,'native_build_accepted':False}
lp=storage.STATE/'leases'/(plan['job_key']+'.json');assert not lp.exists();storage.atomic(lp,rec);save('START.json',rec)
rc=1
try:
 old=ROOT/'build/hq-stage2';report=json.loads((old/'result.json').read_bytes());assert report['status']=='FAILED' and report['checkout_sha']==HEAD
 assert sha(old/'result.json')=='5031e9299b1c23c005defa18f921c4ed574b2c732bc00abba32ef0b2457a3f29'
 sys.path.insert(0,str(ROOT/'Scripts/CI'))
 gate=runpy.run_path(str(ROOT/'Scripts/CI/final_integration_source.py'))
 status=runpy.run_path(str(ROOT/'Scripts/CI/reviewed_composed_notebook_vendor.py'))['application_host_status'](ROOT,gate)
 assert status==' M Vendor/HanlinSDK\0'
 pkg=ROOT/'build/SourcePackages/checkouts/TorahInspectorKit'
 assert pkg.resolve()==pkg and not pkg.is_symlink() and pkg.stat().st_uid==os.getuid()
 assert git('rev-parse','HEAD',cwd=pkg).decode().strip()=='fc4b0aca347e6ad9f9172231b3f06d0fba184fea'
 assert git('status','--porcelain=v1','--untracked-files=all',cwd=pkg)==b''
 handles=subprocess.run(['/usr/sbin/lsof','+D',str(pkg)],capture_output=True,text=True,timeout=10)
 assert handles.returncode==1 and not handles.stdout and not handles.stderr, 'Package has open handles or unavailable ownership observation'
 zip_path=old/'inputs/12763481138.zip';tar_path=old/'inputs/SourcePackages.tar'
 assert sha(zip_path)=='9c0eb8afe950b93d40ed78507da45a7050babc39945f7fa3ae47d29db1686fdd'
 with zipfile.ZipFile(zip_path) as z:
  names=[n for n in z.namelist() if Path(n).name=='SourcePackages.tar'];assert len(names)==1
  with z.open(names[0]) as f:member_digest=hashlib.file_digest(f,'sha256').hexdigest()
 assert sha(tar_path)==member_digest
 mismatches=[];checked=0
 with tarfile.open(tar_path) as t:
  assert t.extractfile('SourcePackages/checkouts/TorahInspectorKit/.git/HEAD').read().decode().strip()=='157676f511990756fa4cd8337c744903d4dc9ef6'
  for m in t.getmembers():
   if not m.isfile():continue
   q=ROOT/'build'/m.name
   if not q.is_relative_to(ROOT/'build/SourcePackages/checkouts') or not q.exists():continue
   s=q.lstat()
   if not stat.S_ISREG(s.st_mode) or s.st_mode&stat.S_IWUSR:continue
   with t.extractfile(m) as f:expected=hashlib.file_digest(f,'sha256').hexdigest()
   actual=sha(q);checked+=1
   if s.st_size!=m.size or actual!=expected:
    assert q.is_relative_to(pkg),str(q)
    mismatches.append({'path':m.name,'archive_bytes':m.size,'current_bytes':s.st_size,'archive_sha256':expected,'current_sha256':actual})
 assert len(mismatches)==26 and checked==83
 diagnostic_path=BASE/'resume-e4c21e0a-native-source-01/original-package-recovery-02/READONLY-DIAGNOSTIC.json'
 assert sha(diagnostic_path)=='33c8f9dd15554c4eeeb017a9192279883710f3d30b254dcf9d1ba3901b1ad2cd'
 diagnostic=json.loads(diagnostic_path.read_bytes());assert mismatches==diagnostic['mismatches']
 prior_path=BASE/'resume-e4c21e0a-native-source-01/original-package-recovery-01/CUSTODY-PLAN.json'
 prior=json.loads(prior_path.read_bytes())
 previous={r['path']:r for r in prior['mismatches']};current={r['path']:r for r in mismatches}
 assert {p:r for p,r in previous.items() if '/.git/' not in p}=={p:r for p,r in current.items() if '/.git/' not in p}
 changed=[p for p in sorted(set(previous)|set(current)) if previous.get(p)!=current.get(p)]
 expected=['SourcePackages/checkouts/TorahInspectorKit/.git/logs/HEAD','SourcePackages/checkouts/TorahInspectorKit/.git/logs/refs/heads/codex/shared-torah-inspector','SourcePackages/checkouts/TorahInspectorKit/.git/logs/refs/remotes/origin/HEAD','SourcePackages/checkouts/TorahInspectorKit/.git/packed-refs']
 assert changed==expected
 assert sha(pkg/'.git/packed-refs')==previous[expected[-1]]['archive_sha256']
 save('PRIOR-CAUSAL-PROOF.json',{'path':str(prior_path),'sha256':sha(prior_path),'current_exact_diagnostic_sha256':sha(diagnostic_path),'same_all_non_git_mismatches':True,'changed_git_metadata_rows':changed,'current_mismatch_count':26,'previous_mismatch_count':27,'same_archive':member_digest==prior['archive_tar_sha256'],'current_source_unchanged':True,'scope':'Current clean fc4b checkout has the same actual product delta; three new resolver reflogs and archive-equal packed refs are recorded exactly, not normalized or allowed in the original extractor.'})
 dd=ROOT/'build/DerivedData';assert dd.stat().st_ino==29752340
 inventory=[]
 for p in sorted(pkg.rglob('*')):
  s=p.lstat();entry={'path':str(p.relative_to(pkg)),'inode':s.st_ino,'uid':s.st_uid,'mode':stat.S_IMODE(s.st_mode),'bytes':s.st_size}
  if p.is_symlink():entry['target']=os.readlink(p)
  elif p.is_file():entry['sha256']=sha(p)
  elif not p.is_dir():raise AssertionError('Unexpected cache node')
  inventory.append(entry)
 generated=[]
 for name in GENERATED:
  p=ROOT/name;generated.append({'path':name,'bytes':p.lstat().st_size,'symlink':os.readlink(p) if p.is_symlink() else None,'sha256':None if p.is_symlink() else sha(p)})
 record={'source':HEAD,'archive_zip_sha256':sha(zip_path),'archive_tar_sha256':member_digest,'resolved_package_revision':'fc4b0aca347e6ad9f9172231b3f06d0fba184fea','archive_package_revision':'157676f511990756fa4cd8337c744903d4dc9ef6','readonly_checked':checked,'mismatches':mismatches,'package_inode':pkg.stat().st_ino,'package_inventory':inventory,'generated_outputs':generated,'action':'Preserve complete clean resolved checkout and failed original input preparation; next original extractor/resolver recreates canonical pinned checkout.','no_guard_or_source_changes':True}
 save('CUSTODY-PLAN.json',record)
 pkg.rename(OUT/'resolved-TorahInspectorKit-fc4b0aca');assert (OUT/'resolved-TorahInspectorKit-fc4b0aca').stat().st_ino==record['package_inode']
 for row in generated:
  p=ROOT/row['path'];q=OUT/'generated-inputs'/row['path'];q.parent.mkdir(parents=True,exist_ok=True);p.rename(q)
  assert (q.is_symlink() and os.readlink(q)==row['symlink']) if row['symlink'] else (q.is_file() and sha(q)==row['sha256'])
 old.rename(OUT/'failed-original-hq-e4-07')
 assert git('status','--porcelain=v1','--untracked-files=all')==b' M Vendor/HanlinSDK\n'
 assert dd.stat().st_ino==29752340
 rec.update(status='ORIGINAL_PACKAGE_EXTRACTION_RETRY_READY',preserved_package_files=len(inventory),generated_outputs_preserved=len(generated),original_report_preserved=sha(OUT/'failed-original-hq-e4-07/result.json'),source_changed=False,pinned_revision_changed=False,acceptance_changed=False)
 rc=0
finally:
 rec.update(state='finished',finished=datetime.datetime.now(datetime.timezone.utc).isoformat(),exit_code=rc,estimate_incremental_bytes=0,free_bytes=shutil.disk_usage(ROOT).free);storage.atomic(lp,rec);save('RESULT.json',rec);lock.close();print(json.dumps(rec))
raise SystemExit(rc)
