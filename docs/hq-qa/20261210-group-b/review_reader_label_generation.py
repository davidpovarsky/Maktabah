#!/usr/bin/env python3
"""Read closed original label evidence; never compile or execute product controls."""
from pathlib import Path
import ast,datetime,hashlib,json,subprocess,tarfile
B=Path('/mnt/development/projects/otz-core-reader-study-04cf8e1a')
Q=B/'qa/docs/hq-qa/20261210-group-b'
P=B/'closed-evidence/reader-label-generation-325147d8-20261210.tar.gz'
G=['git','--git-dir',str(B/'Maktabah-current.git')]
def sha(raw):return hashlib.sha256(raw).hexdigest()
def obj(ref,path):return subprocess.check_output(G+['show',ref+':'+path])
source='Source/ChavrusaText/Navigation/ReaderNavigationDisplayPolicy.swift'
assert P.stat().st_size==636609 and sha(P.read_bytes())=='a8229ee1d1774aa3d56e36ab8218c25d4379b58b85301aa1126a6ebddb22cefe'
with tarfile.open(P) as t:
 members=t.getmembers()
 assert len(members)==99 and all(m.isfile() for m in members)
 assert len({m.name for m in members})==99
 assert all(not Path(m.name).is_absolute() and '..' not in Path(m.name).parts for m in members)
 raw={m.name:t.extractfile(m).read() for m in members}
def get(n):return json.loads(raw[n])
def rec(n):return {'member':n,'bytes':len(raw[n]),'sha256':sha(raw[n])}
inv=get('INVENTORY.json')
assert sha(raw['INVENTORY.json'])=='11eef80893a19c64c0c88daba435331230c6da678d22d048934ace605f28e587'
assert len(inv['files'])==98
assert {r['path'] for r in inv['files']}==set(raw)-{'INVENTORY.json'}
for row in inv['files']:
 assert len(raw[row['path']])==row['bytes'] and sha(raw[row['path']])==row['sha256']
report={'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'method':'Independent in-memory archive SHA/member checks, raw output parsing, original Git joins and probe inverse; no product compile/runtime replay.','archive':{'path':str(P),'bytes':P.stat().st_size,'sha256':sha(P.read_bytes()),'payloadCount':98,'inventory':rec('INVENTORY.json'),'allPayloadHashesSizesVerified':True,'excludedDerivedOnly':inv['excludedDerivedOnly']},'runs':[]}
runs={}
for name in ['baseline01','baseline02','candidate01','baseline03','candidate02']:
 inputs=get(name+'/INPUTS.json');result=get(name+'/RESULT.json');wrap=get(name+'-wrapper/RESULT.json');runtime=get(name+'/runtime.stdout');commands=get(name+'/COMMANDS.json')
 ref=wrap['sourceHead'];sourceRoot='source-'+ref[:8]+'/'
 assert result['report']==runtime
 assert result['commands']==commands
 assert sha(raw[name+'/RESULT.json'])==wrap['resultSHA256']==inv['outcomes'][name]['sha256']
 assert result['sourceSHA256']==inputs['sourceSHA256']==sha(obj(ref,source))==sha(raw[sourceRoot+source])
 assert runtime['setupErrors']==[]
 assert all(r['passed']==(r['actual']==r['expected']) for r in runtime['checks'])
 assert sum(r['passed'] for r in runtime['checks'])==runtime['pass']==wrap['pass']
 assert sum(not r['passed'] for r in runtime['checks'])==runtime['fail']==wrap['fail']
 assert len({r['name'] for r in runtime['checks']})==len(runtime['checks'])
 assert runtime['originalHost']==runtime['finalHost']
 assert len(commands)==2 and commands[0]['returncode']==0
 assert commands[1]['returncode']==result['exit']==wrap['exit']
 assert commands[1]['returncode']==(0 if runtime['fail']==0 else 1)
 assert all(row['remainingOwnProcessGroup']==[] for row in commands)
 assert all(raw[name+'/'+v]==b'' for v in ['compile.stdout','compile.stderr','runtime.stderr'])
 assert sha(raw[name+'/LabelControls'])==result['binarySHA256']
 sourceJoins=[]
 for path,expected in wrap['sourceHashes'].items():
  assert sha(obj(ref,path))==expected==sha(raw[sourceRoot+path])
  sourceJoins.append({'path':path,'sha256':expected,'closedSourceAndGitEqual':True})
 for file,row in inputs['inputs'].items():
  assert len(raw[name+'/'+file])==row['bytes'] and sha(raw[name+'/'+file])==row['sha256']
 for file in ['LabelPorts.swift','LabelControls.swift']:
  assert raw[name+'/'+file]==raw[sourceRoot+'Tests/HQ/reader-label-generation/'+file]
 driver=raw[sourceRoot+'Tests/HQ/reader-label-generation/run_controls.py']
 assert sha(driver)==inputs['driverSHA256']
 tree=ast.parse(driver.decode())
 constants={}
 for node in tree.body:
  if isinstance(node,ast.Assign) and len(node.targets)==1 and isinstance(node.targets[0],ast.Name):
   if node.targets[0].id in ['SOURCE','COORDINATOR','PLATFORM','APPLE_HOST','TASK','PROBE']:
    constants[node.targets[0].id]=ast.literal_eval(node.value)
 original=raw[sourceRoot+source].decode()
 generated=original.replace(constants['PLATFORM'],constants['APPLE_HOST']).replace(constants['TASK'],constants['PROBE']+constants['TASK'])
 assert generated.encode()==raw[name+'/ReaderNavigationDisplayPolicy.swift']
 assert generated.replace(constants['PROBE'],'').replace(constants['APPLE_HOST'],constants['PLATFORM']).encode()==raw[sourceRoot+source]
 assert sha(generated.encode())==inputs['generatedSHA256']
 if name!='baseline01':
  c=inputs['coordinatorContractReference'];assert c['compiled'] is False
  assert sha(raw[sourceRoot+c['source']])==c['sha256']=='65710ceeb2b0c1e51af222848903530c4066c46c71bfbfab36ba5be6ee0fb919'
  ports=raw[name+'/LabelPorts.swift'].decode()
  assert 'BackendCoordinator: ObservableObject' in ports
  assert '@Published private(set) var generation: UInt64 = 0' in ports
 info={'name':name,'sourceHead':ref,'sourceSHA256':inputs['sourceSHA256'],'result':rec(name+'/RESULT.json'),'inputs':rec(name+'/INPUTS.json'),'wrapper':rec(name+'-wrapper/RESULT.json'),'nativeBinary':rec(name+'/LabelControls'),'sourceJoins':sourceJoins,'wholeOriginalFileInverseVerified':True,'originalControlsAndPortsByteExact':True,'compiler':result['swiftVersion'],'commands':commands,'rawReport':runtime,'wrapperMeasuredRSSBytes':wrap['peakRSS'],'wrapperDurationSeconds':wrap['seconds'],'acceptedScope':name!='baseline01','qualification': 'Initial Observation coordinator port; retained but not counted as accepted Combine evidence.' if name=='baseline01' else 'Actual whole SwiftUI label lifecycle with declared Combine coordinator/model/database/idiom ports.'}
 report['runs'].append(info);runs[name]=info
pairs=[]
for a,b,total in [('baseline02','candidate01',21),('baseline03','candidate02',25)]:
 ra,rb=runs[a]['rawReport'],runs[b]['rawReport']
 assert len(ra['checks'])==len(rb['checks'])==total
 assert raw[a+'/LabelPorts.swift']==raw[b+'/LabelPorts.swift']
 assert raw[a+'/LabelControls.swift']==raw[b+'/LabelControls.swift']
 ia,ib=get(a+'/INPUTS.json'),get(b+'/INPUTS.json');assert ia['driverSHA256']==ib['driverSHA256']
 dyn=[];literal=0
 for x,y in zip(ra['checks'],rb['checks']):
  assert x['name']==y['name']
  if x['name'] in ['generation.same-host','generation.host-never-replaced']:
   assert x['actual']==x['expected']==ra['originalHost']
   assert y['actual']==y['expected']==rb['originalHost']
   dyn.append(x['name'])
  else:assert x['expected']==y['expected'];literal+=1
 pairs.append({'baseline':a,'candidate':b,'originalCount':total,'baselinePass':ra['pass'],'baselineFail':ra['fail'],'candidatePass':rb['pass'],'candidateFail':rb['fail'],'byteExactDriverAndPorts':True,'literalExpectedValuesEqual':literal,'perProcessIdentityControls':dyn,'baselineFailures':[r['name'] for r in ra['checks'] if not r['passed']]})
assert (runs['baseline02']['rawReport']['pass'],runs['baseline02']['rawReport']['fail'])==(17,4)
assert (runs['candidate01']['rawReport']['pass'],runs['candidate01']['rawReport']['fail'])==(21,0)
assert (runs['baseline03']['rawReport']['pass'],runs['baseline03']['rawReport']['fail'])==(23,2)
assert (runs['candidate02']['rawReport']['pass'],runs['candidate02']['rawReport']['fail'])==(25,0)
oldNames={r['name'] for r in runs['candidate01']['rawReport']['checks']}
newChecks=runs['candidate02']['rawReport']['checks']
assert {r['name'] for r in newChecks if not r['name'].startswith('exclusive.')}==oldNames
assert len([r for r in newChecks if r['name'].startswith('exclusive.')])==4
for n in ['baseline03','candidate02']:
 assert runs[n]['rawReport']['transitionPortTrace']==['preparing:3','idle:4']
trace=runs['candidate02']['rawReport']['traces']['reader']
assert [x['title'] for x in trace if x['key']=='3:109:26']==['ספר שלישי']
assert any(x['key']=='4:109:26' and x['title']=='ספר שלישי, פרק אחרי עדכון' for x in trace)
assert not any(x['title']=='ספר שלישי, פרק בזמן עדכון' for x in trace)
assert not any(x['title']=='ספר שלישי, פרק ישן' for x in trace)
coord=raw['source-325147d8/Source/LibraryBackend/BackendCoordinator.swift'].decode()
exclusive=coord.split('func withExclusiveResourceUpdate<Result>(',1)[1].split('func register(',1)[0]
assert exclusive.index('transitionPhase = .preparing(')<exclusive.index('generation &+= 1')
deferred=exclusive.split('defer {',1)[1]
assert deferred.index('generation &+= 1')<deferred.index('transitionPhase = .idle')
report['pairedControls']=pairs
report['wholeSourceChange']={'path':source,'baseline':'ad799b3ecceba9545b788f195ec9218b2146be7e','candidate':'325147d827b5854854bb4dde4cfbec9f3a4f91ab','candidateSHA256':'0bf41c0be2efa1ce96defa32e21d7941661bd2d1d6f795c81216b91740adb86f','changes':['Observe original backend coordinator with its Combine ObservableObject contract.','Include resource generation in retained label task/state key.','Reject starting a new title lookup while the original coordinator reports transition.'],'policyUnchanged':raw['source-ad799b3e/'+source].split(b'#if canImport(SwiftUI)',1)[0]==raw['source-325147d8/'+source].split(b'#if canImport(SwiftUI)',1)[0]}
report['scope']={'accepted':'Original whole retained SwiftUI label task, State and invalidation/publication under the explicit model, source and Combine coordinator contracts, hosted offscreen by real NSHostingView/AppKit.','passiveProbe':'Immutable title/request-key values supplied to the original label expression, not a rendered glyph/image or accessibility-tree assertion. Probe removal and platform conditional reversal recover the exact original whole file.','coordinator':'Original complete coordinator source is a contract reference only, not compiled; phase order matches original exclusive update entry/defer.','inFlightIO':'Original detached lookup can complete after invalidation; result publication is fenced. The change does not promise interruption of existing SQLite I/O.','noCurrentNativeGateCredit':['Actual SQLite/database replacement transaction','iOS/UIKit app behavior','Physical iPad/iPhone','Visual pixels, typography, RTL, VoiceOver or keyboard acceptance','Broad backend concurrency or resource performance SLA'],'counts':'Separate original 21-control pair and justified 25-control phase follow-up; not a combined 46-control acceptance suite.','qaReplay':False,'encryptedCustody':'Owner archive job reported active when review started; no encrypted put/get claim until independently read terminal receipt.'}
out=Q/'READER-LABEL-GENERATION-INDEPENDENT-REVIEW.json'
out.write_text(json.dumps(report,ensure_ascii=False,indent=2,sort_keys=True)+'\n')
print(json.dumps({'status':'PASS_BOUNDED_SOURCE_AND_ORIGINAL_RECEIPT_REVIEW','report':str(out),'bytes':out.stat().st_size,'sha256':sha(out.read_bytes()),'payloadsVerified':98,'sourceJoins':sum(len(r['sourceJoins']) for r in report['runs']),'pairs':pairs,'productSourceSHA256':report['wholeSourceChange']['candidateSHA256']},ensure_ascii=False))
