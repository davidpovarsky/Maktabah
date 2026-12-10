#!/usr/bin/env python3
"""Independent read-only joins for already-executed original full-v42 native queries.
Does not execute an engine, build, native control, or full occurrence oracle.
"""
import ast,ctypes,datetime,hashlib,json,os,pathlib,re,sqlite3,subprocess,time,traceback
from collections import Counter
BASE=pathlib.Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
QA=BASE/'qa/docs/hq-qa/20261210-group-b'
RAW=BASE/'native-build/otzaria-v42/native-query-01'
OUT=BASE/'qa-otzaria-native-query-20261210-03'
DB=BASE/'datasets/v42-20261206004418/seforim-schema7.db'
LIB=pathlib.Path('/usr/lib/x86_64-linux-gnu/libzstd.so.1')
REPO=BASE/'Maktabah-current.git'
UPSTREAM=BASE/'search-actions/Vendor/OtzariaSearchEngine/Checkout/otzaria_search_engine'
REF='64b292d674a3ab1e12d576756fa429897a77d333'
UP='d5d59d1269bdf87fb0a6901cf31941726a0c699b'
DB_SHA='a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9'
def sha(b):return hashlib.sha256(b).hexdigest()
def desc(b):return {'bytes':len(b),'sha256':sha(b)}
def fd(p):return desc(pathlib.Path(p).read_bytes())
def raw(p):return subprocess.check_output(['git','--git-dir',str(REPO),'show',REF+':'+p])
def upstream(p):return subprocess.check_output(['git','-C',str(UPSTREAM),'show',UP+':'+p])
def write(p,v):p.write_text(json.dumps(v,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
def observation(p):
 s=p.stat()
 return {'device':s.st_dev,'inode':s.st_ino,'bytes':s.st_size,'mtimeNs':s.st_mtime_ns,'ctimeNs':s.st_ctime_ns}
start=time.monotonic()
if hasattr(os,'sched_getaffinity'):
 cpus=os.sched_getaffinity(0)
 os.sched_setaffinity(0,{min(cpus)})
OUT.mkdir(exist_ok=False)
(QA/'review_otzaria_native_query.py').write_text(pathlib.Path(__file__).read_text())
try:
 assert fd(RAW/'RESULT.json')['sha256']=='a40542ec6fee05d75ecaa5b098167d14be518b0252d73498126a45efc557c40a'
 result=json.loads((RAW/'RESULT.json').read_text());inputs=json.loads((RAW/'INPUTS.json').read_text())
 frames=json.loads((RAW/'FRAMES.json').read_text());requests=json.loads((RAW/'REQUESTS.json').read_text())
 assert result['passed']==16 and result['failed']==0 and all(c['passed']for c in result['checks'])
 assert fd(RAW/'FRAMES.json')['sha256']==result['framesSha256']=='61eee5aea4da63593bac223191adcebe33f5948cb516cf316c7a67189d18eefd'
 assert fd(RAW/'INPUTS.json')['sha256']==result['inputSha256']
 assert fd(RAW/'REQUESTS.json')['sha256']==result['requestsSha256']
 parsed={}
 for line in (RAW/'native.stdout').read_text().splitlines():
  if line.startswith('OTZARIA_QUAL\t'):
   _,name,payload=line.split('\t',2);assert name not in parsed;parsed[name]=json.loads(payload)
 assert parsed==frames
 tsv=[]
 for line in (RAW/'commands.tsv').read_text().splitlines():
  label,operation,request=line.split('\t',2);tsv.append({'label':label,'operation':operation,'request':json.loads(request)})
 assert tsv==requests
 source_inputs={}
 for row in inputs['sources']:
  original=raw(row['path']);copied=(RAW/row['copy']).read_bytes()
  assert original==copied and desc(original)=={'bytes':row['bytes'],'sha256':row['sha256']}
  source_inputs[row['path']]=desc(original)
 runner=raw('Tests/HQ/search/run_current_otzaria_native_queries.py')
 assert sha(runner)==inputs['runnerSha256']
 source_inputs['Tests/HQ/search/run_current_otzaria_native_queries.py']=desc(runner)
 assert sha(pathlib.Path(inputs['library']['path']).read_bytes())==inputs['library']['sha256']=='ef980028056fb9f8afef6f52b9909a1027d191f5cbf61a45537ee6c4cadf6979'
 assert fd(RAW/'original-native-consumer')['sha256']==inputs['binary']['sha256']
 assert inputs['head']==REF and result['commands'][0]['exit']==result['commands'][1]['exit']==0
 assert all((RAW/p).stat().st_size==0 for p in ['compile.stdout','compile.stderr','native.stderr'])
 assert inputs['indexBefore']==json.loads((RAW/'INDEX-AFTER.json').read_text())
 hits=[{'label':label,'hit':hit}for label,frame in frames.items()
       if isinstance(frame,dict)and isinstance(frame.get('value'),dict)and'results'in frame['value']
       for hit in frame['value']['results']]
 assert len(hits)==350
 wanted={}
 for row in hits:
  h=row['hit'];assert re.fullmatch(r'otzaria-book:\d+',h['filePath'])
  key=(int(h['filePath'].split(':')[1]),h['segment'])
  wanted.setdefault(key,[]).append(row)
 assert len(wanted)==245
 limits={}
 for book,line in wanted:limits[book]=max(limits.get(book,-1),line)
 assert len(limits)==64 and sum(v+1 for v in limits.values())==57010
 query_source=upstream('rust/src/hebrew_query.rs').decode()
 search_source=upstream('rust/src/api/search_engine.rs')
 source_inputs['upstream:'+UP+':rust/src/hebrew_query.rs']=desc(query_source.encode())
 source_inputs['upstream:'+UP+':rust/src/api/search_engine.rs']=desc(search_source)
 source_inputs['upstream:'+UP+':rust/src/hebrew_tokenizer.rs']=desc(upstream('rust/src/hebrew_tokenizer.rs'))
 for p in ['Source/Otzaria/Search/OtzariaSearchIndexer.swift','Source/Otzaria/Data/OtzariaBookSchemaCompatibility.swift']:
  source_inputs[p]=desc(raw(p))
 # These independent text witnesses map only the audited original normalization rules.
 fblock=query_source.split('pub(crate) fn fold_presentation_form(c: char)')[1].split('\n}')[0]
 foldmap={}
 for key,val in re.findall(r"'\\u\{([0-9A-Fa-f]+)\}'\s*=>\s*\"([^\"]*)\"",fblock):
  foldmap[chr(int(key,16))]=re.sub(r'\\u\{([0-9A-Fa-f]+)\}',lambda m:chr(int(m.group(1),16)),val)
 assert set(map(ord,foldmap))==set(range(0xfb1d,0xfb50))-{0xfb29,0xfb37,0xfb3d,0xfb3f,0xfb42,0xfb45} and foldmap['\ufb31']=='בּ'
 bblock=query_source.split('pub(crate) const BREAKING_TAG_NAMES: &[&str] = &[')[1].split('];')[0]
 breaking=set(re.findall(r'"([a-z0-9]+)"',bblock));assert {'h1','h2','br','p'}<=breaking
 white=re.compile('[\u0009-\u000d\u0020\u0085\u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]+')
 def collapse(t):return ' '.join(v for v in white.split(t)if v)
 def strip_html(t):
  for e in ['&nbsp;','&thinsp;','&ensp;','&emsp;']:t=t.replace(e,' ')
  out=[];i=0
  while i<len(t):
   if t[i]=='<':
    j=t.find('>',i+1)
    if j>=0:
     m=re.match(r'/?([A-Za-z0-9]+)',t[i+1:j])
     if m and m.group(1).lower()in breaking:out.append(' ')
     i=j+1;continue
   if t[i]=='&':
    j=t.find(';',i+1)
    if j>i+1:i=j+1;continue
   out.append(t[i]);i+=1
  return ''.join(out)
 def attached(c):return 0x591<=ord(c)<=0x5c7 and c not in '\u05be\u05c0\u05c3\u05c6'
 def normalize(t):
  folded=''.join(foldmap.get(c,c)for c in strip_html(t))
  return collapse(''.join(c for c in folded if not attached(c)))
 before=observation(DB);assert before['bytes']==4623663104
 sidecars_before={suffix:pathlib.Path(str(DB)+suffix).exists()for suffix in ['-wal','-shm','-journal']}
 c=sqlite3.connect('file:'+str(DB)+'?mode=ro&immutable=1',uri=True)
 c.set_progress_handler(lambda:int(time.monotonic()-start>180),10000)
 assert 'fileType'not in [r[1]for r in c.execute('PRAGMA table_info(book)')]
 catalog=c.execute('SELECT id,title,categoryId,orderIndex FROM book ORDER BY COALESCE(categoryId,0),COALESCE(orderIndex,id),title,id').fetchall()
 assert len(catalog)==8300
 books={r[0]:{'title':r[1],'categoryId':r[2],'orderIndex':r[3],'catalogueOrdinal':i}for i,r in enumerate(catalog)}
 indexed=frames['indexed_file_paths']['value']
 assert isinstance(indexed,list)and set(indexed)=={'otzaria-book:'+str(r[0])for r in catalog}
 decoder_path=QA/'review_v42_study_observation.py';decoder_source=decoder_path.read_text()
 node=next(n for n in ast.parse(decoder_source).body if isinstance(n,ast.ClassDef)and n.name=='RawDictionaryDecoder')
 decoder_class=ast.get_source_segment(decoder_source,node)
 ns={'ctypes':ctypes,'LIB':LIB,'Counter':Counter,'sha':sha}
 exec(compile(decoder_class,str(decoder_path),'exec'),ns)
 dictionaries=c.execute('SELECT dict FROM zstd_dict ORDER BY id').fetchall()
 dictionary_hashes={r[0]:sha(r[0])for r in dictionaries}
 ns['sha']=lambda payload:dictionary_hashes[payload]if payload in dictionary_hashes else sha(payload)
 decoder=ns['RawDictionaryDecoder']([r[0]for r in dictionaries])
 witnesses={};prefixes=[];errors=[]
 for book,maximum in sorted(limits.items()):
  trail=[];reference='';seen=0;headings=0;chain=hashlib.sha256()
  for line_id,line_index,he_ref,content in c.execute('SELECT l.id,l.lineIndex,l.heRef,lc.content FROM line l JOIN line_content lc ON lc.id=l.id WHERE l.bookId=? AND l.lineIndex<=? ORDER BY l.lineIndex',(book,maximum)):
   assert line_index==seen,('line ordinal gap',book,line_index,seen)
   text,storage=decoder.text(content);assert '\n'not in text,('embedded newline',book,line_id)
   if text.startswith('<h'):
    if len(text)>=4:
     for idx,old in enumerate(trail):
      if len(old)>=4 and old[:4]==text[:4]:trail=trail[:idx];break
    trail.append(text);reference=', '.join(collapse(strip_html(t))for t in trail);headings+=1
   chain.update(json.dumps([line_id,line_index,sha(content if isinstance(content,bytes)else(content or'').encode()),sha(text.encode())],separators=(',',':')).encode()+b'\n')
   if (book,line_index)in wanted:
    normalized=normalize(text)
    w={'bookId':book,'lineId':line_id,'lineIndex':line_index,'heRef':he_ref,'title':books[book]['title'],
       'catalogueOrdinal':books[book]['catalogueOrdinal'],'nativeReference':reference,
       'rawText':text,'normalizedText':normalized,'sourceUTF8':desc(text.encode()),'storage':storage}
    witnesses[(book,line_index)]=w
    expected_id=((books[book]['catalogueOrdinal']+1)<<32)+line_index+1
    for row in wanted[(book,line_index)]:
     h=row['hit']
     checks={'id':h['id']==expected_id,'title':h['title']==books[book]['title'],'reference':h['reference']==reference,
             'segment':h['segment']==line_index,'filePath':h['filePath']=='otzaria-book:'+str(book),
             'isPdf':h['isPdf'] is False,'unmerged':h['merged']==[]and h['mergedCount']==1}
     for name,ok in checks.items():
      if not ok:errors.append({'label':row['label'],'bookId':book,'lineIndex':line_index,'field':name,'observed':h.get(name),'expectedReference':reference})
   seen+=1
  assert seen==maximum+1
  prefixes.append({'bookId':book,'throughLineIndex':maximum,'actualRowsDecoded':seen,'headingRows':headings,'rowIdContentTextDigest':chain.hexdigest()})
  write(OUT/'SOURCE-WITNESSES.json',[witnesses[k]for k in sorted(witnesses)])
  write(OUT/'PREFIX-OBSERVATIONS.json',prefixes)
  write(OUT/'PROGRESS.json',{'completedBooks':len(prefixes),'decodedRows':sum(p['actualRowsDecoded']for p in prefixes),'sourceHitLines':len(witnesses),'durationSeconds':time.monotonic()-start})
 decoder_records=decoder.records
 decoder_counts=dict(decoder.counts);decoder.close();c.close()
 assert len(witnesses)==245
 after=observation(DB);assert before==after
 sidecars_after={suffix:pathlib.Path(str(DB)+suffix).exists()for suffix in sidecars_before}
 assert sidecars_before==sidecars_after
 source_records=[witnesses[k]for k in sorted(witnesses)]
 write(OUT/'SOURCE-WITNESSES.json',source_records)
 write(OUT/'PREFIX-OBSERVATIONS.json',prefixes)
 hit_joins=[];semantic=[];snippet_issues=[]
 for row in hits:
  h=row['hit'];book=int(h['filePath'].split(':')[1]);w=witnesses[(book,h['segment'])]
  plain=h['text'].replace('<font color=red>','').replace('</font>','')
  exact_substring=plain in w['normalizedText']
  if not exact_substring:snippet_issues.append({'label':row['label'],'bookId':book,'lineIndex':h['segment'],'snippet':plain,'sourceNormalizedText':w['normalizedText']})
  hit_joins.append({'label':row['label'],'id':h['id'],'bookId':book,'lineId':w['lineId'],'lineIndex':h['segment'],
                   'catalogueOrdinal':w['catalogueOrdinal'],'title':w['title'],'reference':h['reference'],
                   'sourceUTF8':w['sourceUTF8'],'snippetWithoutGeneratedTags':desc(plain.encode()),
                   'snippetIsExactSourceSubstring':exact_substring})
  if row['label']=='torah-search':assert book in [1,2,3,4,5]
  if row['label']=='advanced-adjacent':
   # Direct ordered word-boundary witness on the normalized actual source, not a replacement search engine.
   comparable=''.join(c for c in w['normalizedText'] if not (0x300<=ord(c)<=0x36f))
   matches=[{'start':m.start(),'end':m.end(),'matchedText':m.group()}for m in re.finditer(r'(?<!\w)בראשית[^\w]+ברא(?!\w)',comparable)]
   semantic.append({'id':h['id'],'bookId':book,'lineId':w['lineId'],'lineIndex':h['segment'],
                    'sourceUTF8':w['sourceUTF8'],'normalizedSource':desc(w['normalizedText'].encode()),'orderedAdjacentWordWitnesses':matches})
 assert len(semantic)==50
 semantic_failures=[x for x in semantic if not x['orderedAdjacentWordWitnesses']]
 assert frames['page-0']['value']==frames['nikkud']['value']==frames['presentation']['value']
 page_ids=[h['id']for label in ['page-0','page-50','page-100']for h in frames[label]['value']['results']]
 assert len(page_ids)==len(set(page_ids))==150
 for label in ['page-0','page-50','page-100','nikkud','presentation']:
  assert frames[label]['value']['totalCount']==109501 and frames[label]['value']['truncated'] is False
 assert frames['torah-search']['value']['totalCount']==569
 report={'schema':'otzaria.qa.original-full-v42-native-hit-join/1','reviewedAtUTC':datetime.datetime.now(datetime.timezone.utc).isoformat(),
  'status':'PASS_INDEPENDENT_RETAINED_HIT_SOURCE_JOIN'if not errors and not semantic_failures and not snippet_issues else'REVIEW_FINDINGS',
  'originalSource':REF,'originalUpstream':UP,'originalJob':'job_991a32e66bf1',
  'originalRun':{'result':fd(RAW/'RESULT.json'),'input':fd(RAW/'INPUTS.json'),'frames':fd(RAW/'FRAMES.json'),
                 'requests':fd(RAW/'REQUESTS.json'),'stdout':fd(RAW/'native.stdout'),'originalChecks':16,
                 'durationSeconds':result['durationSeconds'],'nativeDurationSeconds':result['commands'][1]['seconds'],
                 'compilerOriginalVersion':inputs['compiler'],'compilerPreexecutionBinaryHash':'NOT_RETAINED_IN_ORIGINAL_QUERY_INPUTS',
                 'nativeBinary':fd(RAW/'original-native-consumer'),'libraryOriginalSHA256':inputs['library']['sha256'],
                 'rawStdoutFramesReparsedExactly':True,'sourceCopiesAndRunnerJoinedToImmutableGit':True},
  'reviewerSetupFailuresPreserved':[{'path':str(BASE/d/'ERROR.json'),**fd(BASE/d/'ERROR.json')}for d in ['qa-otzaria-native-query-20261210','qa-otzaria-native-query-20261210-02']],
  'reviewerReadBudget':'180 seconds, one CPU, exactly 57,010 indexed-prefix rows; first attempt stopped at own55s deadline, no product runtime repeated; completed per-book witnesses now checkpointed.',
  'sourceInputs':source_inputs,'rawCurrentInventory':{p.name:fd(p)for p in sorted(RAW.iterdir())if p.is_file()},
  'database':{'path':str(DB),'retainedOriginalFullSHA256':DB_SHA,'fullHashRepeated':False,'before':before,'after':after,
              'sidecarsBefore':sidecars_before,'sidecarsAfter':sidecars_after,'sql':'mode=ro&immutable=1',
              'catalogueBookCount':8300,'allIndexedFilePathsEqualRealCatalogueBookSet':True,'targetBookCount':64,
              'prefixRowsDecoded':57010,'sourceLinesWithRetainedHits':245,'decoderCounts':decoder_counts},
  'decoder':{'script':fd(decoder_path),'classSHA256':sha(decoder_class.encode()),'libZstd':fd(LIB),'dictionaryRecords':decoder_records,'memoization':'Unchanged decoder class; SHA256 of the same immutable dictionary bytes memoized after first hash to avoid repeated hashing per row.'},
  'sourceWitnessesPrivate':{'path':str(OUT/'SOURCE-WITNESSES.json'),**fd(OUT/'SOURCE-WITNESSES.json')},
  'prefixObservations':prefixes,'hitInstanceCount':350,'hitJoins':hit_joins,'metadataErrors':errors,
  'referenceContract':'Actual heading state from every original raw prefix line, preserving first-four-character heading replacement and original strip/collapse rules. It is not incorrectly equated to the finer canonical line.heRef.',
  'idContract':'((actual catalogue ordinal + 1) << 32) + source line ordinal + 1. Actual lineIndex contiguity and absence of embedded newline verified in the 57,010 relevant source rows.',
  'pagination':{'offsets':[0,50,100],'hitsPerPage':50,'uniqueNativeIDs':150,'stableTotal':109501},
  'unicode':{'queryUTF8':{r['label']:r['request']['query'].encode().hex()for r in requests if r['label']in ['page-0','nikkud','presentation']},
             'fullReturnedPageAndTotalExactlyEqual':True,'scope':'These three actual native requests on the retained original full index; not universal Unicode coverage.'},
  'advancedAdjacent':{'query':'בראשית ברא','nativeMode':'advanced','nativeScope':'wordDistance','distance':0,
                      'actualSourceWitnesses':semantic,'failureCount':len(semantic_failures),'all3718ResultSemanticsEnumerated':False},
  'snippetChecks':{'exactNormalizedSourceSubstring':350-len(snippet_issues),'unresolved':len(snippet_issues)},
  'occurrenceCountBoundary':'Three values in raw native frames are observations; independent full-corpus and Torah count join belongs to Search owner and is not repeated here.',
  'scope':{'newEngineRuns':0,'newNativeTests':0,'newBuilds':0,'newIndexes':0,'fullOccurrenceScans':0,
           'independentBoundedSourceRead':True,'AppleOrUIAcceptance':False,'physicalAcceptance':False},
  'durationSeconds':time.monotonic()-start}
 write(OUT/'SNIPPET-ISSUES.json',snippet_issues)
 write(QA/'OTZARIA-V42-NATIVE-QUERY-INDEPENDENT-REVIEW.json',report)
 write(OUT/'RESULT.json',{'status':report['status'],'report':fd(QA/'OTZARIA-V42-NATIVE-QUERY-INDEPENDENT-REVIEW.json'),'metadataErrors':len(errors),'semanticFailures':len(semantic_failures),'snippetIssues':len(snippet_issues),'durationSeconds':report['durationSeconds']})
 print(json.dumps({'status':report['status'],'report':str(QA/'OTZARIA-V42-NATIVE-QUERY-INDEPENDENT-REVIEW.json'),**fd(QA/'OTZARIA-V42-NATIVE-QUERY-INDEPENDENT-REVIEW.json'),'metadataErrors':len(errors),'semanticFailures':len(semantic_failures),'snippetIssues':len(snippet_issues),'prefixRows':57010,'uniqueLines':245,'hitInstances':350,'durationSeconds':report['durationSeconds']},ensure_ascii=False))
except BaseException as e:
 write(OUT/'ERROR.json',{'status':'QA_WITNESS_ERROR','error':repr(e),'traceback':traceback.format_exc(),'durationSeconds':time.monotonic()-start})
 raise
