import os,sys
if sys.version_info<(3,12):os.execv('/opt/homebrew/opt/python@3.12/libexec/bin/python3',['python3','-B',__file__])
sys.dont_write_bytecode=True
import pathlib,json,hashlib,subprocess,importlib.util,stat,datetime,time,shutil
idx=pathlib.Path('/Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/index-owned')
corpus=pathlib.Path('/Users/m1/validation/otz-final01-corpus-v40-20261203')
out=pathlib.Path('/Users/m1/builds/otz-full-v40-reader-recovery-e4c21e0a/evidence/closed-native-index-qualification01')
out.mkdir(parents=True,exist_ok=False)
result={'status':'PREPARING','scope':'Storage restoration byte proof only; no native/product test, no download, no materialized data copy, no removal','startedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat()}
def write(n,x):(out/n).write_text(json.dumps(x,indent=2)+'\n')
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def st(p):
 s=p.lstat();return {'inode':s.st_ino,'device':s.st_dev,'uid':s.st_uid,'size':s.st_size,'mtime_ns':s.st_mtime_ns,'ctime_ns':s.st_ctime_ns}
try:
 assert idx.resolve(strict=True)==idx and not idx.is_symlink() and idx.stat().st_uid==501
 mb=(corpus/'otzaria-search-manifest.json').read_bytes();assert hashlib.sha256(mb).hexdigest()=='c10824ac3cc38514b64cb59e0c588c8b56d5d86ac3213bcd56bd75048cfb2b8b'
 manifest=json.loads(mb);parts=manifest['lexicalArtifact']['parts']
 restored=json.loads((corpus/'OTZARIA-PARTS-RESTORE.json').read_text());assert restored['status']=='PASS' and restored['partCount']==15 and restored['artifactIdentity']==manifest['artifactIdentity']
 (out/'original-manifest.json').write_bytes(mb)
 (out/'original-parts-restore.json').write_bytes((corpus/'OTZARIA-PARTS-RESTORE.json').read_bytes())
 (out/'original-retention-pin.json').write_bytes((idx.parent/'.storage-pin').read_bytes())
 observer=pathlib.Path('/Users/m1/builds/otz-integration-sdk-82e3b3e5/failed-export-sharing-20261206/metadata_observer_v2.py')
 assert sha(observer)=='f6ce8d684f0e073509868714565910353e1c972e388509cd7cd8a899c3c2b729'
 spec=importlib.util.spec_from_file_location('original_meta_observer',observer);mod=importlib.util.module_from_spec(spec);spec.loader.exec_module(mod)
 before={str(p):st(p) for p in [idx,*idx.iterdir(),*[corpus/'otzaria-parts'/x['assetName'] for x in parts]]}
 observed=mod.snapshot(idx);write('output-full-metadata.json',observed)
 for name in ['meta.json','otzaria_index_meta.json','.tantivy-meta.lock','.tantivy-writer.lock']:
  (out/('retained-'+name.lstrip('.'))).write_bytes((idx/name).read_bytes())
 rows=[];assembled={}
 for part in parts:
  src=corpus/'otzaria-parts'/part['assetName'];assert src.resolve(strict=True)==src and src.is_file() and not src.is_symlink()
  assert src.stat().st_size==part['packagedBytes'] and sha(src)==part['sha256'],('PART_HASH',src.name)
  name=part['destinationPath'];assert pathlib.Path(name).name==name and name in observed
  entry=assembled.setdefault(name,{'sha':hashlib.sha256(),'bytes':0,'parts':[]})
  assert part['destinationOffset']==entry['bytes'],('OFFSET',name)
  args=['/usr/bin/nice','-n','10','/opt/homebrew/bin/zstd','-q','-d','-c','--',str(src)]
  start=time.monotonic();chunkhash=hashlib.sha256();count=0
  with (out/(part['assetName']+'.stderr.log')).open('wb') as err:
   p=subprocess.Popen(args,stdout=subprocess.PIPE,stderr=err)
   with p.stdout:
    while True:
     b=p.stdout.read(1024*1024)
     if not b:break
     entry['sha'].update(b);chunkhash.update(b);count+=len(b)
   rc=p.wait(timeout=10)
  assert rc==0 and count==part['uncompressedBytes'],('DECOMPRESS',src.name,rc,count)
  entry['bytes']+=count;entry['parts'].append(src.name)
  rows.append({'part':src.name,'input_sha256':part['sha256'],'input_bytes':part['packagedBytes'],'destination':name,'offset':part['destinationOffset'],'output_bytes':count,'output_chunk_sha256':chunkhash.hexdigest(),'seconds':time.monotonic()-start,'exit_code':rc})
  write('PROGRESS.json',{'verifiedParts':len(rows),'parts':rows})
 outputs=[]
 for name,entry in assembled.items():
  digest=entry['sha'].hexdigest();old=observed[name]
  assert entry['bytes']==old['bytes'] and digest==old['sha256'],('OUTPUT_MISMATCH',name)
  outputs.append({'path':name,'bytes':entry['bytes'],'sha256':digest,'currentOutputMatches':True,'parts':entry['parts']})
 assert len(outputs)==7 and sum(x['bytes'] for x in outputs)==manifest['lexicalArtifact']['extractedBytes']
 assert set(observed)==set(assembled)|{'.','otzaria_index_meta.json','.tantivy-meta.lock','.tantivy-writer.lock'},'UNEXPECTED_OUTPUT'
 assert before=={p:st(pathlib.Path(p)) for p in before},'SOURCE_STAT_CHANGED'
 write('stat-witnesses.json',before);write('part-streams.json',rows);write('restoration-proof.json',outputs)
 result.update(status='EXACT_ORIGINAL_PARTS_STREAM_RECONSTRUCT_ALL_7_OUTPUTS',parts=15,packaged_bytes=sum(x['input_bytes'] for x in rows),reconstructed_bytes=sum(x['bytes'] for x in outputs),output_files=7,source_parts_preserved=True,existing_output_unchanged=True,removed_files=0,retirement_eligible_large_files=[x['path'] for x in outputs if x['bytes']>1024*1024],observer_sha256=sha(observer),product_test_replayed=False)
except BaseException as e:
 result.update(status='FAIL_PRESERVING_ALL_SOURCE',error_type=type(e).__name__,error=str(e));write('RESULT.json',result);raise
finally:
 result['finishedUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();result['free_bytes']=shutil.disk_usage(out).free;write('RESULT.json',result)
print(json.dumps(result,indent=2))
