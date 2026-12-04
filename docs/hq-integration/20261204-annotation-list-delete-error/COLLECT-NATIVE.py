import pathlib,json,hashlib,tarfile,time,base64
root=pathlib.Path('/Users/m1/builds/Maktabah-d7f79404-annotation-list-delete-error-29cba681')
phases=['baseline01','candidate01']
for phase in phases:
 w=json.loads((root/(phase+'-WRAPPER.json')).read_text())
 assert w['status']=='TERMINAL' and not w['owned_group_remaining']
files=[]
for phase in phases:
 d=root/phase
 for p in sorted(d.rglob('*')):
  if p.is_file() and 'module-cache' not in p.parts and p.name!='checks' and '__pycache__' not in p.parts:
   files.append(p)
 for p in sorted(root.glob(phase+'-*')):
  if p.is_file():files.append(p)
for name in ['launch_annotation_delete_component.py','SOURCE-MANIFEST.json','SOURCE.tar.gz','CANDIDATE-SOURCE.json']:
 files.append(root/name)
assert len(set(files))==len(files)
rows=[{'path':str(p.relative_to(root)),'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted(files)]
index={'at':time.time(),'phases':phases,'files':rows,'excluded':['source staging tree duplicated by input snapshots','compiler binaries (SHA retained in RESULT)','module-cache','__pycache__'],'product_checks_per_phase':49,'setup_checks_per_phase':2,'native_jobs_terminal':True}
idx=root/'RAW-INDEX.json';assert not idx.exists();idx.write_text(json.dumps(index,indent=2)+'\n')
archive=root/'RAW-EVIDENCE01.tar.gz';assert not archive.exists()
with tarfile.open(archive,'w:gz') as tf:
 for p in sorted(files)+[idx]:tf.add(p,arcname=str(p.relative_to(root)),recursive=False)
print(json.dumps({'archive':str(archive),'bytes':archive.stat().st_size,'sha256':hashlib.sha256(archive.read_bytes()).hexdigest(),'raw_files':len(rows),'tar_members':len(rows)+1,'index_sha256':hashlib.sha256(idx.read_bytes()).hexdigest()}))
