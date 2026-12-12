#!/usr/bin/env python3
from pathlib import Path
import hashlib,json,shutil,sqlite3,subprocess,time,traceback
B=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a');W=B/'search-zayit-source';A=B/'native-build/zayit-unicode/schema3-admission-01';BUILD=B/'native-build/zayit-source-admission/build-01';O=B/'native-build/zayit-source-admission/cancellation-independent-01'
SWIFT=Path('/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc')
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for x in iter(lambda:f.read(8388608),b''):h.update(x)
 return h.hexdigest()
def write(name,v):(O/name).write_text(json.dumps(v,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
O.mkdir(exist_ok=False);(O/'ACTUAL_RUNNER.py').write_bytes(Path(__file__).read_bytes());start=time.monotonic();commands=[]
def run(label,argv,bound=120):
 t=time.monotonic()
 with (O/(label+'.stdout')).open('wb') as out,(O/(label+'.stderr')).open('wb') as err:r=subprocess.run(argv,stdout=out,stderr=err,timeout=bound)
 commands.append({'label':label,'argv':argv,'exit':r.returncode,'seconds':time.monotonic()-t,'stdoutSHA256':sha(O/(label+'.stdout')),'stderrSHA256':sha(O/(label+'.stderr'))});write('COMMANDS.json',commands);assert r.returncode==0,label
try:
 library=BUILD/'closed-binaries/libmaktabah_zayit_search.a'
 assert sha(library)=='fa0bb4bd6abdb271767f68d08865dcc454ff58d6034a376cfb535236b1a447e0'
 db=O/'isolated-padded-two-real-rows.db';shutil.copyfile(A/'actual-v42-two-rows.db',db)
 with db.open('r+b') as f:f.truncate(512*1024**2)
 assert db.stat().st_blocks*512<16*1024**2
 con=sqlite3.connect(db.as_uri()+'?mode=ro&immutable=1',uri=True)
 assert con.execute('SELECT count(*) FROM line').fetchone()[0]==2
 assert con.execute('PRAGMA quick_check').fetchone()[0]=='ok';con.close()
 index=O/'index';shutil.copytree(A/'candidate-index',index)
 metadata_path=index/'zayit-index-metadata.json';original_metadata=json.loads(metadata_path.read_text());metadata=dict(original_metadata);metadata.update({'database_sha256':sha(db),'source_db_size':db.stat().st_size})
 metadata_path.write_text(json.dumps(metadata,ensure_ascii=False,indent=2)+'\n')
 write('PATHS.json',{'seforim_db':str(db),'lexical_db':str(B/'datasets/lexical-v0.4.1/lexical.db'),'index_dir':str(index)})
 write('ISOLATED-FIXTURE.json',{'base':str(A/'actual-v42-two-rows.db'),'baseSHA256':sha(A/'actual-v42-two-rows.db'),'databaseSHA256':sha(db),'logicalBytes':db.stat().st_size,'allocatedBytes':db.stat().st_blocks*512,'adaptation':'Only sparse zero trailer added for a measurable real native hash interval; SQLite quick_check=ok and the same2 original real text rows. Index source hash and size reflect these actual test bytes. No production database opened or changed.','metadataBefore':original_metadata,'metadataAfter':metadata})
 sources=['Vendor/ZayitSearchPort/Swift/ZayitSearchModels.swift','Vendor/ZayitSearchPort/Swift/ZayitSearchEngineBridge.swift','Vendor/ZayitSearchPort/Swift/ZayitSearchRepository.swift','Tests/HQ/search/ZayitNativeIndependentCancellationAcceptance.swift','Tests/HQ/search/ZayitNativeCreateObserver.c']
 copies=[]
 for name in sources:
  p=W/name;q=O/'inputs'/p.name;q.parent.mkdir(exist_ok=True);q.write_bytes(p.read_bytes());copies.append({'source':name,'copy':str(q),'sha256':sha(q),'bytes':q.stat().st_size})
 write('INPUTS.json',{'head':subprocess.check_output(['git','-C',str(W),'rev-parse','HEAD']).decode().strip(),'sources':copies,'actualNativeLibrary':{'path':str(library),'sha256':sha(library)},'swiftCompiler':subprocess.check_output([str(SWIFT),'--version']).decode(),'buildReceiptSHA256':sha(BUILD/'RESULT.json'),'runnerSHA256':sha(Path(__file__))})
 obj=O/'observer.o';run('compile-observation-boundary',['cc','-O2','-std=c11','-c',str(O/'inputs/ZayitNativeCreateObserver.c'),'-o',str(obj)])
 binary=O/'original-native-cancellation'
 argv=[str(SWIFT),'-parse-as-library','-O','-swift-version','6',*[str(O/'inputs'/Path(x).name) for x in sources if x.endswith('.swift')],str(obj),str(library),'-Xlinker','--wrap=mzayit_engine_create','-Xlinker','--wrap=mzayit_engine_destroy','-Xlinker','-lpthread','-Xlinker','-ldl','-Xlinker','-lm','-o',str(binary)]
 run('compile-whole-original-swift',argv,180)
 run('original-native-cancellation',['taskset','-c','2',str(binary),str(O/'PATHS.json'),str(O/'RUNTIME.json')],90)
 runtime=json.loads((O/'RUNTIME.json').read_text());assert runtime['status']=='PASS'
 write('RESULT.json',{'status':'PASS','commands':commands,'runtimeSHA256':sha(O/'RUNTIME.json'),'checks':runtime['checks'],'passed':runtime['passed'],'failed':runtime['failed'],'binarySHA256':sha(binary),'sourceInputsSHA256':sha(O/'INPUTS.json'),'seconds':time.monotonic()-start,'scope':runtime['scope']})
 print((O/'RESULT.json').read_text())
except Exception as e:
 write('RESULT.json',{'status':'ERROR','error':repr(e),'traceback':traceback.format_exc(),'commands':commands,'seconds':time.monotonic()-start});raise
