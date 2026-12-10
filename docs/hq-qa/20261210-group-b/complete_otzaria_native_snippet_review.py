#!/usr/bin/env python3
"""Complete snippet presentation review from retained QA source witnesses only.
No SQL, decoder, compiler, native engine, or original tests are executed.
"""
import pathlib,json,hashlib,html,datetime,subprocess
BASE=pathlib.Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
QA=BASE/'qa/docs/hq-qa/20261210-group-b'
W=BASE/'qa-otzaria-native-query-20261210-03'
P=QA/'OTZARIA-V42-NATIVE-QUERY-INDEPENDENT-REVIEW.json'
def sha(b):return hashlib.sha256(b).hexdigest()
def fd(p):
 b=p.read_bytes();return {'bytes':len(b),'sha256':sha(b)}
initial=P.read_bytes()
assert sha(initial)=='66d0fdd88901657169352bf237ce1f271e656607bb32ddde295b89d595b6044f'
(W/'INITIAL-REVIEW.json').write_bytes(initial)
report=json.loads(initial)
source=json.loads((W/'SOURCE-WITNESSES.json').read_text())
source={(r['bookId'],r['lineIndex']):r for r in source}
native=BASE/'native-build/otzaria-v42/native-query-01'
frames=json.loads((native/'FRAMES.json').read_text())
assert sha((native/'FRAMES.json').read_bytes())=='61eee5aea4da63593bac223191adcebe33f5948cb516cf316c7a67189d18eefd'
observed=[];decoded_count=0
for row in report['hitJoins']:
 hits=frames[row['label']]['value']['results']
 h=next(h for h in hits if h['id']==row['id'])
 plain=h['text'].replace('<font color=red>','').replace('</font>','')
 decoded=html.unescape(plain)
 original=source[(row['bookId'],row['lineIndex'])]['normalizedText']
 assert decoded in original,(row['label'],row['id'])
 changed=decoded!=plain
 decoded_count+=changed
 row['snippetRequiresHTMLEntityDecode']=changed
 row['decodedVisibleSnippet']={'bytes':len(decoded.encode()),'sha256':sha(decoded.encode())}
 row['decodedVisibleSnippetIsExactSourceSubstring']=True
 observed.append({'label':row['label'],'id':row['id'],'sourceLineId':row['lineId'],'singleEntityDecode':changed,'sourceCharacterOffset':original.find(decoded),'snippetCharacterCount':len(decoded)})
assert len(observed)==350 and decoded_count==53
assert not report['metadataErrors']and report['advancedAdjacent']['failureCount']==0
report['initialReviewPreserved']={'path':str(W/'INITIAL-REVIEW.json'),**fd(W/'INITIAL-REVIEW.json'),
 'finding':'53 raw snippets contain the original HTML escaping of punctuation; unescaping exactly once resolves all against the same already decoded source witness. No product defect or source re-read.'}
report['snippetChecks']={'exactSourceSubstringWithoutEntityDecode':297,'exactSourceSubstringAfterSingleNativeHTMLEntityDecode':350,
 'entityDecodeRequiredInstances':53,'unresolved':0,
 'sourceContract':'Original d5 search_engine.rs builds fragments with Snippet::to_html or phrase_filtered_snippet_html; the latter calls htmlescape::encode_minimal for every plain/highlight span. Generated font tags are removed first, then one HTML entity decode restores visible text.',
 'boundaries':'Substring is the actual native snippet fragment, not whole-line equality or a rendered Apple view.',
 'observations':observed}
report['status']='PASS_INDEPENDENT_RETAINED_HIT_SOURCE_JOIN'
report['presentationReviewAtUTC']=datetime.datetime.now(datetime.timezone.utc).isoformat()
report['scope']['sourceSQLOrDecoderReexecutedForPresentationReview']=False
report['scope']['samePreviouslyFrozenSourceWitnessesUsed']=True
P.write_text(json.dumps(report,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
(QA/'complete_otzaria_native_snippet_review.py').write_text(pathlib.Path(__file__).read_text())
(W/'PRESENTATION-RESULT.json').write_text(json.dumps({'status':'PASS','report':fd(P),'sourceWitnesses':fd(W/'SOURCE-WITNESSES.json'),'decodedSnippetInstances':350,'initialEscapingFindings':53,'newSQLReads':0,'newNativeExecutions':0},indent=2)+'\n')
print(json.dumps({'status':report['status'],'report':str(P),**fd(P),'metadataInstances':350,'uniqueSourceLines':245,'advancedAdjacentWitnesses':50,'visibleSnippets':350,'sourceRowsReadInOriginalWitness':57010,'newNativeExecutions':0},ensure_ascii=False))
