#!/usr/bin/env python3
"""Read-only original-test analysis; creates only a separate postmortem receipt."""
import datetime, hashlib, json, pathlib, re, sys
p = pathlib.Path(sys.argv[1]).resolve()
e = p / 'evidence'
def sha(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for b in iter(lambda: f.read(1024*1024), b''): h.update(b)
    return h.hexdigest()
def pin(path):
    return {'path':str(path.relative_to(p)), 'bytes':path.stat().st_size, 'sha256':sha(path)}
r = json.loads((e/'RESULT.json').read_text())
sup = json.loads((p/'SUPERVISOR_RESULT.json').read_text())
assert r['status'] == 'DIAGNOSTIC_ABORTED_AFTER_TEST_START'
assert r['test_invocations'] == 1
assert r['controller_source'] == 'd505ad1a747a802582bc907a5e7194acdbb1d67a'
assert r['source_before'] == r['source_after'] and len(r['source_before']) == 5
assert r['error']['type'] == 'TimeoutExpired' and "'/usr/bin/du'" in r['error']['message']
assert sup['returncode'] == 1
stream = e/'simulator-unified.ndjson'
assert sha(stream) == r['continuous_stream']['stdout_sha256']
out = (e/'xcodebuild-test.stdout.log').read_text()
err = (e/'xcodebuild-test.stderr.log').read_text()
assert out.count("Test Case '-[VoiceOverHostProbeUITests.VoiceOverHostProbeUITests testAppleVoiceOverEnablesAndProducesSpeech]' started.") == 1
assert "passed (19.417 seconds)." in out and "Executed 1 test, with 0 failures" in out
assert "** BUILD INTERRUPTED **" in err
sessions = list((e/'voiceover.xcresult').rglob('Session-*.log'))
assert len(sessions) == 1
session = sessions[0]
session_text = session.read_text(errors='strict')
assert 'didFinishWithStatus:passed duration:19.41710996627808' in session_text
assert "added attachment with name 'Actual system utterances'" in session_text
attachment = e/'voiceover.xcresult/Data/data.0~5npCaQmpw2xM7n4JXBu86XRe5K6OIpEr0R7cx3XXwkbAi3SWo6kLFj-jhn1Gr0coCq6boeJHDCNjnjhhXguUHg=='
assert attachment.stat().st_size == 39
assert sha(attachment) == '75d40b8c9c7550497be3b48f965de76fb1d782076b0d73d0db1c26234b81177a'
payload = attachment.read_bytes()
events=[]; records=0; first=None; last=None
for line_no, line in enumerate(stream.open(),1):
    try: x=json.loads(line)
    except (ValueError,UnicodeError): continue
    if not isinstance(x,dict): continue
    records+=1; first=first or x.get('timestamp'); last=x.get('timestamp')
    message=x.get('eventMessage','')
    if (any(k in message for k in ('_XCT_voiceOverMoveForwardWithTimeout:', '_XCT_voiceOverMoveBackwardWithTimeout:'))
        or ('OutputRequest:' in message and any(k in message for k in ("Action: 'Probe button'", "Action: 'Native speech probe'")))):
        events.append({'line':line_no,'timestamp':x.get('timestamp'),'processID':x.get('processID'),
            'processImagePath':x.get('processImagePath'),'subsystem':x.get('subsystem'),'category':x.get('category'),'message':message})
assert len(events)==6
assert any("Action: 'Probe button'" in x['message'] for x in events)
assert any("Action: 'Native speech probe'" in x['message'] for x in events)
assert not (e/'voiceover.xcresult/Info.plist').exists()
result={
 'schema':'otzaria.original-voiceover-observed-result/1',
 'observed_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),
 'status':'ORIGINAL_TEST_REPORTED_PASS_DIAGNOSTIC_FINALIZATION_ABORTED',
 'original_source':r['original_source'],'controller_source':r['controller_source'],
 'source_before_after_equal':True,'original_fixture_files':r['source_before'],
 'original_test_invocations':1,'additional_original_invocations':0,
 'original_test':{'result':'PASSED_REPORTED_BY_ORIGINAL_XCTEST','source':'original XCTest stdout and Session callback',
   'reported_passed_tests':1,'reported_failures':0,'duration_seconds':19.41710996627808,
   'started_at_utc':'2026-11-30T02:25:58.301Z','passed_at_utc':'2026-11-30T02:26:17.719Z'},
 'actual_original_attachment':dict(pin(attachment),utf8=payload.decode(),hex=payload.hex(),session_attachment_name='Actual system utterances'),
 'live_capture':dict(pin(stream),valid_json_records=records,first_record=first,last_record=last,
   owned_device=r['owned_device'],pre_test_readiness=r['stream_ready'],end_marker_captured=False,
   complete_original_speech_window_observed=True,events=events),
 'diagnostic':{'status':r['status'],'error':r['error'],'supervisor_returncode':sup['returncode'],
   'xcodebuild_returncode':next(c['returncode'] for c in r['commands'] if c.get('stdout')=='xcodebuild-test.stdout.log'),
   'xcresult_final_metadata_present':False,'xcresulttool_summary_accepted':False,
   'original_receipts_unchanged':True,'cleanup':r['cleanup']},
 'artifacts':{name:pin(path) for name,path in {
   'driver_result':e/'RESULT.json','supervisor':p/'SUPERVISOR_RESULT.json',
   'xcodebuild_stdout':e/'xcodebuild-test.stdout.log','xcodebuild_stderr':e/'xcodebuild-test.stderr.log',
   'session_log':session}.items()},
 'assessment':[
   'The unchanged original test body reported PASS and its actual attachment contains both genuine system utterances.',
   'The owned-simulator live stream independently records both VoiceOver navigation transactions and original application speech output.',
   'The later controller capacity-observation timeout interrupted result-bundle finalization; it is preserved as a diagnostic failure.',
   'No new environmental repair, original-test modification, skip, fabricated xcresult metadata or second test invocation was performed.',
   'This is direct evidence that the original VoiceOverAutomation speech assertions can succeed on the observed iOS27 simulator.',
   'The cause of the earlier Code3 failure remains undetermined; its retained system log begins after that failure.',
   'A successful app Release114 gate must still execute its own unchanged original app tests against the final qualified app.'],
 'acceptance':{'application_native_qualified':False,'release114_qualified':False,'sdk_qualified':False,
   'testflight_uploaded':False,'diagnostic_finalization_passed':False}
}
result['analysis_source_sha256']=sha(pathlib.Path(__file__))
source_copy=p/'postmortem/ANALYSIS_SOURCE.py'
with source_copy.open('xb') as f: f.write(pathlib.Path(__file__).read_bytes())
target=p/'postmortem/OBSERVED_ORIGINAL_TEST_RESULT.json'
with target.open('x') as f: json.dump(result,f,ensure_ascii=False,sort_keys=True,indent=2);f.write('\n')
print(json.dumps({'path':str(target),'bytes':target.stat().st_size,'sha256':sha(target),'status':result['status'],
 'actual_attachment_sha256':sha(attachment),'live_records':records,'events':len(events)}))
