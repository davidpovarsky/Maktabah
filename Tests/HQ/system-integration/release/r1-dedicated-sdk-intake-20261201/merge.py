import datetime,hashlib,json,os,pathlib,subprocess,traceback
W=pathlib.Path(r"C:\Users\DAVID\Code\Maktabah-system-r1-sdk-intake-6f5-20261130")
D=pathlib.Path(r"C:\Users\DAVID\Code\Maktabah-system-integration-evidence-20261130\root-r1-dedicated-sdk-intake-20261201\merge")
BASE="aaf6c204e75893f0b27b3059f6664ff61578ea79"
INCOMING="0ae8500cdf3d22adfef1909e69c6f82827f0e606"
TREE="242a7181fd3512b402916a8d6f1f044298f45a33"
BRANCH="codex/system-r1-dedicated-sdk-intake-20261201"
CANON="refs/heads/codex/system-integration-20261130"
CANON_SHA="cfda7f576b19c4507597c1bd48f36747b3627e81"
ALLOWED={"Scripts/CI/SDKPrivateMirror/prepare_hosted_admissions.py","Scripts/CI/SDKPrivateMirror/test_prepare_hosted_admissions.py","Scripts/CI/original_editor_hosted_admission.py","Scripts/CI/original_sdk_runner_route.py","Scripts/CI/runtime27-original-editor-native.py","Scripts/CI/test-original-editor-hosted-admission.py","Scripts/CI/test_original_editor_hosted_device_signature.py"}
PROOFS=("Tests/HQ/system-integration/sdk-dedicated-path-alignment-20261130/","Tests/HQ/system-integration/sdk-runner-route-review-20261130/","Tests/HQ/system-integration/source-review-drafts-20261130/")
D.mkdir(parents=True,exist_ok=False)
report={"schema":"otzaria.r1-dedicated-sdk-source-intake/1","started":datetime.datetime.now(datetime.timezone.utc).isoformat(),"base":BASE,"incoming":INCOMING,"expectedTree":TREE,"branch":BRANCH,"commands":[],"nativeAcceptance":False,"SDKAcceptance":False,"TestFlight":False}
env=os.environ.copy();env["GIT_TERMINAL_PROMPT"]="0"
def git(*args,ok=(0,)):
    p=subprocess.run(["git","-C",str(W),*args],capture_output=True,text=True,encoding="utf-8",errors="strict",env=env,timeout=90)
    report["commands"].append({"argv":["git","-C",str(W),*args],"returncode":p.returncode,"stdout":p.stdout,"stderr":p.stderr})
    if p.returncode not in ok: raise RuntimeError("Git command failed; see retained command record")
    return p.stdout.strip(),p.returncode
try:
    assert git("rev-parse","HEAD")[0]==BASE
    assert git("--no-optional-locks","status","--porcelain=v1","--untracked-files=all")[0]==""
    assert git("rev-parse",CANON)[0]==CANON_SHA
    assert git("show-ref","--verify","--quiet","refs/heads/"+BRANCH,ok=(0,1))[1]==1
    assert git("rev-parse",INCOMING+"^{commit}")[0]==INCOMING
    changed=git("diff","--name-only",BASE,TREE)[0].splitlines()
    assert changed and all(p in ALLOWED or p.startswith(PROOFS) for p in changed)
    assert git("diff","--name-only",INCOMING,TREE,"--",*sorted(ALLOWED))[0]==""
    git("switch","-c",BRANCH)
    git("merge","--no-ff","--no-commit",INCOMING)
    assert git("write-tree")[0]==TREE
    assert git("rev-parse","MERGE_HEAD")[0]==INCOMING
    git("diff","--cached","--check")
    git("commit","-m","Integrate reviewed dedicated SDK runner route into R1")
    head=git("rev-parse","HEAD")[0]
    assert git("rev-parse",head+"^{tree}")[0]==TREE
    assert git("rev-list","--parents","-n","1",head)[0].split()==[head,BASE,INCOMING]
    assert git("--no-optional-locks","status","--porcelain=v1","--untracked-files=all")[0]==""
    assert git("rev-parse",CANON)[0]==CANON_SHA
    report.update(status="SOURCE_MERGE_COMPLETE_UNQUALIFIED",head=head,tree=TREE,changedPaths=changed,canonicalUnchanged=True,worktreeClean=True)
except BaseException:
    report["status"]="FAILED_RETAINED_FOR_INSPECTION"
    report["error"]=traceback.format_exc()
finally:
    report["finished"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
    data=(json.dumps(report,indent=2,ensure_ascii=False)+"\n").encode()
    with (D/"RESULT.json").open("xb") as f:f.write(data);f.flush();os.fsync(f.fileno())
    print(json.dumps({"status":report["status"],"head":report.get("head"),"receipt":str(D/"RESULT.json"),"sha256":hashlib.sha256(data).hexdigest(),"bytes":len(data)},ensure_ascii=False))
if report["status"]!="SOURCE_MERGE_COMPLETE_UNQUALIFIED":raise SystemExit(1)
