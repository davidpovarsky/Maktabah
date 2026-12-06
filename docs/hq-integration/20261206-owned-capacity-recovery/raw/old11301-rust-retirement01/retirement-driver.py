import os,sys
if sys.version_info<(3,12):os.execv('/opt/homebrew/opt/python@3.12/libexec/bin/python3',['python3','-B',__file__])
import pathlib,json,hashlib,subprocess,datetime,stat,shutil,gzip
base=pathlib.Path('/Users/m1/builds/otz-release-20261203')
tool=base/'rustup/toolchains/stable-aarch64-apple-darwin';reg=base/'cargo/registry'
own=pathlib.Path('/Users/m1/builds/otz-full-v40-reader-recovery-e4c21e0a/evidence')
out=own/'old11301-rust-retirement01';out.mkdir(parents=True,exist_ok=False)
result={'schema':1,'owner':'/root/core_search','authorization':'Root authorized only isolated old11301 toolchain and registry if exact regenerable manifests/checksums are retained and no active/current dependency remains.','startedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'removed_paths':[],'unique_source_logs_ipa_or_cargo_bin_removed':False}
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def write(name,body):
 with (out/name).open('w') as f:json.dump(body,f,indent=2);f.write('\n');f.flush();os.fsync(f.fileno())
try:
 original=json.loads((own/'old11301-rust-retirement-qualification01/RESULT.json').read_text())
 registry=json.loads((own/'old11301-rust-registry-qualification02/RESULT.json').read_text())
 assert len(original['upstream'])==6 and all(x['status']=='OFFICIAL_PINNED_DISTRIBUTION_AVAILABLE' and x['sha256']==x['official_sidecar_sha256'] for x in original['upstream'])
 assert registry['status']=='ALL_REGISTRY_SOURCES_BYTE_IDENTICAL_TO_CHECKSUM_PINNED_CRATES' and registry['source_crates']==275 and not registry['failures'] and not registry['uncovered_archives']
 # Source manifests survive outside the retirement scope and retain complete original pinning.
 for x in original['manifests']:
  p=own/'old11301-rust-retirement-qualification01/manifests'/x['name'];assert digest(p)==x['sha256']
 expected=set()
 lib=tool/'lib/rustlib'
 for p in lib.glob('manifest-*'):
  for line in p.read_text().splitlines():
   assert line.startswith('file:'),('UNSUPPORTED_MANIFEST_ENTRY',line)
   expected.add(line[5:])
 known={'lib/rustlib/'+p.name for p in lib.iterdir() if p.is_file() and (p.name.startswith('manifest-') or p.name in ['components','multirust-config.toml','multirust-channel-manifest.toml','rust-installer-version'])}
 inventory=[];rootstates=[]
 for root in [tool,reg]:
  assert root.resolve(strict=True)==root and not root.is_symlink() and root.stat().st_uid==501
  rootstates.append({'path':str(root),'inode':root.stat().st_ino,'uid':root.stat().st_uid})
  for d,ds,fs in os.walk(root,followlinks=False):
   for n in ds:
    p=pathlib.Path(d)/n;assert not p.is_symlink() and p.stat().st_uid==501,('UNEXPECTED_DIR',str(p))
   for n in fs:
    p=pathlib.Path(d)/n;s=p.lstat();assert stat.S_ISREG(s.st_mode) and s.st_uid==501 and s.st_nlink==1,('UNEXPECTED_FILE',str(p))
    rel=p.relative_to(root).as_posix()
    if root==tool:assert rel in expected or rel in known,('UNACCOUNTED_TOOLCHAIN_FILE',rel)
    inventory.append({'root':str(root),'path':rel,'inode':s.st_ino,'mode':stat.S_IMODE(s.st_mode),'uid':s.st_uid,'gid':s.st_gid,'bytes':s.st_size,'mtime_ns':s.st_mtime_ns,'sha256':digest(p)})
  handles=subprocess.run(['/usr/sbin/lsof','-nPl','+D',str(root)],capture_output=True,text=True,timeout=35)
  (out/(root.name+'-lsof.stdout')).write_text(handles.stdout);(out/(root.name+'-lsof.stderr')).write_text(handles.stderr)
  assert handles.returncode==1 and not handles.stdout.strip() and not handles.stderr.strip(),('ACTIVE_OR_UNVERIFIED_HANDLES',str(root))
 raw=(json.dumps(inventory,sort_keys=True,indent=2)+'\n').encode()
 (out/'DELETED-CACHE-INVENTORY.json.gz').write_bytes(gzip.compress(raw,mtime=0))
 assert gzip.decompress((out/'DELETED-CACHE-INVENTORY.json.gz').read_bytes())==raw
 # Hold on any current owner that claims the historical path.
 live=[]
 for f in pathlib.Path('/Users/m1/.local/state/mac-storage/leases').glob('*.json'):
  try:
   x=json.loads(f.read_text());pid=x.get('pid')
   if x.get('state')=='running' and isinstance(pid,int):
    try:os.kill(pid,0)
    except ProcessLookupError:continue
    w=str(x.get('workspace',''))
    if w==str(base) or w.startswith(str(base)+'/'):live.append({k:x.get(k) for k in ['workspace','owner','pid','profile']})
  except (OSError,ValueError):pass
 assert not live,('ACTIVE_HISTORICAL_OWNER',live)
 ps=subprocess.run(['/usr/bin/pgrep','-fl',str(base)],text=True,capture_output=True,timeout=10)
 assert ps.returncode==1 and not ps.stdout.strip() and not ps.stderr.strip(),('ACTIVE_OLD_ROOT_PROCESS',ps.stdout)
 controls=[]
 sdk=pathlib.Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5')
 for name in ['original-editor-producer','original-editor-package-cache-control']:
  repo=sdk/name
  for pattern in [str(base),r'CARGO_HOME|RUSTUP_HOME|rustup/toolchains']:
   cp=subprocess.run(['git','-C',str(repo),'grep','-n','-E',pattern,'HEAD','--','Tools','Modules','OriginalEditorFramework','Anytype.xcodeproj'],capture_output=True,text=True,timeout=20)
   assert cp.returncode==1 and not cp.stdout.strip() and not cp.stderr.strip(),('POSSIBLE_ORIGINAL_RELEASE_DEPENDENCY',name,pattern,cp.stdout[:1000])
   controls.append({'repo':str(repo),'source':subprocess.check_output(['git','-C',str(repo),'rev-parse','HEAD'],text=True).strip(),'pattern':pattern,'exit':cp.returncode,'matches':0})
 result.update(status='ADMITTED_REGENERABLE_OWNED_CACHE_ONLY',roots=rootstates,file_count=len(inventory),logical_bytes=sum(x['bytes'] for x in inventory),inventory_sha256=hashlib.sha256(raw).hexdigest(),compressed_inventory_sha256=digest(out/'DELETED-CACHE-INVENTORY.json.gz'),toolchain_official_components=6,registry_original_crates=275,source_dependency_checks=controls,builder_live_statement='Current original HQ engine_rebuild_skipped and rebuild_zayit_framework=false; old Rust root absent from CARGO_HOME/RUSTUP_HOME/PATH per builder.',before_free_bytes=shutil.disk_usage(base).free)
 write('ADMISSION.json',result)
 # Recheck every exact path identity/size/mtime before scoped rmtree; no foreign or broadened target.
 for x in inventory:
  p=pathlib.Path(x['root'])/x['path'];s=p.lstat()
  assert (s.st_ino,s.st_uid,s.st_size,s.st_mtime_ns)==(x['inode'],x['uid'],x['bytes'],x['mtime_ns']),('RACE',str(p))
 for row in rootstates:
  p=pathlib.Path(row['path']);assert p.stat().st_ino==row['inode'] and p.resolve()==p
  shutil.rmtree(p);result['removed_paths'].append(str(p));write('PROGRESS.json',{'removed_paths':result['removed_paths']})
 assert (base/'cargo/bin').is_dir() and (base/'rustup/settings.toml').is_file()
 result.update(status='ONLY_CLOSED_REGENERABLE_RUST_TOOLCHAIN_AND_REGISTRY_RETIRED',after_free_bytes=shutil.disk_usage(base).free,preserved=['cargo/bin','cargo/git','cargo/env','rustup/settings.toml','all historical project source/logs/IPA'])
 result['observed_free_delta_bytes']=result['after_free_bytes']-result['before_free_bytes']
except BaseException as e:
 result.update(status='FAILED_OR_HELD_WITH_EXACT_PARTIAL_RECEIPT',error_type=type(e).__name__,error=str(e));write('RESULT.json',result);raise
finally:
 result['finishedUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();write('RESULT.json',result)
print(json.dumps(result,indent=2))
