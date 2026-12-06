import pathlib,subprocess,json,hashlib,datetime
top=pathlib.Path('/Users/m1/builds/otz-g5-revision-close-recovery-native-e4c21e0a')
root=top/'source';ev=top/'evidence';source='f6b71e8a2768562161f7ca42febf7407f1d47a8f'
assert top.is_dir() and ev.is_dir()
failure=json.loads("{\"id\":\"job_8054b5cea011\",\"type\":\"job_result\",\"source\":\"script_run@host_d9371d7904a92eba\",\"severity\":\"warning\",\"tool\":\"script_run\",\"host\":\"host_d9371d7904a92eba\",\"status\":\"failed\",\"exit_code\":1,\"created_at\":1796581710.4419906,\"started_at\":\"2026-12-06T18:28:30.473894+00:00\",\"finished_at\":\"2026-12-06T18:28:33.816169+00:00\",\"duration_s\":3.34,\"error\":null,\"output_truncated\":false,\"timeout_s\":330,\"read\":false,\"notified\":{\"telegram\":null,\"resend\":null},\"notify_spec\":{},\"output\":\"Traceback (most recent call last):\\n  File \\\"<stdin>\\\", line 12, in <module>\\n  File \\\"<stdin>\\\", line 9, in run\\nRuntimeError: {\\\"argv\\\": [\\\"git\\\", \\\"clone\\\", \\\"--shared\\\", \\\"--no-checkout\\\", \\\"/Users/m1/builds/otz-g4-save-recovery-native-e4c21e0a/source\\\", \\\"/Users/m1/builds/otz-g5-revision-close-recovery-native-e4c21e0a/source\\\"], \\\"exit\\\": 128, \\\"stdout\\\": \\\"\\\", \\\"stderr\\\": \\\"Cloning into '/Users/m1/builds/otz-g5-revision-close-recovery-native-e4c21e0a/source'...\\\\nremote: warning: lazy fetching disabled; some objects may not be available        \\\\nremote: fatal: could not fetch 96b28b460e495afad74ff233aff1e1161ce4494a from promisor remote        \\\\nerror: git upload-pack: git-pack-objects died with error.\\\\nfatal: git upload-pack: aborting due to possible repository corruption on the remote side.\\\\nremote: aborting due to possible repository corruption on the remote side.\\\\nfatal: early EOF\\\\nfatal: fetch-pack: invalid index-pack output\\\\n\\\"}\"}")
(ev/'SOURCE-STAGING-FAILURE01.json').write_text(json.dumps(failure,indent=2)+'\n')
def run(a,cwd=None,timeout=150):
 p=subprocess.run(a,cwd=cwd,text=True,capture_output=True,timeout=timeout)
 if p.returncode:raise RuntimeError(json.dumps({'argv':a,'exit':p.returncode,'stdout':p.stdout,'stderr':p.stderr}))
 return p.stdout
if root.exists():assert not any(root.iterdir()),'Do not overwrite retained source files'
else:root.mkdir()
run(['git','init',str(root)])
run(['git','remote','add','origin','https://github.com/davidpovarsky/Maktabah.git'],root)
run(['git','fetch','--no-tags','--depth=2','--filter=blob:none','origin',source],root)
run(['git','sparse-checkout','init','--no-cone'],root)
run(['git','sparse-checkout','set','--no-cone','/AGENTS.md','/PROJECT_AGENT_GUIDANCE.md','/Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorRevision.swift','/Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorReceive.swift','/Tests/HQ/annotation-revision-close-recovery/'],root)
run(['git','checkout','--detach',source],root)
assert run(['git','rev-parse','HEAD'],root).strip()==source
assert run(['git','rev-parse','HEAD^'],root).strip()=='7972b2499ced3dc80b8339a8dba8ab280a6776a2'
assert not run(['git','status','--porcelain'],root).strip()
record={'source':source,'root':str(root),'utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'clean':True,
'route':'isolated exact-tip+parent shallow filtered fetch after retained promisor clone refusal',
'files':{str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in (root/'Tests/HQ/annotation-revision-close-recovery').iterdir() if p.is_file()}}
(ev/'SOURCE-STAGING.json').write_text(json.dumps(record,indent=2)+'\n')
print(json.dumps(record))
