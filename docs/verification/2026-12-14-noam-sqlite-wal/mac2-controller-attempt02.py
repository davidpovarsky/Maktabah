#!/usr/bin/env python3
"""Finite Mac component check of exact original SQLite sources, never an app build."""
import datetime, hashlib, json, os, pathlib, re, signal, subprocess, sys, time

ROOT = pathlib.Path(sys.argv[1]).resolve()
assert not (ROOT/"RESULT.json").exists(), "preserve previous attempt"
EXPECTED_HOST = "b9c3396a-d75c-4700-870e-9cb7387c97ae"
SWIFTC = "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
MIB = 1024**2
GIB = 1024**3
RAM_CAP = 512*MIB
NEW_CAP = 128*MIB
OS_RAM = 2560*MIB
OS_DISK = 7*GIB
OFFLOAD_RAM = GIB
OFFLOAD_NEW = 9*GIB
started = time.monotonic()
result = {"owner":"agent-fdf37b4d838c4488840bf300ee76892b",
          "parent_conversation":"conv-d6a5d86b81754bb3adec6ba9b7762ceb",
          "started_at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
          "scope":"original SQLite component only, no app/native UI/release",
          "limits":{"RAM":RAM_CAP,"NEW":NEW_CAP,"work_seconds":120,"OS_RAM":OS_RAM,"OS_DISK":OS_DISK},
          "foreign_forecast":{"mac2_offload_200m.py":{"RAM":OFFLOAD_RAM,"NEW":OFFLOAD_NEW,
            "basis":"585ed87690d25c2e332d7a48bb8b5ca48e429b9e0d00010c2bb0fae20ace9c5e; 200MiB parts; single transfer; original archive/chunk and restore phases. Same conservative 9GiB allowance retained from Mac1. Conservative planning allowance, not a claimed owner return or enforced foreign cap."}},
          "phases":[],"samples":[],"children":[]}
env = dict(os.environ)
env.update({"TMPDIR":str(ROOT/"tmp")+"/","CLANG_MODULE_CACHE_PATH":str(ROOT/"ModuleCache"),
            "SWIFT_MODULECACHE_PATH":str(ROOT/"ModuleCache")})
for d in ["tmp","ModuleCache","logs"]: (ROOT/d).mkdir(exist_ok=True)

def probe(args):
    return subprocess.check_output(args,text=True,timeout=10).strip()

def snapshot():
    rows=[]
    for line in probe(["ps","-axo","pid=,ppid=,pgid=,rss=,lstart=,comm="]).splitlines():
        a=line.split(None,9)
        if len(a)==10:
            rows.append({"pid":int(a[0]),"ppid":int(a[1]),"pgid":int(a[2]),"rss":int(a[3])*1024,
                         "birth":" ".join(a[4:9]),"comm":a[9]})
    vm=probe(["vm_stat"]); page=int(re.search(r"page size of (\d+) bytes",vm).group(1))
    available=sum(int(re.search(r"Pages "+k+r":\s+(\d+)",vm).group(1)) for k in ["free","inactive","speculative"])*page
    free=int(probe(["df","-k","/System/Volumes/Data"]).splitlines()[-1].split()[3])*1024
    pressure=int(probe(["sysctl","-n","kern.memorystatus_vm_pressure_level"]))
    return rows,{"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),"available_RAM":available,"free_disk":free,"pressure":pressure}

def footprint():
    return sum(p.stat().st_blocks*512 for p in ROOT.rglob("*") if p.is_file())

owned_identities = {}

def family(rows, leader):
    ids={leader} if leader is not None else set()
    changed=True
    while changed:
        before=len(ids)
        ids.update(p["pid"] for p in rows if p["ppid"] in ids)
        changed=len(ids)!=before
    return [p for p in rows if p["pid"] in ids]

def admission(own_pgid=None):
    rows,s=snapshot()
    own=family(rows,own_pgid)
    for p in own: owned_identities[p["pid"]]=p["birth"]
    own += [p for p in rows if p["pid"]==os.getpid()]
    s["own_RSS"]=sum(p["rss"] for p in own)
    s["own_NEW"]=footprint()
    s["foreign_compilers"]=[p for p in rows if pathlib.Path(p["comm"]).name in
        ["swiftc","swift-frontend","clang","clang++","xcodebuild"] and p not in own]
    result["samples"].append(s)
    if time.monotonic()-started>120: raise RuntimeError("owned work deadline")
    if s["own_RSS"]>RAM_CAP: raise RuntimeError("owned RAM cap")
    if s["own_NEW"]>NEW_CAP: raise RuntimeError("owned NEW cap")
    if s["available_RAM"]<OS_RAM+OFFLOAD_RAM+(RAM_CAP-s["own_RSS"]): raise RuntimeError("remaining RAM cofit")
    if s["free_disk"]<OS_DISK+OFFLOAD_NEW+(NEW_CAP-s["own_NEW"]): raise RuntimeError("remaining disk cofit")
    if s["pressure"]!=1: raise RuntimeError("memory pressure")
    # Other compilers do not create an idle gate. Measured remaining RAM/disk,
    # declared forecasts, and own finite caps determine admission.
    return rows,s

def stop_owned(child,birth):
    rows,_=snapshot()
    leader=next((p for p in rows if p["pid"]==child.pid and p["birth"]==birth),None)
    if leader is not None:
        for p in family(rows,child.pid): owned_identities[p["pid"]]=p["birth"]
    for sig in [signal.SIGTERM,signal.SIGKILL]:
        rows,_=snapshot()
        members=[p for p in rows if owned_identities.get(p["pid"])==p["birth"]]
        for p in reversed(members):
            try: os.kill(p["pid"],sig)
            except ProcessLookupError: pass
        try:
            child.wait(timeout=3)
            break
        except subprocess.TimeoutExpired: pass
    child.wait(timeout=5)

def phase(label,args,limit):
    admission()
    rec={"name":label,"argv":args,"started_at":datetime.datetime.now(datetime.timezone.utc).isoformat()}
    result["phases"].append(rec)
    out=ROOT/"logs"/(label+".stdout");err=ROOT/"logs"/(label+".stderr")
    with out.open("wb") as stdout,err.open("wb") as stderr:
        p=subprocess.Popen(args,cwd=ROOT,env=env,stdout=stdout,stderr=stderr,start_new_session=True)
        identity=subprocess.run(["ps","-p",str(p.pid),"-o","lstart="],capture_output=True,text=True,timeout=10)
        birth=identity.stdout.strip() if identity.returncode==0 else None
        if birth is None: p.wait(timeout=1)
        result["children"].append({"pid":p.pid,"pgid":p.pid,"birth":birth})
        rec["pid"]=p.pid
        tick=time.monotonic()
        try:
            while p.poll() is None:
                if time.monotonic()-tick>limit: raise RuntimeError(label+" deadline")
                admission(p.pid)
                try: p.wait(timeout=0.25)
                except subprocess.TimeoutExpired: pass
            rec["exit"]=p.wait()
        except BaseException:
            stop_owned(p,birth)
            rec["exit"]=p.poll()
            raise
        finally:
            rec["duration"]=time.monotonic()-tick
            rec["stdout_sha256"]=hashlib.sha256(out.read_bytes()).hexdigest()
            rec["stderr_sha256"]=hashlib.sha256(err.read_bytes()).hexdigest()
    rows,_=snapshot()
    residual=[x for x in rows if owned_identities.get(x["pid"])==x["birth"]]
    rec["residual_group"]=residual
    if residual: raise RuntimeError("owned child group not empty")
    return rec["exit"]

try:
    assert probe(["hostname"])==EXPECTED_HOST
    assert os.getuid()==501
    result["toolchain"]=probe([SWIFTC,"--version"])
    pins=json.loads((ROOT/"SOURCE-PINS.json").read_text())
    for rel,sha in pins.items():
        assert hashlib.sha256((ROOT/rel).read_bytes()).hexdigest()==sha, rel
    result["source_pins"]=pins
    result["admission"]=admission()[1]
    for variant in ["baseline","candidate"]:
        source=ROOT/variant
        args=[SWIFTC,"-swift-version","6","-parse-as-library","-module-name","SQLiteWALReadOnly",
              "-module-cache-path",str(ROOT/"ModuleCache"),
              *[str(source/name) for name in ["OtzariaSQLiteConnection.swift","OtzariaSQLiteStatement.swift","OtzariaSQLiteError.swift"]],
              str(ROOT/"WALReadOnlyHarness.swift"),"-o",str(ROOT/(variant+"-wal"))]
        if phase(variant+"-compile",args,45)!=0: raise RuntimeError(variant+" compile failed")
        code=phase(variant+"-run",[str(ROOT/(variant+"-wal")),str(ROOT/(variant+"-fixture"))],15)
        result[variant+"_exit"]=code
    result["expected_red_green"]=result["baseline_exit"]==1 and result["candidate_exit"]==0
    result["status"]="completed" if result["expected_red_green"] else "failed_result"
except BaseException as error:
    result["status"]="failed"
    result["error"]=repr(error)
finally:
    try:
        rows,s=snapshot()
        result["final_sample"]=s
        groups={x["pgid"] for x in result["children"]}
        result["remaining_owned_groups"]=[x for x in rows if owned_identities.get(x["pid"])==x["birth"] or x["pgid"] in groups]
        result["owned_observed_identities"]=owned_identities
    except BaseException as error: result["final_probe_error"]=repr(error)
    result["duration"]=time.monotonic()-started
    result["ended_at"]=datetime.datetime.now(datetime.timezone.utc).isoformat()
    target=ROOT/"RESULT.json"
    target.write_text(json.dumps(result,indent=2,sort_keys=True)+"\n")
    print(json.dumps({"path":str(target),"sha256":hashlib.sha256(target.read_bytes()).hexdigest(),
                      "status":result["status"],"duration":result["duration"],"error":result.get("error"),
                      "phases":result["phases"]}))
sys.exit(0 if result.get("expected_red_green") and not result.get("remaining_owned_groups") else 1)
