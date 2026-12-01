import pathlib,json,subprocess,hashlib,datetime,time,sys
root=pathlib.Path(__file__).resolve().parent
assert str(root)=="/Users/m1/builds/Maktabah-otz-pro02-20261201/library-apple-typecheck-8d80-attempt1"
manifest=json.loads((root/'INPUTS.json').read_text())
commands=json.loads((root/'COMMANDS.json').read_text())
assert hashlib.sha256((root/'COMMANDS.json').read_bytes()).hexdigest()==manifest['commands_sha256']
for f in manifest['files']:
 b=(root/'inputs'/f['path']).read_bytes()
 assert len(b)==f['bytes'] and hashlib.sha256(b).hexdigest()==f['sha256'],f['path']
assert not (root/'RESULT.json').exists()
version=subprocess.check_output(['xcrun','swiftc','--version'],text=True,timeout=10).strip()
result={'scope':'Whole original storage file Apple SDK typing; four unchanged original support files; explicit existing AppConfigShim boundary; no84 controls, v40 corpus or native app execution.','source_commit':manifest['source_commit'],'source_sha256':manifest['files'][0]['sha256'],'manifest_sha256':hashlib.sha256((root/'INPUTS.json').read_bytes()).hexdigest(),'started_at':datetime.datetime.now(datetime.timezone.utc).isoformat(),'swift':version,'runs':{},'full_app_compiled':False,'native_ui_executed':False}
for platform,argv in commands.items():
 p=root/platform;p.mkdir()
 started=time.monotonic()
 with (p/'stdout.log').open('xb') as out,(p/'stderr.log').open('xb') as err:
  try:
   run=subprocess.run(argv,stdout=out,stderr=err,timeout=75)
   rc=run.returncode;status='completed'
  except subprocess.TimeoutExpired:
   rc=124;status='timeout'
 result['runs'][platform]={'argv':argv,'exit':rc,'status':status,'duration_s':time.monotonic()-started,'stdout_sha256':hashlib.sha256((p/'stdout.log').read_bytes()).hexdigest(),'stderr_sha256':hashlib.sha256((p/'stderr.log').read_bytes()).hexdigest(),'stdout_bytes':(p/'stdout.log').stat().st_size,'stderr_bytes':(p/'stderr.log').stat().st_size}
result['finished_at']=datetime.datetime.now(datetime.timezone.utc).isoformat()
(root/'RESULT.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'source_sha256':result['source_sha256'],'runs':{k:{x:v[x] for x in ['exit','status','duration_s','stdout_bytes','stderr_bytes']} for k,v in result['runs'].items()},'result_sha256':hashlib.sha256((root/'RESULT.json').read_bytes()).hexdigest()}))
sys.exit(0 if all(r['exit']==0 for r in result['runs'].values()) else 1)
