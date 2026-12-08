import sys,os
if sys.version_info<(3,12):
 os.execv('/opt/homebrew/opt/python@3.12/bin/python3.12',['/opt/homebrew/opt/python@3.12/bin/python3.12',__file__])
from pathlib import Path
import hashlib,json,subprocess,runpy,datetime,signal
root=Path('/Users/m1/builds/otz-book-update-copy-492f9042')
out=root/'build/book-copy-candidate01';assert not out.exists();out.mkdir(parents=True)
expected='cfef7e0ae6cadb5de3c43064b51853945e5714ae'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()==expected
for rel,want in {
'Source/Features/Library/Database/Updater/BookUpdateMgr+SQLite.swift':'f8bd3180771a7945a8367ffb91298f82317255cb5021f034906ca970ae3a9c16',
'Source/Features/Library/Database/Updater/BookUpdateMgr+Import.swift':'c103f2e2e819e2c8e93d03f5de29e2f5e13f5f537e117271ce28a3d4d2a43e3d',
'Tests/HQ/sqlite/BookUpdateSQLiteCopyAcceptance.swift':'c7997d39d920ccb32271dcc325974f69ef68e2f7be1b534300295c0cedb91ce7',
'tools/hq-sqlite-acceptance.py':'a177f12540f57076b460c28c9cd676253939ff81507b159d491fc6481de9ca6f'}.items():
 assert hashlib.sha256((root/rel).read_bytes()).hexdigest()==want,rel
supervisor=Path('/Users/m1/builds/otz-integration-release-82e3b3e5/runtime-execution/hq-debug-app-9227dcfc-12/supervise-original-hq-debug-app.py')
sh=hashlib.sha256(supervisor.read_bytes()).hexdigest();assert sh=='8f71bb440245c9e65cdeb58424ed9992665e1772aeb66701e9a1c091e2b139ad'
record={'phase':'book-copy-candidate01','state':'running','source_sha':expected,'supervisor':str(supervisor),'supervisor_sha256':sh,'started_at':datetime.datetime.now(datetime.timezone.utc).isoformat()}
def publish():
 p=out/'SUPERVISOR-RESULT.json';t=p.with_suffix('.tmp');t.write_text(json.dumps(record,indent=2)+'\n');t.replace(p)
publish()
owned=runpy.run_path(str(supervisor))['OwnedChild'](record,publish)
env=os.environ.copy();env['DEVELOPER_DIR']='/Applications/Xcode_27.2.app/Contents/Developer';env['PATH']='/Applications/Xcode_27.2.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin:/opt/homebrew/opt/python@3.12/bin:/usr/bin:/bin:/opt/homebrew/bin:/usr/sbin:/sbin'
argv=['/opt/homebrew/opt/python@3.12/bin/python3.12',str(root/'tools/hq-sqlite-acceptance.py'),'--suite','book-copy','--artifacts-dir',str(out/'native')]
record['argv']=argv
try:
 with (out/'supervisor.log').open('wb') as log:
  p=owned.launch(argv,cwd=root,env=env,log=log)
  code=p.wait(timeout=300)
 record['child_exit']=code;record['state']='passed' if code==0 else 'failed'
finally:
 owned.hold_until_closed();record['finished_at']=datetime.datetime.now(datetime.timezone.utc).isoformat();publish()
result=out/'native/RESULT.json'
if result.exists():
 r=json.loads(result.read_text());print('NATIVE_RESULT',json.dumps(r,ensure_ascii=False));print('RESULT_SHA256',hashlib.sha256(result.read_bytes()).hexdigest())
else:print((out/'supervisor.log').read_text()[-12000:])
print('SUPERVISOR_RESULT',json.dumps(record))
raise SystemExit(record.get('child_exit',1))
