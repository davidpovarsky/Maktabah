from pathlib import Path
import importlib.util,json,sqlite3,time,hashlib,tarfile,datetime,sys
sys.dont_write_bytecode=True
root=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a/reader')
out=root/'docs/hq-integration/20261210-study-v42/independent-sql01'
out.mkdir(parents=True,exist_ok=False)
db=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a/datasets/v42-20261206004418/seforim-schema7.db')
helper=root/'Scripts/CI/reader-v40-natural-inspector-catalog.py'
spec=importlib.util.spec_from_file_location('original_query',helper);h=importlib.util.module_from_spec(spec);spec.loader.exec_module(h)
def sha(data):return hashlib.sha256(data).hexdigest()
def ident(p):
 s=p.stat();return {'bytes':s.st_size,'inode':s.st_ino,'device':s.st_dev,'mtimeNs':s.st_mtime_ns,'ctimeNs':s.st_ctime_ns}
def write(name,value):
 with (out/name).open('x') as f:json.dump(value,f,ensure_ascii=False,indent=2)
before=ident(db);record={'status':'RUNNING','database':str(db),'databaseSHA256':'a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9','before':before,'originalHelperSHA256':sha(helper.read_bytes()),'scope':'read-only independent SQL; no Swift, app or device acceptance','started':datetime.datetime.now(datetime.timezone.utc).isoformat(),'targets':[]}
try:
 with tarfile.open(root/'Tests/HQ/study-layout/full-v40-preparation/full-v40-pinned-review.tar.gz','r:gz') as t:old=json.load(t.extractfile('complete-pinned-workloads.json'))
 c=sqlite3.connect(db.as_uri()+'?mode=ro&immutable=1',uri=True);c.execute('PRAGMA query_only=ON');c.execute('PRAGMA cache_size=-8192')
 for target in old['targets']:
  deadline=time.monotonic()+120;c.set_progress_handler(lambda:int(time.monotonic()>=deadline),10000)
  book=target['bookID'];toc=int(target['unitID'].split(':')[1]);start=time.monotonic()
  row=c.execute('SELECT te.bookId,tt.text,te.level,l.lineIndex FROM tocEntry te JOIN tocText tt ON tt.id=te.textId JOIN line l ON l.id=te.lineId WHERE te.id=?',(toc,)).fetchone()
  assert row and row[0]==book and row[1]==target['rawUnitTitle'] and row[2]==1
  title=c.execute('SELECT title FROM book WHERE id=?',(book,)).fetchone()[0];assert title==target['bookTitle']
  end=c.execute('SELECT MIN(l.lineIndex) FROM tocEntry te JOIN line l ON l.id=te.lineId WHERE te.bookId=? AND te.level<=? AND l.lineIndex>?',(book,row[2],row[3])).fetchone()[0]
  indices=[r[0] for r in c.execute('SELECT lineIndex FROM line WHERE bookId=? AND lineIndex>=? AND (? IS NULL OR lineIndex<?) ORDER BY lineIndex',(book,row[3],end,end))]
  assert indices==target['sourceLineIndices'],'The original complete natural chapter changed; review independently before changing expectations'
  query=h.query_for_indices(len(indices))
  rows=c.execute(query,[book]+indices+[book]*4).fetchall()
  members=sorted(set(tuple(r[:3]) for r in rows));assert len(members)>=target['requestedCount']
  anchors=dict(c.execute('SELECT id,lineIndex FROM line WHERE bookId=? AND lineIndex IN ('+','.join('?' for _ in indices)+')',[book]+indices))
  assert all(r[3] in anchors for r in rows)
  entry={'bookID':book,'bookTitle':title,'unitID':target['unitID'],'rawUnitTitle':row[1],'mode':'chapter','sourceLineIndices':indices,'requestedCount':target['requestedCount'],'completeRelationshipCount':len(members),'completeMembership':members,'anchoredRows':sorted(set((r[0],r[1],r[2],anchors[r[3]]) for r in rows)),'query':query,'querySHA256':sha(query.encode()),'seconds':time.monotonic()-start,'priorV40CompleteRelationshipCount':target['completeRelationshipCount']}
  record['targets'].append(entry)
 c.close();record['after']=ident(db);assert record['after']==before
 record['status']='PASS_INDEPENDENT_CURRENT_V42_SQL_NATURAL_UNITS'
except Exception as e:
 record['status']='FAIL';record['error']={'type':type(e).__name__,'message':str(e)}
finally:
 record['finished']=datetime.datetime.now(datetime.timezone.utc).isoformat();write('RESULT.json',record)
print(json.dumps({'status':record['status'],'error':record.get('error'),'targets':[{k:v for k,v in t.items() if k in ['bookID','bookTitle','unitID','requestedCount','completeRelationshipCount','seconds']} for t in record['targets']],'result':str(out/'RESULT.json')},ensure_ascii=False))
raise SystemExit(0 if record['status'].startswith('PASS') else 1)
