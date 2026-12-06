import subprocess,json,datetime,sys
from pathlib import Path
r=Path('/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01/archive-hq02-01/retry02')
command=['/opt/homebrew/bin/python3.12', '/Users/m1/.local/bin/archive-object.py', 'put', '--category', 'evidence', '--subpath', 'Otzaria/2026-12-06/e4c21e0a/hq02-original-68023', '--source', '/Users/m1/builds/otz-integration-release-82e3b3e5/resume-e4c21e0a-native-source-01/archive-hq02-01/hq02-original-68023.tar.gz']
start=datetime.datetime.now(datetime.timezone.utc).isoformat()
with (r/'stdout.log').open('xb') as o,(r/'stderr.log').open('xb') as e:
 child=subprocess.Popen(command,stdout=o,stderr=e)
 (r/'RUNNING.json').write_text(json.dumps({'pid':child.pid,'argv':command,'started':start})+'\n')
 rc=child.wait()
(r/'RESULT.json').write_text(json.dumps({'exit_code':rc,'started':start,'finished':datetime.datetime.now(datetime.timezone.utc).isoformat(),'source_deleted':False})+'\n')
raise SystemExit(rc)
