from pathlib import Path
import os,sys,json,time,hashlib,subprocess,fcntl,traceback,types,importlib.util,gzip
sys.dont_write_bytecode=True
base=Path('/Users/m1/builds/otz-integration-otzaria-cancellation-82e3b3e5')
base.mkdir(exist_ok=False);repo=base/'source';repo.mkdir();out=base/'evidence';out.mkdir()
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
def save(name,obj):
 with (out/name).open('x') as f:json.dump(obj,f,ensure_ascii=False,indent=2);f.write('\n')
guarddir=Path('/Users/m1/.local/share/mac-storage');sys.path.insert(0,str(guarddir))
spec=importlib.util.spec_from_file_location('original_mac_storage_cancellation',guarddir/'mac_storage.py')
m=importlib.util.module_from_spec(spec);sys.modules[spec.name]=m;spec.loader.exec_module(m);m.init()
plan=m.plan(types.SimpleNamespace(workspace=str(base),project='Maktabah / Otzaria',profile='original-swift-search-cancellation-82e3b3e5',dependency_file=[]))
lock=(m.STATE/'locks'/plan['workspace_lock_key']).open('a');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
lease=m.STATE/'leases'/(plan['job_key']+'.json');assert not lease.exists()
peers=[j for j in m.leases() if j.get('workspace')!=str(base)]
reserves={'ownSwiftTransferSourceAndOutputs':1024**3,'rootCoordinatedRemaining':2*1024**3,'sharedOriginalMargin':4*1024**3,'allObservedOtherLeases':sum(max(0,int(j.get('estimate_incremental_bytes',0))) for j in peers)}
free=m.free();save('ADMISSION.json',{'freeBytes':free,'reservations':reserves,'requiredBytes':sum(reserves.values()),'leases':peers,'originalPlan':plan,'host':'Mac2','reason':'Mac1 script and direct edit EAGAIN before execution; authorized alternate Mac, same original Xcode and Rust artifact.'})
assert free>=sum(reserves.values()),('capacity',free,reserves)
record={**plan,'state':'running','pid':os.getpid(),'started':m.utc(),'estimate_incremental_bytes':1024**3,'before_bytes':free,'ephemeral':False,'command_kind':'swiftc-original-native-cancellation-regression','phase':'source-and-static-library','derived':str(out),'sources':str(repo),'packages':str(base/'native-library'),'original_storage_plan':plan}
m.atomic(lease,record);m.log({'action':'original-swift-cancellation-started',**record})
print(json.dumps({'status':'ADMITTED','lease':str(lease),'pid':os.getpid(),'freeBytes':free,'reservedBytes':1024**3}),flush=True)
child=None;rc=1;commands=[];started=time.monotonic()
env=dict(os.environ);env['DEVELOPER_DIR']='/Applications/Xcode.app/Contents/Developer'
fixtures=base/'fixtures';fixtures.mkdir();env['TMPDIR']=str(fixtures)+'/'
def execute(name,args,limit=120,expected=0):
 global child
 record.update(phase=name,command=args);m.atomic(lease,record)
 t=time.monotonic();when=m.utc()
 with (out/(name+'.stdout.log')).open('x') as so,(out/(name+'.stderr.log')).open('x') as se:
  child=subprocess.Popen(args,cwd=repo,env=env,stdout=so,stderr=se);record['child_pid']=child.pid;m.atomic(lease,record)
  try:ret=child.wait(timeout=limit)
  except subprocess.TimeoutExpired:
   child.terminate()
   try:ret=child.wait(timeout=15)
   except subprocess.TimeoutExpired:child.kill();ret=child.wait(timeout=10)
   raise RuntimeError('Owned phase timed out: '+name)
 item={'name':name,'command':args,'startedUTC':when,'finishedUTC':m.utc(),'seconds':time.monotonic()-t,'exit':ret,'stdoutSHA256':sha(out/(name+'.stdout.log')),'stderrSHA256':sha(out/(name+'.stderr.log'))}
 commands.append(item);record.pop('child_pid',None);m.atomic(lease,record);save(name+'-EXECUTION.json',item)
 assert ret==expected,(name,ret,(out/(name+'.stderr.log')).read_text()[-4000:])
 return (out/(name+'.stdout.log')).read_text()
try:
 swift=execute('swift-version',['xcrun','swift','--version'])
 assert swift=='Apple Swift version 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1)\nTarget: arm64-apple-macosx27.0.0\n',swift
 for name,args in [
 ('git-init',['git','init']),('git-origin',['git','remote','add','origin','https://github.com/davidpovarsky/Maktabah.git']),
 ('git-gc',['git','config','gc.auto','0']),('git-promisor',['git','config','remote.origin.promisor','true']),
 ('git-filter',['git','config','remote.origin.partialclonefilter','blob:none']),
 ('git-fetch',['git','fetch','--depth','1','--filter=blob:none','--no-tags','origin','cc0ee73f6163735a2be2ccdb22c277a6ba80145f']),
 ('git-sparse-init',['git','sparse-checkout','init','--cone']),
 ('git-sparse-set',['git','sparse-checkout','set','Source/Otzaria/Search','Tests/HQ/search']),
 ('git-checkout',['git','checkout','-b','otz/integration-otzaria-cancellation-82e3b3e5','FETCH_HEAD'])
 ]:execute(name,args,180)
 bridge=repo/'Source/Otzaria/Search/OtzariaSearchEngineBridge.swift'
 assert sha(bridge)=='51ba13a30cf33d7a3c274531a44f2a3eb8098c42614e7ffd5a306e714b805c5e'
 fixtureRel='Vendor/OtzariaSearchEngine/Tests/OccurrenceSwift/OccurrenceSwiftFixtures.swift'
 fixture=base/'original-test-inputs/OccurrenceSwiftFixtures.swift';fixture.parent.mkdir()
 fixture.write_text(execute('original-fixture-source',['git','show','HEAD:'+fixtureRel]))
 harness=repo/'Tests/HQ/search/OtzariaBridgeCancellationNativeTests.swift'
 with harness.open('x') as f:f.write("import Foundation\n\n/// Runs the unchanged original fixture against the real d5 ABI.\n@main\nstruct OtzariaBridgeCancellationNativeTests {\n    static func cancelledSearch(_ engine: OtzariaSearchEngineBridge,\n                                _ request: OtzariaSearchRequest) async -> Bool {\n        await Task {\n            withUnsafeCurrentTask { $0?.cancel() }\n            do {\n                _ = try engine.search(request)\n                return false\n            } catch is CancellationError { return true }\n            catch { return false }\n        }.value\n    }\n\n    static func main() async throws {\n        guard CommandLine.arguments.count == 2 else {\n            fatalError(\"usage: otzaria-cancellation-native report.json\")\n        }\n        let fixture = try OccurrenceFixture()\n        let request = OtzariaSearchRequest(query: \"משה\", mode: .exact, limit: 50)\n        let build = try OtzariaSearchEngineBridge.buildInfo()\n        try requireOccurrence(build.upstreamCommit == \"d5d59d1269bdf87fb0a6901cf31941726a0c699b\"\n                              && !build.semanticEnabled, \"Exact original lexical d5 engine required\")\n        var runner = OccurrenceTestRunner()\n        await runner.run(\"original_pre_cancelled_task\", category: \"cancellation\") {\n            let cancelled = await cancelledSearch(fixture.engine, request)\n            try requireOccurrence(cancelled, \"Already-cancelled original search must throw CancellationError\")\n        }\n        await runner.run(\"live_task_after_cancelled_search\", category: \"isolation\") {\n            let page = try await Task { try fixture.engine.search(request) }.value\n            try requireOccurrence(page.totalCount == 1 && page.results.count == 1,\n                                  \"Cancellation must not poison the shared original engine\")\n        }\n        await runner.run(\"pre_cancelled_search_does_not_wait_for_busy_engine\", category: \"cancellation\") {\n            let barrier = OccurrenceQueueBarrier()\n            fixture.engine.occurrenceTestEnqueue { barrier.block() }\n            defer { barrier.release() }\n            let entered = await occurrenceWait(barrier.entered, deadline: .now() + .seconds(2))\n            try requireOccurrence(entered, \"Original engine queue barrier did not enter\")\n            let completed = DispatchSemaphore(value: 0)\n            let task = Task {\n                defer { completed.signal() }\n                withUnsafeCurrentTask { $0?.cancel() }\n                do {\n                    _ = try fixture.engine.search(request)\n                    return false\n                } catch is CancellationError { return true }\n                catch { return false }\n            }\n            let returnedBeforeRelease = await occurrenceWait(completed, deadline: .now() + .seconds(2))\n            barrier.release()\n            let cancelled = await task.value\n            let exited = await occurrenceWait(barrier.exited, deadline: .now() + .seconds(2))\n            try barrier.assertDidNotTimeOut()\n            try requireOccurrence(exited && returnedBeforeRelease && cancelled,\n                                  \"Pre-cancelled search entered or waited behind the busy native queue\")\n        }\n        await runner.run(\"original_write_contract_not_reclassified_as_cancelled\", category: \"mutation-boundary\") {\n            let committed = await Task {\n                withUnsafeCurrentTask { $0?.cancel() }\n                do {\n                    try fixture.add(id: 2, text: \"אברהם\", author: \"b\")\n                    try fixture.engine.commit()\n                    return true\n                } catch { return false }\n            }.value\n            let count = try fixture.engine.documentCount()\n            try requireOccurrence(committed && count == 2, \"Original mutation completion contract changed\")\n        }\n        await runner.run(\"non_task_synchronous_caller\", category: \"caller-boundary\") {\n            let observed: (Bool, Bool) = await withCheckedContinuation { continuation in\n                DispatchQueue.global(qos: .userInitiated).async {\n                    let hasNoTask = withUnsafeCurrentTask { $0 == nil }\n                    let valid: Bool\n                    do {\n                        let page = try fixture.engine.search(request)\n                        valid = page.totalCount == 1 && page.results.count == 1\n                    } catch { valid = false }\n                    continuation.resume(returning: (hasNoTask, valid))\n                }\n            }\n            try requireOccurrence(observed.0 && observed.1, \"Non-task synchronous search failed\")\n        }\n        fixture.engine.close()\n        await runner.run(\"closed_engine_keeps_original_error\", category: \"lifecycle\") {\n            do {\n                _ = try fixture.engine.search(request)\n                throw OccurrenceTestFailure(description: \"Closed engine returned a page\")\n            } catch OtzariaSearchError.engineNotAvailable { return }\n        }\n        await runner.run(\"pre_cancelled_closed_engine_rejected_before_native\", category: \"cancellation\") {\n            let cancelled = await cancelledSearch(fixture.engine, request)\n            try requireOccurrence(cancelled, \"Cancelled search entered a closed engine\")\n        }\n        let passed = runner.records.filter(\\.passed).count\n        let report: [String: Any] = [\n            \"status\": passed == runner.records.count ? \"ORIGINAL_NATIVE_CANCELLATION_REGRESSION_PASS\" : \"ORIGINAL_NATIVE_CANCELLATION_REGRESSION_FAIL\",\n            \"passed\": passed, \"total\": runner.records.count,\n            \"records\": try JSONSerialization.jsonObject(with: JSONEncoder().encode(runner.records)),\n            \"engine\": try JSONSerialization.jsonObject(with: JSONEncoder().encode(build)),\n            \"fixture\": fixture.directory.path,\n            \"fixtureImplementation\": \"unchanged original OccurrenceSwiftFixtures.swift\",\n            \"testQueueHook\": \"unchanged original OTZARIA_OCCURRENCE_TESTING scheduling hook only\",\n            \"nativeEngineSubstituted\": false,\n            \"scope\": \"Cooperative Swift search boundaries; Rust execution is not interrupted. In-flight timing is not inferred from these deterministic pre-cancellation controls.\",\n            \"fullV40\": false, \"appQualification\": false\n        ]\n        try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted])\n            .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))\n        print(\"Original native cancellation regression: \\(passed)/\\(runner.records.count)\")\n        if passed != runner.records.count { exit(1) }\n    }\n}\n")
 lib=base/'native-library/libotzaria_search_engine_ios.a';lib.parent.mkdir()
 url=os.environ.pop('ORIGINAL_STATIC_URL');env.pop('ORIGINAL_STATIC_URL',None)
 download=subprocess.run(['curl','-X','POST','--fail','--silent','--show-error','--max-time','180','--output',str(lib),url],capture_output=True,text=True,env=env,timeout=200)
 assert download.returncode==0,download.stderr
 assert lib.stat().st_size==338793736 and sha(lib)=='72e01529ee4a65bdf772baee4d438d7a42ed0591b03d5e77f50eebdcd6623311'
 sources=[repo/'Source/Otzaria/Search'/n for n in ['OtzariaSearchMode.swift','OtzariaSearchModels.swift','OtzariaSearchEngineBridge.swift','OtzariaExactOccurrenceOperation.swift','OtzariaExactOccurrenceModels.swift']]
 expected={'OtzariaSearchMode.swift':'4d6b3340b0ae26b5a7367038eaab6675a40bac58b989cbe6b1e145e956ac8876','OtzariaSearchModels.swift':'e75225c23668dc0470b8d350cf50c9231a999e606a25db283f4e002055b151c9','OtzariaSearchEngineBridge.swift':'51ba13a30cf33d7a3c274531a44f2a3eb8098c42614e7ffd5a306e714b805c5e','OtzariaExactOccurrenceOperation.swift':'6b3ada4ad48a7f0b93d274e673bb94c95e0ea51cf9f4321edec297851cd6001c','OtzariaExactOccurrenceModels.swift':'8ec1e4a4f834b84e12001e600109fd660e4a38bdcb4a48c3a584da14c2a3fc78'}
 before={str(p.relative_to(repo)):sha(p) for p in sources}
 for p in sources:assert sha(p)==expected[p.name]
 snapshots=out/'original-source';snapshots.mkdir()
 for p in sources+[fixture,harness]:(snapshots/(p.name+'.gz')).write_bytes(gzip.compress(p.read_bytes(),mtime=0))
 save('SOURCE-INPUTS.json',{'base':'cc0ee73f6163735a2be2ccdb22c277a6ba80145f','sourceBefore':before,'originalFixturePath':fixtureRel,'originalFixtureSHA256':sha(fixture),'newFocusedGateSHA256':sha(harness),'staticLibrarySHA256':sha(lib),'staticLibraryBytes':lib.stat().st_size,'originalStaticEvidence':'99d7e0868f2ccdad7db73a327836e09bd6128a8f','swift':swift,'developerDirectory':env['DEVELOPER_DIR'],'rustRebuilt':False,'sourceMutationOnlyAfterBaseline':True})
 modules=base/'modules';modules.mkdir()
 common=['xcrun','swiftc','-swift-version','5','-parse-as-library','-D','OTZARIA_OCCURRENCE_TESTING','-module-cache-path',str(modules)]
 bins=base/'bin';bins.mkdir()
 execute('compile-before',common+[str(p) for p in sources]+[str(fixture),str(harness),str(lib),'-lc++','-o',str(bins/'cancellation-before')],180)
 execute('run-before',[str(bins/'cancellation-before'),str(out/'BEFORE.json')],90,1)
 beforeResult=json.loads((out/'BEFORE.json').read_text())
 failures={j['name'] for j in beforeResult['records'] if not j['passed']}
 assert beforeResult['passed']==4 and beforeResult['total']==7 and failures=={'original_pre_cancelled_task','pre_cancelled_search_does_not_wait_for_busy_engine','pre_cancelled_closed_engine_rejected_before_native'},beforeResult
 print(json.dumps({'phase':'BEFORE','passed':4,'total':7,'failed':sorted(failures)}),flush=True)
 old='    func search(_ request: OtzariaSearchRequest) throws -> OtzariaSearchPage {\n        try callJSON(operation: "search", payload: request, c_search)\n    }\n'
 new='    func search(_ request: OtzariaSearchRequest) throws -> OtzariaSearchPage {\n        try Task.checkCancellation()\n        let page: OtzariaSearchPage = try callJSON(operation: "search", payload: request, c_search)\n        // Native search is synchronous; do not publish a page cancelled while it ran.\n        try Task.checkCancellation()\n        return page\n    }\n'
 text=bridge.read_text();assert text.count(old)==1;bridge.write_text(text.replace(old,new))
 save('SOURCE-DELTA.json',{'path':str(bridge.relative_to(repo)),'beforeSHA256':before[str(bridge.relative_to(repo))],'afterSHA256':sha(bridge),'old':old,'new':new,'sharedCallAndWritesUnchanged':True,'internalNativeInterruptionAdded':False})
 execute('compile-after',common+[str(p) for p in sources]+[str(fixture),str(harness),str(lib),'-lc++','-o',str(bins/'cancellation-after')],180)
 execute('run-after',[str(bins/'cancellation-after'),str(out/'AFTER.json')],90)
 afterResult=json.loads((out/'AFTER.json').read_text());assert afterResult['passed']==afterResult['total']==7
 gate=repo/'Tests/HQ/search/OtzariaBridgeNativeTests.swift';assert sha(gate)=='7d6695aa92a39fc0dd2a5484705763d31ca804b7e0c5462a61fda125914c6af0'
 execute('compile-original-probe',common+[str(p) for p in sources]+[str(gate),str(lib),'-lc++','-o',str(bins/'OtzariaBridgeNativeTests')],180)
 execute('run-original-probe',[str(bins/'OtzariaBridgeNativeTests'),'/Users/m1/validation/otz-final01-otzaria-integration-82e3b3e5/index-owned','probe',str(out/'ORIGINAL-V40-PROBE.json')],90)
 probe=json.loads((out/'ORIGINAL-V40-PROBE.json').read_text());assert probe['passed'] and len(probe['checks'])==3
 assert all(sha(p)==expected[p.name] for p in sources if p!=bridge)
 assert sha(lib)=='72e01529ee4a65bdf772baee4d438d7a42ed0591b03d5e77f50eebdcd6623311'
 execute('git-diff',['git','diff','--','Source/Otzaria/Search/OtzariaSearchEngineBridge.swift'])
 result={'status':'ORIGINAL_SWIFT_SEARCH_CANCELLATION_REPAIRED','sourceBase':'cc0ee73f6163735a2be2ccdb22c277a6ba80145f','startedUTC':record['started'],'completedUTC':m.utc(),'seconds':time.monotonic()-started,'before':{'passed':4,'total':7,'sourceSHA256':before[str(bridge.relative_to(repo))],'resultSHA256':sha(out/'BEFORE.json')},'after':{'passed':7,'total':7,'sourceSHA256':sha(bridge),'resultSHA256':sha(out/'AFTER.json')},'originalV40Probe':{'passed':3,'total':3,'reportSHA256':sha(out/'ORIGINAL-V40-PROBE.json')},'nativeLibrarySHA256':sha(lib),'newGateSHA256':sha(harness),'originalFixtureSHA256':sha(fixture),'swift':swift,'developerDirectory':env['DEVELOPER_DIR'],'binaries':{p.name:{'bytes':p.stat().st_size,'sha256':sha(p)} for p in bins.iterdir()},'full32ChecksRerun':False,'initial32of33FailurePreserved':True,'rustRebuilt':False,'appQualification':False,'nativeInterruptionClaimed':False,'postNativeTimingMeasured':False,'freeBytes':m.free(),'retainedFixturePaths':[beforeResult['fixture'],afterResult['fixture']]}
 save('RESULT.json',result);rc=0;print(json.dumps(result,ensure_ascii=False),flush=True)
except BaseException as e:
 save('FAILURE.json',{'phase':record.get('phase'),'error':str(e),'traceback':traceback.format_exc(),'commands':commands,'sourceAndFailedOutputsPreserved':True,'freeBytes':m.free()})
 print(json.dumps({'status':'FAILED','phase':record.get('phase'),'error':str(e)}),flush=True)
finally:
 if child is not None and child.poll() is None:
  child.terminate()
  try:child.wait(timeout=15)
  except subprocess.TimeoutExpired:child.kill();child.wait(timeout=10)
 record.update(state='finished',finished=m.utc(),exit_code=rc,after_bytes=m.free(),estimate_incremental_bytes=0);record.pop('child_pid',None)
 m.atomic(lease,record);m.log({'action':'original-swift-cancellation-finished',**record});save('FINAL-LEASE.json',record);lock.close()
raise SystemExit(rc)
