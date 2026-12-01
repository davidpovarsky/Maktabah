import ast,datetime,hashlib,json,os,pathlib,subprocess,traceback
W=pathlib.Path(r"C:\Users\DAVID\Code\Maktabah-system-r1-sdk-intake-6f5-20261130")
D=pathlib.Path(r"C:\Users\DAVID\Code\Maktabah-system-integration-evidence-20261130\root-r1-dedicated-sdk-intake-20261201\merge-continuation")
BASE="aaf6c204e75893f0b27b3059f6664ff61578ea79";INCOMING="0ae8500cdf3d22adfef1909e69c6f82827f0e606";TREE="242a7181fd3512b402916a8d6f1f044298f45a33"
BRANCH="codex/system-r1-dedicated-sdk-intake-20261201";REL="Scripts/CI/original_editor_hosted_admission.py"
D.mkdir(parents=True,exist_ok=False)
r={"schema":"otzaria.r1-dedicated-sdk-source-intake-continuation/1","started":datetime.datetime.now(datetime.timezone.utc).isoformat(),"base":BASE,"incoming":INCOMING,"preparedTree":TREE,"commands":[],"nativeAcceptance":False,"SDKAcceptance":False,"TestFlight":False}
env=os.environ.copy();env["GIT_TERMINAL_PROMPT"]="0"
def git(*a):
 p=subprocess.run(["git","-C",str(W),*a],capture_output=True,env=env,timeout=90)
 r["commands"].append({"argv":list(a),"exit":p.returncode,"stdout":p.stdout.decode(),"stderr":p.stderr.decode()})
 if p.returncode:raise RuntimeError("Git failed; see retained result")
 return p.stdout
try:
 prior=(D.parent/"merge"/"RESULT.json").read_bytes()
 assert hashlib.sha256(prior).hexdigest()=="102dd421ce3269dcf4cce238488aeb5ffd281174e71406870edd67f30d20accc"
 assert git("branch","--show-current").decode().strip()==BRANCH
 assert git("rev-parse","HEAD").decode().strip()==BASE
 assert git("rev-parse","MERGE_HEAD").decode().strip()==INCOMING
 assert git("write-tree").decode().strip()==TREE
 assert git("diff","--name-only")==b""
 raw=(W/REL).read_bytes();canonical=git("show",INCOMING+":"+REL)
 assert raw.replace(b"\r\n",b"\n")==canonical
 nl=b"\r\n" if raw.endswith(b"\r\n\r\n") else b"\n"
 assert raw.endswith(nl*2) and not raw.endswith(nl*3)
 fixed=raw[:-len(nl)]
 assert ast.dump(ast.parse(raw),include_attributes=False)==ast.dump(ast.parse(fixed),include_attributes=False)
 with (W/REL).open("wb") as f:f.write(fixed);f.flush();os.fsync(f.fileno())
 git("add","--",REL)
 assert git("diff","--cached","--name-only",TREE).decode().splitlines()==[REL]
 patch=git("diff","--cached",TREE,"--",REL).decode()
 assert patch.count("\n-\n")==1 and "\n+" not in patch.replace("\n+++ b/"+REL,"")
 git("diff","--cached","--check")
 staged=git("write-tree").decode().strip()
 git("commit","-m","Integrate reviewed dedicated SDK runner route into R1")
 head=git("rev-parse","HEAD").decode().strip()
 assert git("rev-list","--parents","-n","1",head).decode().split()==[head,BASE,INCOMING]
 assert git("rev-parse",head+"^{tree}").decode().strip()==staged
 assert git("--no-optional-locks","status","--porcelain=v1","--untracked-files=all")==b""
 assert git("rev-parse","refs/heads/codex/system-integration-20261130").decode().strip()=="cfda7f576b19c4507597c1bd48f36747b3627e81"
 r.update(status="SOURCE_MERGE_COMPLETE_UNQUALIFIED",head=head,tree=staged,worktreeClean=True,canonicalUnchanged=True,cosmeticCorrection={"path":REL,"change":"Remove one inherited blank line at EOF","astUnchanged":True,"beforeSHA256":hashlib.sha256(raw).hexdigest(),"afterSHA256":hashlib.sha256(fixed).hexdigest(),"patch":patch})
except BaseException:r.update(status="FAILED_RETAINED_FOR_INSPECTION",error=traceback.format_exc())
finally:
 r["finished"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
 b=(json.dumps(r,indent=2)+"\n").encode()
 with (D/"RESULT.json").open("xb") as f:f.write(b);f.flush();os.fsync(f.fileno())
 print(json.dumps({"status":r["status"],"head":r.get("head"),"tree":r.get("tree"),"receipt":str(D/"RESULT.json"),"sha256":hashlib.sha256(b).hexdigest(),"bytes":len(b)}))
if r["status"]!="SOURCE_MERGE_COMPLETE_UNQUALIFIED":raise SystemExit(1)
