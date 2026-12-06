import os,sys
if sys.version_info<(3,12):os.execv('/opt/homebrew/opt/python@3.12/libexec/bin/python3',['python3','-B',__file__])
import pathlib,json,hashlib,subprocess,datetime,stat,shutil
base=pathlib.Path('/Users/m1/builds/otz-full-v40-reader-recovery-e4c21e0a/evidence')
q=base/'closed-native-index-qualification01';out=base/'closed-native-index-retirement01';out.mkdir(parents=True,exist_ok=False)
idx=pathlib.Path('/Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/index-owned')
corpus=pathlib.Path('/Users/m1/validation/otz-final01-corpus-v40-20261203')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def write(name,body):
 with (out/name).open('w') as f:json.dump(body,f,indent=2);f.write('\n');f.flush();os.fsync(f.fileno())
def witness(p):
 s=p.lstat();return {'inode':s.st_ino,'device':s.st_dev,'uid':s.st_uid,'size':s.st_size,'mtime_ns':s.st_mtime_ns,'ctime_ns':s.st_ctime_ns}
result={'schema':1,'owner':'/root/core_search','authorization':'Root explicitly authorized targeted closed native index output retirement only after exact retained-part reconstruction, closed consumers, no handles and source/custody preservation.','startedUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'removed':[],'canonical_database_or_parts_removed':False,'product_tests_replayed':0}
try:
 assert idx.resolve(strict=True)==idx and idx.stat().st_uid==501 and idx.stat().st_ino==17193467
 qr=json.loads((q/'RESULT.json').read_text());assert qr['status']=='EXACT_ORIGINAL_PARTS_STREAM_RECONSTRUCT_ALL_7_OUTPUTS'
 manifest=json.loads((q/'original-manifest.json').read_text());assert digest(corpus/'otzaria-search-manifest.json')==digest(q/'original-manifest.json')
 observed=json.loads((q/'output-full-metadata.json').read_text());oldstats=json.loads((q/'stat-witnesses.json').read_text())
 wanted=qr['retirement_eligible_large_files']
 expected=['334035800b4e47d1b3640990bff95f50.'+x for x in ['fast','fieldnorm','idx','pos','store','term']]
 assert wanted==expected and sum(observed[n]['bytes'] for n in wanted)==5696229631
 assert set(x.name for x in idx.iterdir())==set(observed)-{'.'}
 for part in manifest['lexicalArtifact']['parts']:
  p=corpus/'otzaria-parts'/part['assetName'];assert witness(p)==oldstats[str(p)],('SOURCE_CHANGED',p.name)
 handles=subprocess.run(['/usr/sbin/lsof','-nPl','+D',str(idx)],capture_output=True,text=True,timeout=30)
 (out/'lsof.stdout').write_text(handles.stdout);(out/'lsof.stderr').write_text(handles.stderr)
 assert handles.returncode==1 and not handles.stdout.strip() and not handles.stderr.strip(),'ACTIVE_OR_UNVERIFIED_HANDLES'
 targets=[]
 for name in wanted:
  p=idx/name;s=p.lstat();row=observed[name]
  assert p.resolve(strict=True)==p and stat.S_ISREG(s.st_mode) and s.st_uid==501 and s.st_ino==row['inode'] and s.st_size==row['bytes'] and s.st_nlink==1
  assert witness(p)==oldstats[str(p)] and digest(p)==row['sha256'],('OUTPUT_CHANGED',name)
  targets.append({'path':str(p),**row})
 result.update(status='ADMITTED_EXACT_DERIVED_SEGMENTS',target_bytes=sum(x['bytes'] for x in targets),targets=targets,proof=str(q/'restoration-proof.json'),proof_sha256=digest(q/'restoration-proof.json'),metadata_sha256=digest(q/'output-full-metadata.json'),open_handles=[],before_free_bytes=shutil.disk_usage(idx).free,consumer_release={'reader_study':'Only canonical seforim.db; no old index dependency. Confirmed by live owner.','build_release':'Current source/CI and upcoming real app bootstrap/Study22 have no old validation path dependency. Confirmed by live owner.','root':'Coordinated targeted phase close authorized after exact byte reconstruction.'})
 write('ADMISSION.json',result)
 for name in wanted:
  p=idx/name;assert witness(p)==oldstats[str(p)],('RACE',name)
  p.unlink();result['removed'].append(name);write('PROGRESS.json',{'removed':result['removed'],'all_other_source_retained':True})
 retained={p.name: {'bytes':p.stat().st_size,'sha256':digest(p)} for p in idx.iterdir()}
 assert set(retained)=={'meta.json','otzaria_index_meta.json','.tantivy-meta.lock','.tantivy-writer.lock'}
 for name,v in retained.items():assert v['bytes']==observed[name]['bytes'] and v['sha256']==observed[name]['sha256']
 marker={'status':'DERIVED_SEGMENT_FILES_RETIRED_AFTER_EXACT_RECONSTRUCTION_PROOF','atUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),'path':str(idx),'removed_segments':wanted,'retained_metadata_and_locks':retained,'original_parts':str(corpus/'otzaria-parts'),'original_manifest':str(corpus/'otzaria-search-manifest.json'),'proof':str(q/'restoration-proof.json'),'receipt':str(out/'RESULT.json'),'note':'This historical native component index is offline. Reconstruct exact segments from preserved original parts before any future use. It is not a current app container or fixture.'}
 mp=idx.parent/'RETIRED-NATIVE-SEGMENTS-e4c21e0a.json';assert not mp.exists();mp.write_text(json.dumps(marker,indent=2)+'\n')
 result.update(status='ONLY_SIX_CLOSED_DERIVED_SEGMENT_FILES_RETIRED',retained_metadata_and_locks=retained,marker=str(mp),after_free_bytes=shutil.disk_usage(idx).free)
 result['observed_free_delta_bytes']=result['after_free_bytes']-result['before_free_bytes']
except BaseException as e:
 result.update(status='FAILED_OR_HELD_WITH_EXACT_PARTIAL_RECEIPT',error_type=type(e).__name__,error=str(e));write('RESULT.json',result);raise
finally:
 result['finishedUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat();write('RESULT.json',result)
print(json.dumps({k:v for k,v in result.items() if k!='targets'},indent=2))
