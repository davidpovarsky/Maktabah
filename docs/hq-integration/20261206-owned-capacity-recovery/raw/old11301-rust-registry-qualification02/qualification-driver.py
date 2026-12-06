import os,sys
if sys.version_info<(3,12):os.execv('/opt/homebrew/opt/python@3.12/libexec/bin/python3',['python3','-B',__file__])
import pathlib,json,hashlib,tarfile,tomllib,datetime,stat
base=pathlib.Path('/Users/m1/builds/otz-release-20261203')
reg=base/'cargo/registry';indexname='index.crates.io-1949cf8c6b5b557f'
src=reg/'src'/indexname;cache=reg/'cache'/indexname;index=reg/'index'/indexname/'.cache'
out=pathlib.Path('/Users/m1/builds/otz-full-v40-reader-recovery-e4c21e0a/evidence/old11301-rust-registry-qualification02');out.mkdir(parents=True,exist_ok=False)
rows=[];failures=[];total=0
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def indexpath(name):
 n=name.lower()
 return index/(n if len(n)==1 else '2/'+n if len(n)==2 else '3/'+n[0]+'/'+n if len(n)==3 else n[:2]+'/'+n[2:4]+'/'+n)
for crate in sorted(src.iterdir()):
 try:
  cfg=tomllib.loads((crate/'Cargo.toml').read_text());name=cfg['package']['name'];version=cfg['package']['version'];arc=cache/(name+'-'+version+'.crate')
  assert crate.name==name+'-'+version and arc.is_file() and not arc.is_symlink()
  indexentries=[]
  for x in indexpath(name).read_bytes().split(b'\0'):
   if x.startswith(b'{'):
    try:j=json.loads(x)
    except Exception:continue
    if j.get('name')==name and j.get('vers')==version:indexentries.append(j)
  assert len(indexentries)==1,('INDEX_RECORD',len(indexentries))
  h=digest(arc);assert h==indexentries[0]['cksum'],'ARCHIVE_CHECKSUM'
  covered=set();files=0;size=0;links=0
  with tarfile.open(arc,'r:gz') as tf:
   for member in tf:
    rel=pathlib.PurePosixPath(member.name)
    assert rel.parts[0]==crate.name and '..' not in rel.parts
    sub='/'.join(rel.parts[1:])
    if not sub:continue
    p=crate/sub
    if member.isdir():assert p.is_dir() and not p.is_symlink();continue
    covered.add(sub)
    if member.isfile():
     assert p.is_file() and not p.is_symlink() and p.stat().st_size==member.size,('FILE_SIZE',sub)
     with tf.extractfile(member) as f:mh=hashlib.file_digest(f,'sha256').hexdigest()
     assert mh==digest(p),('FILE_CONTENT',sub)
     files+=1;size+=member.size
    elif member.issym():assert p.is_symlink() and os.readlink(p)==member.linkname;links+=1
    else:raise AssertionError(('UNSUPPORTED_MEMBER',member.name,member.type))
  extra=[]
  for d,ds,fs in os.walk(crate):
   for n in fs:
    p=pathlib.Path(d)/n;rel=p.relative_to(crate).as_posix()
    if rel not in covered and rel!='.cargo-ok':extra.append(rel)
  assert not extra,('UNACCOUNTED',extra)
  rows.append({'name':name,'version':version,'archive_bytes':arc.stat().st_size,'archive_sha256':h,'registry_checksum':indexentries[0]['cksum'],'source_files':files,'source_bytes':size,'symlinks':links,'archive_url':'https://static.crates.io/crates/'+name+'/'+name+'-'+version+'.crate'});total+=size
 except BaseException as e:failures.append({'crate':str(crate),'error_type':type(e).__name__,'error':str(e)})
coveredArcs={x['name']+'-'+x['version']+'.crate' for x in rows}
uncovered=[x.name for x in cache.iterdir() if x.name not in coveredArcs]
result={'status':'ALL_REGISTRY_SOURCES_BYTE_IDENTICAL_TO_CHECKSUM_PINNED_CRATES' if not failures and not uncovered else 'INCOMPLETE_PRESERVING_SOURCE','source_crates':len(rows),'source_bytes':total,'failures':failures,'uncovered_archives':uncovered,'product_or_source_mutation':False,'finishedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat()}
(out/'CRATE-INVENTORY.json').write_text(json.dumps(rows,indent=2)+'\n');(out/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({**result,'failures':failures[:8],'uncovered_archives':uncovered[:8]},indent=2))
