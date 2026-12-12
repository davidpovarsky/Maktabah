#!/usr/bin/env python3
"""Focused native consumer acceptance for the first corrected full schema3 corpus."""
from pathlib import Path
import hashlib,json,os,selectors,shutil,subprocess,time,traceback
B=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
W=B/'search-zayit-publication'
P=B/'native-build/zayit-schema3-v42'
BUILD=B/'native-build/zayit-source-admission/build-01'
O=P/'native-query-01'
DB=B/'datasets/v42-20261206004418/seforim-schema7.db'
LEX=B/'datasets/lexical-v0.4.1/lexical.db'
EXPECTED_DATABASE='a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9'
EXPECTED_SOURCE='37de5a19ca0b036e7fcaf6daf1843f719d71875d'
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for part in iter(lambda:f.read(8388608),b''):h.update(part)
 return h.hexdigest()
def stamp(p):
 s=p.stat();return {'bytes':s.st_size,'device':s.st_dev,'inode':s.st_ino,'mtimeNs':s.st_mtime_ns,'ctimeNs':s.st_ctime_ns}
def write(name,v):(O/name).write_text(json.dumps(v,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
receipt=json.loads((P/'RESULT.json').read_text())
assert receipt['status']=='PASS' and receipt['exit']==0 and receipt['sourceObservationUnchanged']
metadata=receipt['indexMetadata']
assert metadata['schema_version']==3 and metadata['database_sha256']==EXPECTED_DATABASE
assert metadata['source_db_size']==4623663104 and metadata['builder_commit']==EXPECTED_SOURCE
consumer=BUILD/'closed-binaries/current-zayit-ffi-consumer'
assert sha(consumer)=='1d632308e1c6b2a501dec2aacf6d6a931bc04eb839d32412a957f276d5756554'
assert sha(LEX)=='b42e36626802629fed178068e8cf11f0f034d6f24ae3b72ac9999b9311bf299f'
assert stamp(DB)=={'bytes':4623663104,'inode':7181519,'device':2049,'mtimeNs':1796915788962327114,'ctimeNs':1796915818170355049}
O.mkdir(exist_ok=False);(O/'ACTUAL_RUNNER.py').write_bytes(Path(__file__).read_bytes())
start=time.monotonic();proc=None;frames=[];checks=[];before=stamp(DB)
index_before={str(p.relative_to(P/'index')):stamp(p) for p in (P/'index').rglob('*') if p.is_file()}
paths={'seforim_db':str(DB),'lexical_db':str(LEX),'index_dir':str(P/'index')}
argv=['taskset','-c','2',str(consumer),json.dumps(paths)]
write('INPUTS.json',{'head':subprocess.check_output(['git','-C',str(W),'rev-parse','HEAD']).decode().strip(),'runnerSHA256':sha(Path(__file__)),'producerReceipt':{'path':str(P/'RESULT.json'),'sha256':sha(P/'RESULT.json')},'compiledSourceInputSHA256':sha(BUILD/'INPUTS.json'),'consumer':{'path':str(consumer),'sha256':sha(consumer)},'databaseBefore':before,'indexBefore':index_before,'argv':argv,'scope':'Actual corrected original C ABI against complete immutable v42 index and database. Focused changed-normalization/source-mapping, pagination and original filter/phrase controls; prior unrelated suites are not repeated.'})
def check(name,passed,detail=None):
 checks.append({'name':name,'passed':bool(passed),'detail':detail})
def frame(label,request=None,bound=120):
 t=time.monotonic();sel=selectors.DefaultSelector();sel.register(proc.stdout,selectors.EVENT_READ)
 try:assert sel.select(bound),'native response deadline '+label
 finally:sel.close()
 line=proc.stdout.readline();assert line,'native process ended before '+label
 value=json.loads(line);frames.append({'label':label,'request':request,'seconds':time.monotonic()-t,'response':value});write('FRAMES.json',frames);return value
def query(label,text,offset=0,**filters):
 f={'book_id':None,'category_id':None,'book_ids':[],'line_ids':[],'base_book_only':False};f.update(filters)
 request={'query':text,'near':0,'offset':offset,'limit':50,'filters':f}
 proc.stdin.write(json.dumps(request,ensure_ascii=False)+'\n');proc.stdin.flush()
 v=frame(label,request)
 assert isinstance(v.get('hits'),list) and isinstance(v.get('total_hits'),int),label+': '+json.dumps(v)
 return v
try:
 with (O/'stderr.log').open('wb') as err:
  first_start=time.monotonic();proc=subprocess.Popen(argv,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=err,text=True,bufsize=1)
  opened=frame('open');first_open_seconds=time.monotonic()-first_start
  check('actual current schema3 native engine opens',opened.get('ok') is True)
  assert opened.get('ok') is True
  forms=['בראשית','בְּרֵאשִׁית','בְּרֵאשִׁית']
  check('three Unicode requests have distinct UTF8 bytes',len({x.encode() for x in forms})==3)
  pages=[query('plain-offset-'+str(n),'בראשית',n) for n in [0,50,100]]
  variants=[query('pointed',forms[1]),query('presentation',forms[2])]
  check('pointed and presentation forms return the exact canonical first page',all(p==pages[0] for p in variants))
  check('three pages each contain fifty hits',all(len(p['hits'])==50 for p in pages))
  ids=[(h['stable_book_key'],h['line_id']) for p in pages for h in p['hits']]
  check('pagination beyond fifty has 150 distinct stable source IDs',len(ids)==150 and len(set(ids))==150)
  check('all three page totals agree',len({p['total_hits'] for p in pages})==1)
  check('existing canonical coverage is retained',pages[0]['total_hits']>=112988,pages[0]['total_hits'])
  witness=[query('real-presentation-source-'+str(n),text,line_ids=[7705839]) for n,text in enumerate(forms)]
  check('all three forms retrieve the actual presentation-form source row',all(len(p['hits'])==1 and p['hits'][0]['line_id']==7705839 and p['hits'][0]['book_id']==3021 for p in witness))
  check('real presentation source frames are identical',witness[0]==witness[1]==witness[2])
  book=query('canonical-book-filter','בראשית',book_id=1)
  check('original book filter retains exact canonical book ID',len(book['hits'])>0 and all(h['book_id']==1 for h in book['hits']))
  base=query('base-book-filter','משה',base_book_only=True)
  check('original base-book filter is applied',len(base['hits'])>0 and all(h['is_base_book'] for h in base['hits']))
  phrase=query('original-quoted-phrase','"בראשית ברא"')
  check('original quoted phrase returns source hits',len(phrase['hits'])>0)
  all_hits=[h for item in frames for h in item['response'].get('hits',[])]
  check('all retained source locators are complete',all(h['book_id']>0 and h['line_id']>0 and h['line_index']>=0 and h['stable_book_key'] and h['book_title'] for h in all_hits))
  proc.stdin.write('@close\n');proc.stdin.flush();closed=frame('close')
  check('original handle closes normally',closed=={'control':'closed'})
  warm_start=time.monotonic();proc.stdin.write('@reopen\n');proc.stdin.flush();reopened=frame('reopen');warm_open_seconds=time.monotonic()-warm_start
  check('verified unchanged source reopens',reopened.get('ok') is True)
  check('cache reopen preserves exact first-page data',query('after-cache-reopen','בראשית')==pages[0])
  proc.stdin.close();code=proc.wait(timeout=15);proc=None
  check('native process closes normally',code==0)
 check('full source file observation remains unchanged',stamp(DB)==before)
 index_after={str(p.relative_to(P/'index')):stamp(p) for p in (P/'index').rglob('*') if p.is_file()}
 check('closed index file observations remain unchanged',index_before==index_after)
 result={'status':'PASS' if all(c['passed'] for c in checks) else 'FAIL','passed':sum(c['passed'] for c in checks),'failed':sum(not c['passed'] for c in checks),'checks':checks,'seconds':time.monotonic()-start,'firstProcessOpenSeconds':first_open_seconds,'sameProcessCacheReopenSeconds':warm_open_seconds,'framesSHA256':sha(O/'FRAMES.json'),'inputsSHA256':sha(O/'INPUTS.json'),'indexAfter':index_after,'sourceAfter':stamp(DB),'scope':'Full current original Zayit native engine and real immutable v42 corpus. No Apple framework/app/device/UI acceptance or occurrence-position count claim.'}
 write('RESULT.json',result);print(json.dumps({k:v for k,v in result.items() if k!='indexAfter'},ensure_ascii=False));raise SystemExit(0 if result['status']=='PASS' else 1)
except Exception as e:
 write('RESULT.json',{'status':'ERROR','error':repr(e),'traceback':traceback.format_exc(),'checks':checks,'seconds':time.monotonic()-start});raise
finally:
 if proc is not None and proc.poll() is None:proc.terminate();proc.wait(timeout=15)
