import pathlib,subprocess,json,hashlib,datetime
root=pathlib.Path('/Users/m1/builds/otz-g5-revision-close-recovery-native-e4c21e0a')
repo=root/'source';ev=root/'evidence'
assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=repo,text=True).strip()=='f6b71e8a2768562161f7ca42febf7407f1d47a8f'
assert not subprocess.check_output(['git','status','--porcelain'],cwd=repo,text=True).strip()
p=subprocess.run(['git','fetch','--no-tags','--depth=2','--filter=blob:none','origin','97289b88aeb476a6a8fc810323357550728d8087','eacd5ad3d10c21c8b8ad6d53dd322f19c2a073cd'],cwd=repo,text=True,capture_output=True,timeout=120)
(ev/'SOURCE-FETCH03.stdout').write_text(p.stdout);(ev/'SOURCE-FETCH03.stderr').write_text(p.stderr)
assert p.returncode==0,'Exact source fetch failed'
subprocess.run(['git','checkout','--detach','97289b88aeb476a6a8fc810323357550728d8087'],cwd=repo,check=True,capture_output=True,text=True)
assert not subprocess.check_output(['git','status','--porcelain'],cwd=repo,text=True).strip()
assert hashlib.sha256((repo/'Tests/HQ/annotation-revision-close-recovery/RevisionCloseControls.swift').read_bytes()).hexdigest()=='4eff327b1d598ae9035fb1bffde8180cabb2963ed6ca3b2a667f098a982e8e57'
r={'source':'97289b88aeb476a6a8fc810323357550728d8087','directory_only':'eacd5ad3d10c21c8b8ad6d53dd322f19c2a073cd','utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'clean':True}
(ev/'SOURCE-STAGING03.json').write_text(json.dumps(r,indent=2)+'\n')
