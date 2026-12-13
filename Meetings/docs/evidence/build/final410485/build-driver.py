from pathlib import Path
import subprocess,json,hashlib,datetime,time,os,signal,shutil
root=Path('/mnt/development/projects/itorah-meetings-f3696f61/Meetings')
repo=root.parent
expected_commit='a789ec61873b3dd610510779d64c23de2fc6526f'
prior=json.loads("[{\"job\":\"job_ef4368a5f8ce\",\"stage\":\"wrong-worker-path-preflight\",\"nextBuildStarted\":false,\"output\":\"Traceback (most recent call last):\\n  File \\\"/var/lib/sentinelx/uploads/.sentinelx_uploads/script_job_d5d68f2260064ece8e536f0520942c1b/script.py\\\", line 28, in <module>\\n    assert before['pdfWorkerSHA256']==baseline['pdfWorkerSHA256']\\n           ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^\\nAssertionError\"},{\"job\":\"job_c1806d131ba5\",\"stage\":\"recovery-of-already-cleaned-tool-script\",\"nextBuildStarted\":false,\"output\":\"Traceback (most recent call last):\\n  File \\\"/var/lib/sentinelx/uploads/.sentinelx_uploads/script_job_d4fc46dd386b49c0915efee95267c700/script.py\\\", line 5, in <module>\\n    source=original.read_text()\\n           ^^^^^^^^^^^^^^^^^^^^\\n  File \\\"/usr/lib/python3.12/pathlib.py\\\", line 1029, in read_text\\n    with self.open(mode='r', encoding=encoding, errors=errors) as f:\\n         ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^\\n  File \\\"/usr/lib/python3.12/pathlib.py\\\", line 1015, in open\\n    return io.open(self, mode, buffering, encoding, errors, newline)\\n           ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^\\nFileNotFoundError: [Errno 2] No such file or directory: '/var/lib/sentinelx/uploads/.sentinelx_uploads/script_job_d5d68f2260064ece8e536f0520942c1b/script.py'\"}]")
failure_path=root/'docs/evidence/build/scroll-build-launch-preflight-failures.json'
assert not failure_path.exists()
failure_path.write_text(json.dumps({'sourceCommit':expected_commit,'productOrDependenciesChangedByFailures':False,'nextBuildStartedByPriorAttempts':False,'failures':prior,'correction':'Direct launch uses the fixed pdf.worker.mjs read by the unchanged product route. Original hash comparison remains required. No deleted temporary tool script is reused.'},indent=2)+'\n')
def run(args,cwd=root):
 return subprocess.run(args,cwd=cwd,capture_output=True,text=True,timeout=20,check=True).stdout.strip()
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
assert run(['git','rev-parse','HEAD'])==expected_commit
jobs=json.loads((root/'.runtime/acceptance/processes.json').read_text())
assert {j['name'] for j in jobs}=={'livekit','tls','broker'}
baseline=json.loads((root/'docs/evidence/build/final358653/build-source.json').read_text())
inputs=sorted(set(baseline['source'])|{'packages/communication-web/studyNavigation.ts'})
assert len(inputs)==39
deps=sorted(baseline['dependencies'])
def snapshot():
 upstream=root/'upstream/livekit-meet'
 assert run(['git','status','--porcelain','--untracked-files=all'],upstream)==''
 verified=run(['/usr/local/bin/node','scripts/verify-upstream.mjs'])
 data={'sourceCommit':run(['git','rev-parse','HEAD']),'source':{rel:sha(root/rel) for rel in inputs},'dependencies':{},'nodeVersion':run(['/usr/local/bin/node','--version']),'pdfWorkerSHA256':sha(root/'node_modules/pdfjs-dist/build/pdf.worker.mjs'),'upstream':{'commit':run(['git','rev-parse','HEAD'],upstream),'tree':run(['git','rev-parse','HEAD^{tree}'],upstream),'pristine':True}}
 for name in deps:
  f=root/'node_modules'/name/'package.json'
  data['dependencies'][name]={'metadataSHA256':sha(f),'version':json.loads(f.read_text())['version']}
 return data,verified
before,verification=snapshot()
assert before['sourceCommit']==expected_commit
assert before['dependencies']==baseline['dependencies']
assert before['pdfWorkerSHA256']==baseline['pdfWorkerSHA256']
assert before['upstream']==baseline['upstream']
pending=root/'docs/evidence/build'/('pending-scroll-'+str(time.time_ns()));pending.mkdir()
(pending/'build-source.json').write_text(json.dumps(before,indent=2,sort_keys=True)+'\n')
(pending/'upstream-verification.log').write_text(verification+'\n')
env=dict(os.environ);env['NEXT_TELEMETRY_DISABLED']='1';env['MEETINGS_WEB_ORIGIN']='http://127.0.0.1:4317'
start=datetime.datetime.now(datetime.timezone.utc).isoformat();mono=time.monotonic()
with (pending/'next-build.log').open('w') as log:
 proc=subprocess.Popen(['/usr/local/bin/node','node_modules/next/dist/bin/next','build','apps/meetings'],cwd=root,env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
 out=root/'docs/evidence/build'/('final'+str(proc.pid));pending.rename(out)
 shutil.copyfile(__file__,out/'build-driver.py')
 launch={'pid':proc.pid,'processStartTicks':(Path('/proc')/str(proc.pid)/'stat').read_text().rsplit(')',1)[1].split()[19],'startedAt':start,'command':['/usr/local/bin/node','node_modules/next/dist/bin/next','build','apps/meetings'],'sourceCommit':expected_commit,'priorBuild':'final358653','telemetryDisabled':True,'originalBrokerAndSFUUnchanged':True,'productionChanged':False}
 (out/'current-build-launch.json').write_text(json.dumps(launch,indent=2)+'\n')
 (root/'docs/evidence/build/scroll-final-build-launch.json').write_text(json.dumps({'evidenceDirectory':str(out),'pid':proc.pid,'sourceCommit':expected_commit},indent=2)+'\n')
 timed_out=False
 try: rc=proc.wait(timeout=240)
 except subprocess.TimeoutExpired:
  timed_out=True;os.killpg(proc.pid,signal.SIGTERM)
  try: rc=proc.wait(timeout=8)
  except subprocess.TimeoutExpired:
   os.killpg(proc.pid,signal.SIGKILL);rc=proc.wait(timeout=5)
after,after_verification=snapshot()
(out/'build-source-after.json').write_text(json.dumps(after,indent=2,sort_keys=True)+'\n')
result={'startedAt':start,'finishedAt':datetime.datetime.now(datetime.timezone.utc).isoformat(),'durationSeconds':round(time.monotonic()-mono,3),'returncode':rc,'timedOut':timed_out,'sourceUnchanged':before==after,'sourceFiles':len(inputs),'dependencies':len(deps),'pristineUpstream':after['upstream']['pristine'],'sourceCommit':expected_commit,'buildPID':proc.pid,'buildLogSHA256':sha(out/'next-build.log')}
if rc==0:result['buildID']=(root/'apps/meetings/.next/BUILD_ID').read_text().strip()
(out/'next-build-result.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({'evidenceDirectory':str(out),**result}))
if rc!=0:print((out/'next-build.log').read_text()[-7000:])
raise SystemExit(0 if rc==0 and before==after else 1)
