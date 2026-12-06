import os,sys
if sys.version_info<(3,12):
 os.execv("/opt/homebrew/opt/python@3.12/libexec/bin/python3",["python3","-B",__file__])
import pathlib,json,hashlib,tomllib,urllib.request,concurrent.futures,subprocess,time,stat
base=pathlib.Path("/Users/m1/builds/otz-release-20261203")
tool=base/"rustup/toolchains/stable-aarch64-apple-darwin"
reg=base/"cargo/registry"
out=pathlib.Path("/Users/m1/builds/otz-full-v40-reader-recovery-e4c21e0a/evidence/old11301-rust-retirement-qualification01")
out.mkdir(parents=True,exist_ok=False)
assert tool.resolve(strict=True)==tool and reg.resolve(strict=True)==reg and not tool.is_symlink() and not reg.is_symlink()
lib=tool/"lib/rustlib";manifestBytes=(lib/"multirust-channel-manifest.toml").read_bytes();manifest=tomllib.loads(manifestBytes.decode())
config=tomllib.loads((lib/"multirust-config.toml").read_text())
copies=[]
for q in [base/"rustup/settings.toml",lib/"multirust-channel-manifest.toml",lib/"multirust-config.toml",lib/"components"]+sorted(lib.glob("manifest-*")):
 dst=out/"manifests"/q.name;dst.parent.mkdir(parents=True,exist_ok=True);dst.write_bytes(q.read_bytes());copies.append({"name":q.name,"bytes":q.stat().st_size,"sha256":hashlib.sha256(q.read_bytes()).hexdigest()})
components=[]
for c in config["components"]:
 node=manifest["pkg"][c["pkg"]]["target"][c["target"]]
 assert node["available"] is True
 url=node.get("xz_url",node.get("xz-url",node["url"]))
 sha=node.get("xz_hash",node.get("xz-hash",node["hash"])) if "xz" in url else node["hash"]
 assert url.startswith("https://static.rust-lang.org/dist/2026-11-27/")
 components.append({"package":c["pkg"],"target":c["target"],"url":url,"sha256":sha})
def verify(row):
 r=dict(row)
 try:
  req=urllib.request.Request(row["url"],method="HEAD")
  with urllib.request.urlopen(req,timeout=12) as response:
   r.update(http_status=response.status,content_length=response.headers.get("Content-Length"))
  with urllib.request.urlopen(row["url"]+".sha256",timeout=12) as response:
   text=response.read(4096).decode()
  actual=text.split()[0];assert actual==row["sha256"],(actual,row["sha256"])
  r.update(official_sidecar_sha256=actual,status="OFFICIAL_PINNED_DISTRIBUTION_AVAILABLE")
 except Exception as e:r.update(status="UNVERIFIED",error_type=type(e).__name__,error=str(e))
 return r
with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:upstream=list(pool.map(verify,components))
registry={"archives":0,"source_crates":0,"source_files":0,"bytes_hashed":0,"mismatches":[],"unaccounted_source_files":[]}
for index in (reg/"src").iterdir() if (reg/"src").is_dir() else []:
 for crate in index.iterdir():
  c=crate/".cargo-checksum.json"
  if not c.exists():registry["mismatches"].append({"crate":str(crate),"reason":"no checksum manifest"});continue
  expected=json.loads(c.read_text());registry["source_crates"]+=1
  allowed=set(expected["files"])|{".cargo-checksum.json",".cargo-ok"}
  for rel,want in expected["files"].items():
   f=crate/rel
   if not f.is_file() or f.is_symlink():registry["mismatches"].append({"path":str(f),"reason":"missing/nonregular"});continue
   b=f.read_bytes();registry["source_files"]+=1;registry["bytes_hashed"]+=len(b)
   if hashlib.sha256(b).hexdigest()!=want:registry["mismatches"].append({"path":str(f),"reason":"modified"})
  for d,ds,fs in os.walk(crate):
   for n in fs:
    f=pathlib.Path(d)/n;rel=f.relative_to(crate).as_posix()
    if rel not in allowed:registry["unaccounted_source_files"].append(str(f))
  arc=reg/"cache"/index.name/(crate.name+".crate")
  if arc.exists():
   with arc.open("rb") as f:h=hashlib.file_digest(f,"sha256").hexdigest()
   if h!=expected.get("package"):registry["mismatches"].append({"path":str(arc),"reason":"package checksum mismatch"})
   registry["archives"]+=1
version=subprocess.check_output([str(tool/"bin/rustc"),"--version","--verbose"],text=True,timeout=8)
result={"scope":"Read-only regeneration qualification; no retirement","source_tree_or_product_modified":False,"rustc":version,"toolchain":str(tool),"registry":str(reg),"manifest_sha256":hashlib.sha256(manifestBytes).hexdigest(),"manifests":copies,"upstream":upstream,"registry_check":registry,"fully_qualified":all(x["status"]=="OFFICIAL_PINNED_DISTRIBUTION_AVAILABLE" for x in upstream) and not registry["mismatches"] and not registry["unaccounted_source_files"]}
(out/"RESULT.json").write_text(json.dumps(result,indent=2)+"\n")
print(json.dumps(result,indent=2))
