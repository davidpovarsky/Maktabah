import base64,collections,hashlib,json,os,tarfile
from datetime import datetime,timezone
from pathlib import Path
p=Path('/home/ubuntu/otzaria-voiceover-stream-evidence-20261130/attempt2');prior=json.loads((p/'FILTER_COVERAGE.json').read_bytes());predicate=base64.b64decode('c3Vic3lzdGVtID09ICJvcmcub3R6YXJpYS5kaWFnbm9zdGljcy52b2ljZW92ZXItc3RyZWFtIgpPUiBzdWJzeXN0ZW0gQ09OVEFJTlNbY10gImFjY2Vzc2liaWxpdHkiCk9SIHN1YnN5c3RlbSBDT05UQUlOU1tjXSAidm9pY2VvdmVyIgpPUiBzdWJzeXN0ZW0gQ09OVEFJTlNbY10gImF4cnVudGltZSIKT1IgcHJvY2VzcyA9PSAiVm9pY2VPdmVySG9zdFByb2JlIiBPUiBwcm9jZXNzID09ICJWb2ljZU92ZXJIb3N0UHJvYmVVSVRlc3RzLVJ1bm5lciIKT1IgcHJvY2VzcyA9PSAidGVzdG1hbmFnZXJkIiBPUiBwcm9jZXNzID09ICJ2b2ljZW92ZXJkIiBPUiBwcm9jZXNzID09ICJWb2ljZU92ZXIiIE9SIHByb2Nlc3MgPT0gIkFjY2Vzc2liaWxpdHlVSVNlcnZlciIKT1IgcHJvY2VzcyA9PSAiVm9pY2VPdmVyVG91Y2giCk9SIHByb2Nlc3MgPT0gInZvdCIKT1Igc2VuZGVySW1hZ2VQYXRoIENPTlRBSU5TW2NdICIvQWNjZXNzaWJpbGl0eSIKT1Igc2VuZGVySW1hZ2VQYXRoIENPTlRBSU5TW2NdICIvVm9pY2VPdmVyIgpPUiBzZW5kZXJJbWFnZVBhdGggQ09OVEFJTlNbY10gIi9BWFJ1bnRpbWUiCk9SIGNvbXBvc2VkTWVzc2FnZSBDT05UQUlOU1tjXSAiQVhWb2ljZU92ZXJBdXRvbWF0aW9uIgpPUiBjb21wb3NlZE1lc3NhZ2UgQ09OVEFJTlNbY10gImNvbS5hcHBsZS5Wb2ljZU92ZXJUb3VjaCIKT1IgY29tcG9zZWRNZXNzYWdlIENPTlRBSU5TW2NdICJvcmcub3R6YXJpYS5kaWFnbm9zdGljcy52b2ljZW92ZXItaG9zdCIKT1IgKChzdWJzeXN0ZW0gPT0gImNvbS5hcHBsZS54cGMiIE9SIHN1YnN5c3RlbSA9PSAiY29tLmFwcGxlLnhwYy50cmFuc2FjdGlvbiIKICAgICBPUiBzdWJzeXN0ZW0gPT0gImNvbS5hcHBsZS5ydW5uaW5nYm9hcmQiIE9SIHN1YnN5c3RlbSA9PSAiY29tLmFwcGxlLkZyb250Qm9hcmQiCiAgICAgT1Igc3Vic3lzdGVtID09ICJjb20uYXBwbGUubGF1bmNoc2VydmljZXMiIE9SIHByb2Nlc3MgPT0gIlNwcmluZ0JvYXJkIgogICAgIE9SIHByb2Nlc3MgPT0gImJhY2tib2FyZGQiIE9SIHByb2Nlc3MgPT0gImxhdW5jaGRfc2ltIikKICAgIEFORCAoY29tcG9zZWRNZXNzYWdlIENPTlRBSU5TW2NdICJWb2ljZU92ZXJIb3N0UHJvYmUiCiAgICAgICAgIE9SIGNvbXBvc2VkTWVzc2FnZSBDT05UQUlOU1tjXSAidm9pY2VvdmVyZCIKICAgICAgICAgT1IgY29tcG9zZWRNZXNzYWdlIENPTlRBSU5TW2NdICJWb2ljZU92ZXJUb3VjaCIKICAgICAgICAgT1IgY29tcG9zZWRNZXNzYWdlIENPTlRBSU5TW2NdICJBY2Nlc3NpYmlsaXR5VUlTZXJ2ZXIiCiAgICAgICAgIE9SIGNvbXBvc2VkTWVzc2FnZSBDT05UQUlOU1tjXSAiY29tLmFwcGxlLmFjY2Vzc2liaWxpdHkiKSk=',validate=True).decode()
def old_selected(v):
 sub=str(v.get('subsystem') or '');sender=str(v.get('senderImagePath') or '');proc=os.path.basename(str(v.get('processImagePath') or ''));message=str(v.get('eventMessage') or '')
 if sub=='org.otzaria.diagnostics.voiceover-stream' or any(s in sub.lower() for s in ['accessibility','voiceover','axruntime']):return True
 if proc in ['VoiceOverHostProbe','VoiceOverHostProbeUITests-Runner','testmanagerd','voiceoverd','VoiceOver','AccessibilityUIServer']:return True
 if any(s in sender.lower() for s in ['/accessibility','/voiceover','/axruntime']) or 'axvoiceoverautomation' in message.lower():return True
 lifecycle=(sub in ['com.apple.xpc','com.apple.xpc.transaction','com.apple.runningboard','com.apple.FrontBoard','com.apple.launchservices'] or proc in ['SpringBoard','backboardd','launchd_sim'])
 return lifecycle and any(s in message.lower() for s in ['voiceoverhostprobe','voiceoverd','accessibilityuiserver','com.apple.accessibility'])
def addition(v):
 sub=str(v.get('subsystem') or '');proc=os.path.basename(str(v.get('processImagePath') or ''));message=str(v.get('eventMessage') or '').lower()
 if proc in ['VoiceOverTouch','vot']:return True
 if 'com.apple.voiceovertouch' in message or 'org.otzaria.diagnostics.voiceover-host' in message:return True
 return (sub in ['com.apple.xpc','com.apple.xpc.transaction','com.apple.runningboard','com.apple.FrontBoard','com.apple.launchservices'] or proc in ['SpringBoard','backboardd','launchd_sim']) and 'voiceovertouch' in message
extra=0;extra_bytes=0;h=hashlib.sha256()
with tarfile.open(p/'RAW_PACKET.tar.gz','r|gz') as t:
 for member in t:
  if member.name!='evidence/simulator-unified.ndjson':continue
  for line in t.extractfile(member):
   h.update(line)
   if not any(token in line.lower() for token in [b'voiceovertouch',b'org.otzaria.diagnostics.voiceover-host',b'vot']):continue
   v=json.loads(line)
   if addition(v) and not old_selected(v):extra+=1;extra_bytes+=len(line)
assert h.hexdigest()==prior['attempt2']['stream_sha256']
old=json.loads((p/'historical-voiceover-filtered.json').read_bytes());added=[v for v in old if addition(v) and not old_selected(v)];excluded=[v for v in old if not old_selected(v) and not addition(v)]
known_relevant=[v for v in old if any(s in str(v.get('eventMessage') or '').lower() for s in ['voiceover','accessibility','axruntime']) or any(s in str(v.get('subsystem') or '').lower() for s in ['voiceover','accessibility','axruntime'])]
missed_known=[v for v in known_relevant if not old_selected(v) and not addition(v)]
assert not missed_known
v={'schema':'otzaria.voiceover-readonly-filter-coverage/1','status':'RETAINED_SCOPE_PROJECTION_COMPLETE','driver_sha256':'51d3af88e5183b37d05db7e5a3fb044024be4a6d21235111dfdc18bb4f8da169','predicate':predicate,'predicate_sha256':hashlib.sha256(predicate.encode()).hexdigest(),'base_coverage_sha256':hashlib.sha256((p/'FILTER_COVERAGE.json').read_bytes()).hexdigest(),'projection_scope':prior['projection_scope'],'attempt2':{**prior['attempt2'],'retained_records':prior['attempt2']['retained_records']+extra,'retained_bytes':prior['attempt2']['retained_bytes']+extra_bytes,'excluded_bytes':prior['attempt2']['excluded_bytes']-extra_bytes,'observed_target_addition_records':extra,'observed_target_addition_bytes':extra_bytes},'historical_noncausal_log':{'sha256':prior['historical_noncausal_log']['sha256'],'records':len(old),'retained_records':len(old)-len(excluded),'added_observed_original_bundle_or_voiceover_service_records':len(added),'known_voiceover_accessibility_records':len(known_relevant),'missed_known_voiceover_accessibility_records':0,'excluded_counts_by_process':dict(collections.Counter(os.path.basename(str(v.get('processImagePath') or '')) for v in excluded))},'fixture_invocations':0,'native_test_acceptance':False,'at':datetime.now(timezone.utc).isoformat()}
q=p/'FILTER_COVERAGE_FINAL.json';q.write_text(json.dumps(v,indent=2,sort_keys=True)+'\n')
print(json.dumps({'sha256':hashlib.sha256(q.read_bytes()).hexdigest(),'bytes':q.stat().st_size,'result':v},indent=2))