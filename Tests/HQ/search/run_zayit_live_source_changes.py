#!/usr/bin/env python3
from pathlib import Path
import hashlib,json,os,selectors,shutil,sqlite3,subprocess,time,traceback
B=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a');W=B/'search-zayit-source';A=B/'native-build/zayit-unicode/schema3-admission-01';BUILD=B/'native-build/zayit-source-admission/build-01';O=B/'native-build/zayit-source-admission/live-source-02'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def stamp(p):
 s=p.stat();return {'bytes':s.st_size,'inode':s.st_ino,'mtimeNs':s.st_mtime_ns,'ctimeNs':s.st_ctime_ns}
def write(name,v):(O/name).write_text(json.dumps(v,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
def change_title(p):
 con=sqlite3.connect(p);title=con.execute('SELECT title FROM book WHERE id=110').fetchone()[0];con.execute('UPDATE book SET title=? WHERE id=110',(title.replace('ש','ת',1),));con.commit();con.close()
O.mkdir(exist_ok=False);(O/'ACTUAL_RUNNER.py').write_bytes(Path(__file__).read_bytes());start=time.monotonic();cases=[];proc=None
try:
 consumer=BUILD/'closed-binaries/current-zayit-ffi-consumer';assert sha(consumer)=='1d632308e1c6b2a501dec2aacf6d6a931bc04eb839d32412a957f276d5756554'
 write('INPUTS.json',{'head':subprocess.check_output(['git','-C',str(W),'rev-parse','HEAD']).decode().strip(),'consumer':{'path':str(consumer),'sha256':sha(consumer)},'buildReceiptSHA256':sha(BUILD/'RESULT.json'),'originalFixtureSHA256':sha(A/'actual-v42-two-rows.db'),'runnerSHA256':sha(Path(__file__))})
 request={'query':'בראשית','near':0,'offset':0,'limit':50,'filters':{'book_id':None,'category_id':None,'book_ids':[],'line_ids':[],'base_book_only':False}}
 for label in ['same_inode_same_size_restored_mtime','atomic_replacement','repointed_alias']:
  case=O/label;case.mkdir();db=case/'database.db';shutil.copyfile(A/'actual-v42-two-rows.db',db);selected=db
  if label=='repointed_alias':
   selected=case/'selected.db';selected.symlink_to(db)
  paths={'seforim_db':str(selected),'lexical_db':str(B/'datasets/lexical-v0.4.1/lexical.db'),'index_dir':str(A/'candidate-index')}
  argv=[str(consumer),json.dumps(paths)];stderr=(case/'stderr').open('wb');proc=subprocess.Popen(argv,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=stderr,text=True,bufsize=1)
  frames=[]
  def frame():
   selector=selectors.DefaultSelector();selector.register(proc.stdout,selectors.EVENT_READ)
   try:assert selector.select(30),'native frame deadline'
   finally:selector.close()
   line=proc.stdout.readline();assert line;value=json.loads(line);frames.append(value);write(label+'/FRAMES.json',frames);return value
  def query():
   proc.stdin.write(json.dumps(request,ensure_ascii=False)+'\n');proc.stdin.flush();return frame()
  opened=frame();assert opened.get('ok') is True
  first=query();second=query();assert first==second and len(first.get('hits',[]))==2
  before=stamp(db)
  if label=='same_inode_same_size_restored_mtime':
   atime=db.stat().st_atime_ns;change_title(db);os.utime(db,ns=(atime,before['mtimeNs']))
  else:
   replacement=case/'replacement.db';shutil.copyfile(A/'actual-v42-two-rows.db',replacement);change_title(replacement)
   if label=='atomic_replacement':os.replace(replacement,db)
   else:selected.unlink();selected.symlink_to(replacement)
  after=stamp(selected);result=query();proc.stdin.close();exitcode=proc.wait(timeout=10);stderr.close();proc=None
  rejected=result.get('ok') is False and isinstance(result.get('error'),dict) and 'hits' not in result and 'total_hits' not in result
  check={'name':label,'passed':rejected and exitcode==0,'before':before,'after':after,'initialPositiveRepeatedExactly':first==second,'exit':exitcode,'rejection':result,'argv':argv,'sameSize':before['bytes']==after['bytes'],'sourceFixtureUnchanged':sha(A/'actual-v42-two-rows.db')==json.loads((A/'candidate-index/zayit-index-metadata.json').read_text())['database_sha256']}
  if label=='same_inode_same_size_restored_mtime':check['mutationProvedSameInodeSizeMtimeDifferentChangeTime']=all(before[k]==after[k] for k in ['inode','bytes','mtimeNs']) and before['ctimeNs']!=after['ctimeNs'];check['passed'] &= check['mutationProvedSameInodeSizeMtimeDifferentChangeTime']
  else:check['passed'] &= before['inode']!=after['inode']
  write(label+'/FRAMES.json',frames);cases.append(check)
 write('RESULT.json',{'status':'PASS' if all(c['passed'] for c in cases) else 'FAIL','cases':cases,'passed':sum(c['passed'] for c in cases),'failed':sum(not c['passed'] for c in cases),'seconds':time.monotonic()-start,'scope':'Actual original persistent native engine, three controlled source changes after positive real-row queries. No production DB mutation.'})
 print((O/'RESULT.json').read_text());raise SystemExit(0 if all(c['passed'] for c in cases) else 1)
except Exception as e:
 write('RESULT.json',{'status':'ERROR','error':repr(e),'traceback':traceback.format_exc(),'closedCases':cases,'seconds':time.monotonic()-start});raise
finally:
 if proc is not None and proc.poll() is None:proc.terminate();proc.wait(timeout=10)
