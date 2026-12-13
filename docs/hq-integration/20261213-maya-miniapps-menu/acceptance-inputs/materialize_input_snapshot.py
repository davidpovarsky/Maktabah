from pathlib import Path
import datetime,hashlib,json,os,shutil,subprocess,tarfile,zlib
packet=Path(__file__).resolve().parent
out=packet.parent/'maya-miniapps44-materialized'
assert not out.exists(), 'Preserve existing materialization'
inputs=json.loads((packet/'SOURCE-INPUTS.json').read_text())
assert len(inputs)==154
objects=json.loads((packet/'BASELINE-GIT-OBJECTS.json').read_text())
assert len(objects['objects'])==7 and objects['complete_for_baseline_git_show'] is True
assert hashlib.sha256((packet/'SOURCE-INPUTS.json').read_bytes()).hexdigest()=='e9d59cee70a2dae014bbe51941903ae0c724d3e7831b5c90caf347f5c225c14a'
assert hashlib.sha256((packet/'BASELINE-GIT-OBJECTS.json').read_bytes()).hexdigest()=='194a3e1bc5d037a262027ecbef160cb00255ea0a9c933451d7b59d065f68babf'
source=out/'source';source.mkdir(parents=True)
for relative,item in inputs.items():
 p=packet/'inputs'/relative; b=p.read_bytes()
 assert not p.is_symlink() and len(b)==item['bytes'] and hashlib.sha256(b).hexdigest()==item['sha256']
 assert hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==item['git_blob']
 dest=source/relative;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(b)
 os.chmod(dest,0o755 if item['mode']=='100755' else 0o644)
def git(*args):
 return subprocess.check_output(['git','-c','gc.auto=0','-C',str(source),*args],stderr=subprocess.STDOUT,timeout=90)
git('init','--initial-branch=input/maya-miniapps44-6302672b')
for item in objects['objects']:
 p=packet/'baseline-git-objects'/item['relative_object_path'];b=p.read_bytes()
 assert len(b)==item['loose_bytes'] and hashlib.sha256(b).hexdigest()==item['loose_sha256']
 expanded=zlib.decompress(b); header,raw=expanded.split(b'\0',1)
 assert hashlib.sha1(expanded).hexdigest()==item['git_object_sha']
 assert header==item['kind'].encode()+b' '+str(item['raw_bytes']).encode()
 assert len(raw)==item['raw_bytes'] and hashlib.sha256(raw).hexdigest()==item['raw_sha256']
 dest=source/'.git/objects'/item['relative_object_path'];dest.parent.mkdir(parents=True,exist_ok=True)
 assert not dest.exists();dest.write_bytes(b)
git('add','--all')
git('-c','user.name=Maya Otzaria Agent','-c','user.email=maya-agent@local.invalid','commit','--no-gpg-sign','-m','Derived acceptance input snapshot for MiniApps44 from published 2e73b673; original baseline d7c objects retained')
head=git('rev-parse','HEAD').decode().strip();tree=git('rev-parse','HEAD^{tree}').decode().strip()
assert head!='2e73b673dddf78f9c400c0e364ed2a7876da6d63'
assert git('status','--porcelain','--untracked-files=all')==b''
assert set(git('ls-tree','-r','--name-only','HEAD').decode().splitlines())==set(inputs)
for path,item in inputs.items():
 assert git('rev-parse','HEAD:'+path).decode().strip()==item['git_blob']
 assert git('show','HEAD:'+path)==(source/path).read_bytes()
baseline=git('show','d7c032f6000baca5e8e10e43968d4dca222bd231:'+objects['baseline_path'])
assert hashlib.sha1(b'blob '+str(len(baseline)).encode()+b'\0'+baseline).hexdigest()=='57770e2735417b85a3f59ad078d736706bc2dd4f'
assert len(baseline)==74054
receipt={'owner':'agent-65fd71f2fada479eba99a2d312831a30','created_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'kind':'GENUINE_DERIVED_ACCEPTANCE_INPUT_SNAPSHOT','actual_head':head,'actual_tree':tree,
 'upstream_provenance_commit':'2e73b673dddf78f9c400c0e364ed2a7876da6d63','upstream_head_claimed':False,
 'source_files':154,'source_bytes':sum(i['bytes'] for i in inputs.values()),'all_inputs_exact':True,
 'source_inputs_sha256':hashlib.sha256((packet/'SOURCE-INPUTS.json').read_bytes()).hexdigest(),
 'baseline_commit':'d7c032f6000baca5e8e10e43968d4dca222bd231','baseline_blob':'57770e2735417b85a3f59ad078d736706bc2dd4f',
 'baseline_bytes':len(baseline),'baseline_git_show_verified':True,'baseline_git_path_objects':7,
 'complete_upstream_repository_or_history':False,'git_status_clean':True,
 'apple_runner_executed':False,'build_pass':False,'native_pass':False,'physical_pass':False,'testflight':False}
for n in ['SOURCE-INPUTS.json','SOURCE-MANIFEST.json','BASELINE-GIT-OBJECTS.json','PACKET-README.md']:
 (out/n).write_bytes((packet/n).read_bytes())
(out/'INPUT-SNAPSHOT.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
archive=out/'miniapps44-input-snapshot.tar.gz'
members=[p for p in out.rglob('*') if p.is_file() and p!=archive]
with tarfile.open(archive,'w:gz') as tar:
 for p in sorted(members):tar.add(p,arcname=str(p.relative_to(out)),recursive=False)
with tarfile.open(archive,'r:gz') as tar:
 actual=tar.getmembers();assert len(actual)==len(members) and all(m.isfile() for m in actual)
 for m in actual:assert tar.extractfile(m).read()==(out/m.name).read_bytes()
result={'snapshot':receipt,'archive_path':str(archive),'archive_bytes':archive.stat().st_size,'archive_sha256':hashlib.sha256(archive.read_bytes()).hexdigest(),'archive_files':len(members),
 'snapshot_receipt_sha256':hashlib.sha256((out/'INPUT-SNAPSHOT.json').read_bytes()).hexdigest()}
(out/'MATERIALIZATION-RECEIPT.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
print(json.dumps(result,ensure_ascii=False))

