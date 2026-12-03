#!/usr/bin/env python3
"""Import cryptographically verified Git objects only. Never updates a ref/index/worktree."""
import argparse, base64, hashlib, json, os, re, shutil, subprocess, sys
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument("--repository",required=True);a=p.parse_args()
repo=str(Path(a.repository).resolve());data=sys.stdin.buffer.read(48*1024*1024+1)
if len(data)>48*1024*1024: raise SystemExit("Input bound exceeded")
lines=data.splitlines(keepends=True);frames=[json.loads(l) for l in lines]
if not frames or frames[0].get("kind")!="meta" or frames[-1].get("kind")!="end": raise SystemExit("Incomplete transport")
if hashlib.sha256(b"".join(lines[:-1])).hexdigest()!=frames[-1]["sha256"]: raise SystemExit("Transport hash mismatch")
objects=frames[1:-1]
if len(objects)!=frames[-1]["objects"] or len(objects)>2000: raise SystemExit("Object count mismatch")
decoded=[]
for item in objects:
    if item.get("kind")!="object" or item["type"] not in ("blob","tree","commit"): raise SystemExit("Invalid object type")
    raw=base64.b64decode(item["rawBase64"],validate=True)
    actual=hashlib.sha1((item["type"]+" "+str(len(raw))+"\0").encode()+raw).hexdigest()
    if actual!=item["sha"]: raise SystemExit("Object hash mismatch "+item["sha"])
    decoded.append((item,raw))
env=dict(os.environ,GIT_NO_LAZY_FETCH="1",GIT_TERMINAL_PROMPT="0")
def git(*args,data=None):
    return subprocess.check_output(["git","-c","gc.auto=0","-c","safe.directory="+repo,"-C",repo,*args],
        input=data,env=env,timeout=60)
git("cat-file","-e",frames[0]["base"]+"^{commit}")
free=shutil.disk_usage(repo).free;size=sum(len(raw) for _,raw in decoded)
if free<size*2+1024*1024: raise SystemExit("Insufficient actual space for bounded objects")
for item,raw in decoded:
    actual=git("hash-object","-w","-t",item["type"],"--stdin",data=raw).decode().strip()
    if actual!=item["sha"]: raise SystemExit("Written object mismatch "+item["sha"])
git("cat-file","-e",frames[0]["head"]+"^{commit}")
print(json.dumps(dict(status="EXACT_GITHUB_OBJECTS_IMPORTED",head=frames[0]["head"],base=frames[0]["base"],
    objectCount=len(decoded),rawBytes=size,freeBefore=free,freeAfter=shutil.disk_usage(repo).free,
    refUpdated=False,worktreeUpdated=False,transportSHA256=frames[-1]["sha256"])))
